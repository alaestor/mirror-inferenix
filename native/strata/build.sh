#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=native/strata/common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
# shellcheck source=native/strata/sources.sh
source "$native_dir/sources.sh"

usage() {
  local default_jobs
  default_jobs=$(native_default_jobs)
  cat <<HELP
Usage: native/strata/build.sh {qwen4|qwen38|images|muse15glimmer|nemochonknano|sovomni1mini|all} [--gpu TARGET] [--jobs N]
  --gpu TARGET  AMD GPU architecture (default: auto-detect primary supported GPU)
  --jobs N      Maximum parallel build jobs (default: physical cores - 1, currently $default_jobs)
HELP
}

model='' explicit_gpu='' jobs=''
while (( $# )); do
  case $1 in
    --gpu)
      if (( $# < 2 )) || [[ -z $2 ]]; then usage >&2; exit 2; fi
      explicit_gpu=$2
      shift 2
      ;;
    --gpu=*)
      explicit_gpu=${1#*=}
      if [[ -z $explicit_gpu ]]; then usage >&2; exit 2; fi
      shift
      ;;
    --jobs)
      if (( $# < 2 )) || [[ -z $2 ]]; then usage >&2; exit 2; fi
      jobs=$2
      shift 2
      ;;
    --jobs=*)
      jobs=${1#*=}
      if [[ -z $jobs ]]; then usage >&2; exit 2; fi
      shift
      ;;
    -h|--help) usage; exit 0 ;;
    -*) usage >&2; exit 2 ;;
    *)
      if [[ -n $model ]]; then usage >&2; exit 2; fi
      model=$1
      shift
      ;;
  esac
done

case $model in
  qwen4|qwen38|images|muse15glimmer|nemochonknano|sovomni1mini|all) ;;
  *) native_fail "Unknown target: ${model:-<unset>}. Choose qwen4, qwen38, images, muse15glimmer, nemochonknano, sovomni1mini, or all." ;;
esac
if [[ -z $jobs ]]; then jobs=$(native_default_jobs); fi
[[ $jobs =~ ^[1-9][0-9]*$ ]] || native_fail 'Use a positive number for --jobs.'
native_require cmake ninja jq sha256sum cat flock grep mkdir rm
native_check_cmake
native_resolve_gpu "$model" "$explicit_gpu"
if (( native_gpu_auto )); then
  printf 'Auto-detected primary AMD GPU: %s\n' "$gpu"
fi
native_source_paths "$model"

check_sources() {
  local missing_sources=0
  if [[ $model == qwen4 || $model == qwen38 || $model == all ]]; then
    if [[ ! -f $strata_v2_src/engine/CMakeLists.txt || ! -f $strata_v2_src/terminal/tools/vision/CMakeLists.txt ]]; then
      missing_sources=1
    fi
  fi
  if [[ $model == images || $model == all ]]; then
    if [[ ! -f $sd_src/CMakeLists.txt || ! -f $sd_src/ggml/CMakeLists.txt ]]; then
      missing_sources=1
    fi
  fi
  local target
  for target in muse15glimmer nemochonknano sovomni1mini; do
    if [[ $model != all && $model != "$target" ]]; then continue; fi
    native_standalone_source "$target"
    [[ -f $standalone_src/$standalone_subdir/CMakeLists.txt ]] || missing_sources=1
  done
  if (( missing_sources )); then
    native_fail "Pinned sources are missing. Run native/strata/fetch-sources.sh $model first."
  fi
}
check_sources

native_rocm_cmake_env

build_one() {
  local target_model=$1
  local hip_flags=()
  if [[ -n $rocm_root ]]; then
    hip_flags+=("-DCMAKE_HIP_COMPILER_ROCM_ROOT=$rocm_root")
  fi

  local build="$work/build/$gpu/$target_model"
  if [[ $target_model == muse15glimmer ]]; then
    native_require "$(native_python)"
  fi
  mkdir -p -- "$work/build/$gpu"
  exec 9>"$work/build/$gpu/$target_model.lock"
  flock -n 9 || native_fail "Another build for $target_model on $gpu is running."
  # Start from a clean build directory so stale CMake caches or objects never linger.
  rm -rf -- "$build"
  mkdir -p -- "$build"
  printf 'Building %s for %s with up to %s parallel jobs\n' "$target_model" "$gpu" "$jobs"

  local log="$build/dependencies.log"
  if ! {
    cmake --fresh -S "$native_dir/dependency-check" -B "$build/dependency-check" -G Ninja \
      "-DSTRATA_CHECK_MODEL=$target_model" "-DCMAKE_HIP_ARCHITECTURES=$gpu" "${hip_flags[@]}" &&
      cmake --build "$build/dependency-check" --parallel "$jobs"
  } >"$log" 2>&1; then
    # The small probe cannot cover every compiler wrapper or ROCm layout.
    # Let the real configuration and build decide whether they can proceed.
    printf 'inferenix: warning: compiler or ROCm SDK check did not pass for %s (%s). Trying the build anyway. See %s.\n' \
      "$target_model" "$gpu" "$log" >&2
    grep -F 'Strata dependency:' "$log" >&2 || true
  fi

  # Never let a failed rebuild look ready to launch. Use --fresh so changing a
  # pinned source, compiler or SDK does not leave an old CMake cache in charge.
  rm -f -- "$build/ready"
  configure() {
    local component=$1 source=$2 cfg_log status
    shift 2
    cfg_log="$build/configure-$component.log"
    cmake --fresh -G Ninja -DCMAKE_BUILD_TYPE=Release -DFETCHCONTENT_FULLY_DISCONNECTED=ON \
      -S "$source" -B "$build/$component" "$@" >"$cfg_log" 2>&1 || {
      status=$?
      native_fail "Could not configure $target_model $component. See $cfg_log and native/strata/README.md." || return "$status"
    }
  }

  case $target_model in
    qwen4|qwen38)
      local geometry=q4_lite
      if [[ $target_model == qwen38 ]]; then geometry=flash_next; fi
      configure engine "$strata_v2_src/engine" \
        -DSTRATA_ENABLE_HIP=ON -DSTRATA_ENABLE_CUDA=OFF \
        -DSTRATA_NATIVE_EXPERTS=ON -DSTRATA_BUILD_TESTS=OFF \
        -DSTRATA_PORTABLE=ON "-DSTRATA_GEOMETRY=$geometry" -DSTRATA_Q6K_EXPERTS=ON \
        "-DCMAKE_HIP_ARCHITECTURES=$gpu" "${hip_flags[@]}"
      configure vision "$strata_v2_src/terminal/tools/vision" -DSTRATA_PORTABLE=ON
      cmake --build "$build/engine" --parallel "$jobs" --target strata
      cmake --build "$build/vision" --parallel "$jobs" --target strata-vision
      printf '%s\n' "$strata_v2_src" > "$build/ready"
      ;;
    muse15glimmer|nemochonknano|sovomni1mini)
      native_standalone_source "$target_model"
      case $target_model in
        muse15glimmer)
          # Strata's HIP host code must use the matching Clang toolchain.
          local clang_flags=() clang_root
          if [[ -n $rocm_root ]]; then
            for clang_root in "$rocm_root/lib/llvm/bin" "$rocm_root/llvm/bin" "$rocm_root/bin"; do
              if [[ -x $clang_root/clang && -x $clang_root/clang++ ]]; then
                clang_flags=("-DCMAKE_C_COMPILER=$clang_root/clang" "-DCMAKE_CXX_COMPILER=$clang_root/clang++" "-DCMAKE_HIP_COMPILER=$clang_root/clang++")
                break
              fi
            done
          fi
          configure engine "$standalone_src/$standalone_subdir" \
            -DSTRATA_ENABLE_HIP=ON -DSTRATA_ENABLE_CUDA=OFF -DBUILD_TESTING=OFF \
            "-DCMAKE_HIP_ARCHITECTURES=$gpu" "${hip_flags[@]}" "${clang_flags[@]}"
          cmake --build "$build/engine" --parallel "$jobs" --target strata-glimmer
          ;;
        nemochonknano)
          configure engine "$standalone_src/$standalone_subdir" \
            -DNEMOCHONK_HIP=ON "-DCMAKE_HIP_ARCHITECTURES=$gpu" "${hip_flags[@]}"
          cmake --build "$build/engine" --parallel "$jobs" --target strata-nemochonk
          ;;
        sovomni1mini)
          configure engine "$standalone_src/$standalone_subdir" \
            -DBUILD_SHARED_LIBS=OFF -DGGML_NATIVE=OFF -DGGML_AVX2=ON -DGGML_FMA=ON -DGGML_F16C=ON \
            -DLLAMA_BUILD_SERVER=ON -DLLAMA_BUILD_APP=OFF -DLLAMA_BUILD_EXAMPLES=OFF -DLLAMA_BUILD_TESTS=ON \
            -DLLAMA_BUILD_UI=OFF -DLLAMA_USE_PREBUILT_UI=OFF -DLLAMA_CONNECT=OFF -DLLAMA_SUBPROCESS=OFF \
            -DLLAMA_OPENSSL=OFF -DLLAMA_BUILD_IS_DEV=OFF "-DLLAMA_BUILD_COMMIT=$standalone_version" \
            -DGGML_HIP=ON -DGGML_CUDA=OFF "-DCMAKE_HIP_ARCHITECTURES=$gpu" "${hip_flags[@]}"
          cmake --build "$build/engine" --parallel "$jobs" --target llama-server test-mtmd-model
          "$build/engine/bin/test-mtmd-model" -p '^ultravox$' -v > "$build/test-ultravox.log"
          grep -F '1 OK, 0 FAIL, 0 TODO, 0 not covered' "$build/test-ultravox.log"
          ;;
      esac
      printf '%s\n' "$standalone_src" > "$build/ready"
      ;;
    images)
      configure sd "$sd_src" \
        -DSD_BUILD_EXAMPLES=ON -DSD_SERVER_BUILD_FRONTEND=OFF -DSD_WEBP=OFF -DSD_WEBM=OFF -DSD_BUILD_SHARED_LIBS=OFF \
        -DGGML_NATIVE=OFF -DGGML_AVX2=ON -DGGML_FMA=ON -DGGML_F16C=ON \
        -DSD_HIPBLAS=ON -DSD_CUDA=OFF \
        "-DCMAKE_HIP_ARCHITECTURES=$gpu" "-DGPU_TARGETS=$gpu" "-DAMDGPU_TARGETS=$gpu" \
        "${hip_flags[@]}"
      cmake --build "$build/sd" --parallel "$jobs" --target sd-cli sd-server
      "$build/sd/bin/sd-cli" --help >/dev/null
      "$build/sd/bin/sd-server" --help >/dev/null
      printf '%s\n' "$sd_src" > "$build/ready"
      ;;
  esac
  echo "Built $target_model for $gpu in $build"
  exec 9>&-
}

if [[ $model == all ]]; then
  build_one qwen4
  build_one qwen38
  build_one images
  build_one muse15glimmer
  build_one nemochonknano
  build_one sovomni1mini
else
  build_one "$model"
fi
