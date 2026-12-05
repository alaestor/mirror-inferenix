#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=native/maya/common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
# shellcheck source=native/maya/sources.sh
source "$native_dir/sources.sh"

usage() {
  cat <<'HELP'
Usage: native/maya/build.sh [--gpu TARGET] [--jobs N]
  --gpu TARGET  GPU architecture to build for (default: gfx1100)
  --jobs N      Maximum parallel build jobs (default: 4)
HELP
}

gpu=gfx1100 jobs=4
while (( $# )); do
  case $1 in
    --gpu|--jobs)
      if [[ -z ${2:-} ]]; then usage >&2; exit 2; fi
      if [[ $1 == --gpu ]]; then gpu=$2; else jobs=$2; fi
      shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done
native_gpu "$gpu"
[[ $jobs =~ ^[1-9][0-9]*$ ]] || native_fail 'Use a positive number for --jobs.'
native_require cmake ninja jq sha256sum cat flock grep mkdir rm
native_check_cmake
native_source_paths
if [[ ! -f $maya_src/CMakeLists.txt || ! -f $llama_src/ggml/CMakeLists.txt || ! -f $llama_vision_src/tools/mtmd/CMakeLists.txt ]]; then
  native_fail 'Pinned sources are missing. Run native/maya/fetch-sources.sh first.'
fi

build="$work/build/$gpu/maya"
mkdir -p -- "$build"
exec 9>"$build/build.lock"
flock -n 9 || native_fail "Another Maya build on $gpu is running."
printf 'Building maya-ik2 for %s with up to %s parallel jobs\n' "$gpu" "$jobs"

hip_flags=()
if [[ -n ${ROCM_PATH:-} ]]; then
  hip_flags+=("-DCMAKE_HIP_COMPILER_ROCM_ROOT=$ROCM_PATH")
fi

log="$build/dependencies.log"
if ! {
  cmake --fresh -S "$repo/native/strata/dependency-check" -B "$build/dependency-check" -G Ninja \
    -DSTRATA_CHECK_MODEL=qwen38 "-DCMAKE_HIP_ARCHITECTURES=$gpu" "${hip_flags[@]}" &&
    cmake --build "$build/dependency-check" --parallel "$jobs"
} >"$log" 2>&1; then
  printf 'inferenix: warning: compiler or ROCm SDK check did not pass for maya-ik2 (%s). Trying the build anyway. See %s.\n' \
    "$gpu" "$log" >&2
  grep -F 'Strata dependency:' "$log" >&2 || true
fi

# Never let a failed rebuild look ready to launch.
rm -f -- "$build/ready"
cfg_log="$build/configure-maya.log"
cmake --fresh -G Ninja -DCMAKE_BUILD_TYPE=Release -DFETCHCONTENT_FULLY_DISCONNECTED=ON \
  -S "$maya_src" -B "$build/maya" \
  -DSTRATA_ENABLE_HIP=ON \
  -DSTRATA_ENABLE_CUDA=OFF \
  -DSTRATA_HIP_IK2_SPIKE=ON \
  -DSTRATA_NATIVE_EXPERTS=ON \
  -DSTRATA_PREFILL_MMQ=ON \
  "-DSTRATA_GGML_DIR=$llama_src" \
  -DSTRATA_BUILD_TESTS=OFF \
  -DSTRATA_PORTABLE=ON \
  "-DCMAKE_HIP_ARCHITECTURES=$gpu" \
  "${hip_flags[@]}" >"$cfg_log" 2>&1 || {
  status=$?
  native_fail "Could not configure maya-ik2. See $cfg_log and native/maya/README.md." || exit "$status"
}
cmake --build "$build/maya" --parallel "$jobs" --target maya-ik2
vision_cfg_log="$build/configure-vision.log"
cmake --fresh -G Ninja -DCMAKE_BUILD_TYPE=Release \
  -S "$maya_src/tools/vision" -B "$build/vision" \
  "-DLLAMA_DIR=$llama_vision_src" \
  -DSTRATA_VISION_CUDA=OFF \
  -DSTRATA_VISION_HIP=OFF \
  -DSTRATA_PORTABLE=ON >"$vision_cfg_log" 2>&1 || {
  status=$?
  native_fail "Could not configure maya-vision. See $vision_cfg_log and native/maya/README.md." || exit "$status"
}
cmake --build "$build/vision" --parallel "$jobs" --target maya-vision
printf '%s\n' "$maya_src" > "$build/ready"
echo "Built maya-ik2 and maya-vision for $gpu in $build"
