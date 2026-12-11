#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=native/strata/common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

usage() {
  cat <<'HELP'
Usage: native/strata/run.sh {qwen38|inkling2mini} [--gpu TARGET] [--env-file PATH] [RUNNER_FLAGS...]
       native/strata/run.sh qwen38 {start|stop|status|logs} [--gpu TARGET] [RUNNER_FLAGS...]

Run `native/strata/run.sh <model> --help` for model-specific options and examples.
HELP
}

if [[ ${1:-} == --help || ${1:-} == -h ]]; then usage; exit 0; fi

target_model='' explicit_gpu=''
args=()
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
    --env-file)
      args+=("$1")
      if (( $# >= 2 )); then args+=("$2"); shift 2; else shift; fi
      ;;
    --)
      args+=("$@")
      break
      ;;
    *)
      if [[ -z $target_model && $1 != -* ]]; then
        target_model=$1
      else
        args+=("$1")
      fi
      shift
      ;;
  esac
done

native_model "$target_model"
if [[ -n $explicit_gpu ]]; then native_gpu "$explicit_gpu"; fi
set -- "${args[@]}"

runners=$repo/nix/runners
# shellcheck source=nix/runners/launcher-common.sh
source "$runners/launcher-common.sh"

build=
require_build() {
  if [[ ! -f $build/ready ]]; then
    local existing build_cmd
    existing=$(native_existing_builds "$work" "$target_model")
    if (( native_gpu_auto )); then
      build_cmd="native/strata/build.sh $target_model"
    else
      build_cmd="native/strata/build.sh $target_model --gpu $gpu"
    fi
    if [[ -n $existing ]]; then
      native_fail "No completed build for $target_model ($gpu). Run $build_cmd (existing builds: $existing)."
    else
      native_fail "No completed build for $target_model ($gpu). Run $build_cmd."
    fi
    return
  fi
}

resolve_model_gpu() {
  local family=$1 resolved_env=''
  if [[ -z $explicit_gpu ]]; then
    inferenix_apply "$family" GPU resolved_env
  fi
  native_resolve_gpu "$target_model" "${explicit_gpu:-$resolved_env}"
  native_apply_auto_visible_device
  build="$work/build/$gpu/$target_model"
}

if [[ $target_model == inkling2mini ]]; then
  # shellcheck disable=SC2034
  inkling2mini_usage_cmd='native/strata/run.sh inkling2mini'
  # shellcheck disable=SC2034
  inkling2mini_has_gpu_flag=1
  inkling2mini_frontend=
  inkling2mini_engine=
  inkling2mini_preflight() {
    resolve_model_gpu INKLING2MINI
    inkling2mini_frontend="$build/frontend/unbiased-strata"
    inkling2mini_engine="$build/engine/strata-inkling"
    require_build
    native_check_runtime "$inkling2mini_frontend" "$inkling2mini_engine"
  }
  # shellcheck source=nix/runners/inkling2mini/launch.sh
  source "$runners/inkling2mini/launch.sh"
  exit
fi

qwen38_frontend=
qwen38_engine=
# shellcheck disable=SC2034
qwen38_prepare_cmd=./native/strata/prepare-qwen38.sh
# shellcheck disable=SC2034
qwen38_usage_cmd='native/strata/run.sh qwen38'
# shellcheck disable=SC2034
qwen38_has_gpu_flag=1
qwen38_preflight() {
  resolve_model_gpu QWEN38
  qwen38_frontend="$build/strata/unbiased-strata"
  qwen38_engine="$build/strata/strata"
}
qwen38_run() {
  local device="$build/strata/strata-device" variable
  require_build
  for variable in LD_LIBRARY_PATH HIP_VISIBLE_DEVICES ROCR_VISIBLE_DEVICES CUDA_VISIBLE_DEVICES GPU_DEVICE_ORDINAL HSA_OVERRIDE_GFX_VERSION; do
    if [[ -v $variable ]]; then export "${variable?}"; fi
  done
  native_check_runtime "$qwen38_frontend" "$qwen38_engine" "$device"
  if ! "$device" >/dev/null; then
    native_fail "Qwen3.8 could not initialize its GPU. Check ROCm, device access, and the build target ($gpu)."
    return
  fi
  strata_service_run_local strata-qwen38.service \
    -p "MemoryMax=${STRATA_QWEN38_MEMORY_MAX:-48G}" -p MemorySwapMax=0 \
    "$BASH" "$runners/qwen38/memory-preflight.sh" "$@"
}
qwen38_serve() {
  # shellcheck source=nix/runners/qwen38/qwen38-inputs.sh
  source "$runners/qwen38/qwen38-inputs.sh"
  # shellcheck source=nix/runners/qwen38/qwen38-unbiased-serve.sh
  source "$runners/qwen38/qwen38-unbiased-serve.sh"
}

if strata_has_help_flag "$@"; then qwen38_serve "$@"; exit 0; fi
case ${1:-} in
  status|stop) native_require systemctl ;;
  logs) native_require journalctl ;;
  *) native_require systemctl systemd-run jq stat ;;
esac
# shellcheck source=nix/runners/service-launcher.sh
source "$runners/service-launcher.sh"
strata_service_dispatch_local strata-qwen38.service true qwen38_serve "$@"
