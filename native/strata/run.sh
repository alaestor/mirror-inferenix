#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=native/strata/common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

usage() {
  cat <<'HELP'
Usage: native/strata/run.sh {qwen4|qwen38|inkling2mini|qwenimage21} [--gpu TARGET] [--env-file PATH] [RUNNER_FLAGS...]
       native/strata/run.sh {qwen4|qwen38} {start|stop|status|logs} [--gpu TARGET] [RUNNER_FLAGS...]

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
strata_v2_src=
require_target_build() {
  local want_target=$1 target_build=$2
  if [[ ! -f $target_build/ready ]]; then
    local existing build_cmd
    existing=$(native_existing_builds "$work" "$want_target")
    if (( native_gpu_auto )); then
      build_cmd="native/strata/build.sh $want_target"
    else
      build_cmd="native/strata/build.sh $want_target --gpu $gpu"
    fi
    if [[ -n $existing ]]; then
      native_fail "No completed build for $want_target ($gpu). Run $build_cmd (existing builds: $existing)."
    else
      native_fail "No completed build for $want_target ($gpu). Run $build_cmd."
    fi
    return
  fi
}

require_build() {
  require_target_build "$target_model" "$build"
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

strata_v2_preflight() {
  local family=$1 prefix=$2
  resolve_model_gpu "$family"
  require_build
  IFS= read -r strata_v2_src < "$build/ready"
  if [[ -z $strata_v2_src || ! -f $strata_v2_src/terminal/serve/server.py ]]; then
    native_fail "Missing Strata server assets under ${strata_v2_src:-<unset>}. Run native/strata/fetch-sources.sh $target_model and native/strata/build.sh $target_model."
    return
  fi
  local py engine vision sd_cli=''
  py=$(native_python)
  native_require "$py"
  if ! "$py" -c 'import numpy, jinja2, regex, yaml, tqdm, requests, PIL, psutil, zstandard' >/dev/null 2>&1; then
    native_fail "Missing or unusable Strata server Python packages in $py (need numpy, jinja2, regex, pyyaml, tqdm, requests, pillow, psutil, zstandard). See native/strata/USAGE.md."
    return
  fi
  engine="$build/engine/strata"
  vision="$build/vision/bin/strata-vision"
  local -a check_bins=("$engine")
  if [[ -n ${STRATA_MMPROJ:-} ]]; then
    check_bins+=("$vision")
  fi
  if [[ -n ${STRATA_IMAGE_MODEL:-} || -n ${STRATA_IMAGE_VAE:-} || -n ${STRATA_IMAGE_LLM:-} ]]; then
    local img_build="$work/build/$gpu/images"
    require_target_build images "$img_build"
    sd_cli="$img_build/sd/bin/sd-cli"
    check_bins+=("$sd_cli")
  fi
  native_check_runtime "${check_bins[@]}"
  printf -v "${prefix}_engine" '%s' "$engine"
  printf -v "${prefix}_vision" '%s' "$vision"
  printf -v "${prefix}_python" '%s' "$py"
  printf -v "${prefix}_sd_cli" '%s' "$sd_cli"
  printf -v "${prefix}_sd_backend" '%s' hip
  printf -v "${prefix}_sd_missing_hint" '%s' "Run native/strata/build.sh images."
}

export_gpu_env() {
  local variable
  for variable in LD_LIBRARY_PATH HIP_VISIBLE_DEVICES ROCR_VISIBLE_DEVICES CUDA_VISIBLE_DEVICES GPU_DEVICE_ORDINAL HSA_OVERRIDE_GFX_VERSION; do
    if [[ -v $variable ]]; then export "${variable?}"; fi
  done
}

if [[ $target_model == qwenimage21 ]]; then
  if strata_has_help_flag "$@"; then
    # shellcheck source=nix/runners/qwenimage21/qwenimage21-serve.sh
    source "$runners/qwenimage21/qwenimage21-serve.sh"
    exit 0
  fi
  strata_parse_env_args "$@"
  set -- "${strata_launch_args[@]}"
  inferenix_source_env
  resolve_model_gpu QWENIMAGE21
  img_build="$work/build/$gpu/images"
  require_target_build images "$img_build"
  qwenimage21_sd_server="$img_build/sd/bin/sd-server"
  qwenimage21_sd_missing_hint='Run native/strata/build.sh images.'
  # shellcheck disable=SC2034
  qwenimage21_ui_html="$repo/frontends/qwenimage21/index.html"
  native_check_runtime "$qwenimage21_sd_server"
  qwenimage21_run() {
    export_gpu_env
    exec "$@"
  }
  # shellcheck source=nix/runners/qwenimage21/qwenimage21-serve.sh
  source "$runners/qwenimage21/qwenimage21-serve.sh"
  exit 0
fi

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

if [[ $target_model == qwen4 ]]; then
  # shellcheck disable=SC2034
  qwen4_prepare_cmd=./native/strata/prepare-qwen4.sh
  # shellcheck disable=SC2034
  qwen4_usage_cmd='native/strata/run.sh qwen4'
  # shellcheck disable=SC2034
  qwen4_has_gpu_flag=1
  qwen4_engine=
  qwen4_backend=hip
  qwen4_vision=
  qwen4_python=
  qwen4_sd_cli=
  qwen4_sd_backend=hip
  qwen4_sd_missing_hint='Run native/strata/build.sh images.'
  qwen4_preflight() {
    strata_v2_preflight QWEN4 qwen4
  }
  qwen4_run() {
    export_gpu_env
    strata_service_run_local strata-qwen4.service \
      -p "MemoryMax=$(inferenix_memory_max_value "${STRATA_QWEN4_MEMORY_MAX:-}")" -p MemorySwapMax=0 \
      env "PYTHONPATH=$strata_v2_src/terminal${PYTHONPATH:+:$PYTHONPATH}" "$@"
  }
  qwen4_serve() {
    # shellcheck source=nix/runners/qwen4/qwen4-inputs.sh
    source "$runners/qwen4/qwen4-inputs.sh"
    # shellcheck source=nix/runners/qwen4/qwen4-serve.sh
    source "$runners/qwen4/qwen4-serve.sh"
  }
  if strata_has_help_flag "$@"; then qwen4_serve "$@"; exit 0; fi
  case ${1:-} in
    status|stop) native_require systemctl ;;
    logs) native_require journalctl ;;
    *) native_require systemctl systemd-run jq ;;
  esac
  # shellcheck source=nix/runners/service-launcher.sh
  source "$runners/service-launcher.sh"
  strata_service_dispatch_local strata-qwen4.service true qwen4_serve "$@"
  exit
fi

# shellcheck disable=SC2034
qwen38_prepare_cmd=./native/strata/prepare-qwen38.sh
# shellcheck disable=SC2034
qwen38_usage_cmd='native/strata/run.sh qwen38'
# shellcheck disable=SC2034
qwen38_has_gpu_flag=1
qwen38_engine=
qwen38_backend=hip
qwen38_vision=
qwen38_python=
qwen38_sd_cli=
qwen38_sd_backend=hip
qwen38_sd_missing_hint='Run native/strata/build.sh images.'
qwen38_preflight() {
  strata_v2_preflight QWEN38 qwen38
}
qwen38_run() {
  export_gpu_env
  strata_service_run_local strata-qwen38.service \
    -p "MemoryMax=$(inferenix_memory_max_value "${STRATA_QWEN38_MEMORY_MAX:-}")" -p MemorySwapMax=0 \
    "$BASH" "$runners/qwen38/memory-preflight.sh" \
    env "PYTHONPATH=$strata_v2_src/terminal${PYTHONPATH:+:$PYTHONPATH}" "$@"
}
qwen38_serve() {
  # shellcheck source=nix/runners/qwen38/qwen38-inputs.sh
  source "$runners/qwen38/qwen38-inputs.sh"
  # shellcheck source=nix/runners/qwen38/qwen38-serve.sh
  source "$runners/qwen38/qwen38-serve.sh"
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
