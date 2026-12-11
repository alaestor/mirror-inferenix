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
Usage: native/strata/build.sh {qwen38|inkling2mini|all} [--gpu TARGET] [--jobs N]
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
  qwen38|inkling2mini|all) ;;
  *) native_fail "Unknown model: ${model:-<unset>}. Choose qwen38, inkling2mini, or all." ;;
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
if [[ ! -f $strata_src/CMakeLists.txt || ! -f $strata_src/third_party/llama.cpp/ggml/CMakeLists.txt ||
  ( $model != qwen38 && ! -f $inkling_src/engine/src/inkling2/CMakeLists.txt ) ]]; then
  native_fail "Pinned sources are missing. Run native/strata/fetch-sources.sh $model first."
fi

native_rocm_cmake_env

build_one() {
  local target_model=$1
  local hip_flags=() hip_cxx
  if [[ $target_model == inkling2mini ]]; then
    if [[ -n ${INFERENIX_NATIVE_HIPCC:-} ]]; then
      hip_cxx=$(command -v "$INFERENIX_NATIVE_HIPCC") ||
        native_fail "Cannot find the compiler set by INFERENIX_NATIVE_HIPCC: $INFERENIX_NATIVE_HIPCC. Fix the path or unset it for automatic discovery."
      if [[ $hip_cxx != /* ]]; then hip_cxx="$PWD/$hip_cxx"; fi
      hip_flags+=("-DSTRATA_HIP_CXX=$hip_cxx")
    fi
    if [[ -n $rocm_root ]]; then
      hip_flags+=("-DSTRATA_ROCM_PATH=$rocm_root")
    fi
  elif [[ -n $rocm_root ]]; then
    hip_flags+=("-DCMAKE_HIP_COMPILER_ROCM_ROOT=$rocm_root")
  fi

  local build="$work/build/$gpu/$target_model"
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
  local frontend_flags=(-DSTRATA_ENABLE_CUDA=OFF -DSTRATA_BUILD_TESTS=OFF -DSTRATA_PORTABLE=ON -DBUILD_SHARED_LIBS=OFF)
  if [[ $target_model == qwen38 ]]; then
    configure strata "$strata_src" "${frontend_flags[@]}" \
      -DSTRATA_ENABLE_HIP=ON "-DCMAKE_HIP_ARCHITECTURES=$gpu" "${hip_flags[@]}"
    cmake --build "$build/strata" --parallel "$jobs" --target unbiased-strata strata strata-device native_expert_parity
  else
    configure engine "$inkling_src/engine/src/inkling2" \
      -DSTRATA_ENABLE_HIP=ON "-DSTRATA_HIP_ARCHS=$gpu" "${hip_flags[@]}"
    configure frontend "$strata_src" "${frontend_flags[@]}" -DSTRATA_ENABLE_HIP=OFF
    cmake --build "$build/engine" --parallel "$jobs" --target strata-inkling
    "$build/engine/strata-inkling" --version
    cmake --build "$build/frontend" --parallel "$jobs" --target unbiased-strata
  fi
  printf '%s\n' "$strata_src" > "$build/ready"
  echo "Built $target_model for $gpu in $build"
  exec 9>&-
}

if [[ $model == all ]]; then
  build_one inkling2mini
  build_one qwen38
else
  build_one "$model"
fi
