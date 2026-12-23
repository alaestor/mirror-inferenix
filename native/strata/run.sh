#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=native/strata/common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

usage() {
  cat <<'HELP'
Usage: native/strata/run.sh {qwen4|qwen38|qwenimage21|muse15glimmer|nemochonknano|sovomni1mini} [--gpu TARGET] [--config PATH] [RUNNER_FLAGS...]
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
    --config)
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

for arg; do
  case $arg in
    --) break ;;
    --engine|--engine=*)
      printf '%s\n' 'inferenix: --engine is managed by this runner. Pass engine flags after --.' >&2
      exit 2
      ;;
  esac
done

py=$(native_python)
native_require "$py"
export PYTHONPATH="$repo/runner${PYTHONPATH:+:$PYTHONPATH}"

has_help_flag() {
  local arg
  for arg; do
    case $arg in
      --) return 1 ;;
      -h|--help) return 0 ;;
    esac
  done
  return 1
}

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

resolve_model_gpu() {
  local family=$1 cfg_gpu=''
  shift
  if [[ -z $explicit_gpu ]]; then
    cfg_gpu=$("$py" -m inferenix get-gpu "$family" "$@" 2>/dev/null || true)
  fi
  native_resolve_gpu "$target_model" "${explicit_gpu:-$cfg_gpu}"
  native_apply_auto_visible_device
  build="$work/build/$gpu/$target_model"
}

export_gpu_env() {
  local variable
  for variable in LD_LIBRARY_PATH HIP_VISIBLE_DEVICES ROCR_VISIBLE_DEVICES CUDA_VISIBLE_DEVICES GPU_DEVICE_ORDINAL HSA_OVERRIDE_GFX_VERSION; do
    if [[ -v $variable ]]; then export "${variable?}"; fi
  done
}

if [[ $target_model == qwenimage21 ]]; then
  export INFERENIX_RT_USAGE_CMD='native/strata/run.sh qwenimage21'
  export INFERENIX_RT_SD_MISSING_HINT='Run native/strata/build.sh images.'
  export INFERENIX_RT_UI_HTML="$repo/frontends/qwenimage21/index.html"
  export INFERENIX_RT_SD_BACKEND=hip
  if has_help_flag "$@"; then
    exec "$py" -m inferenix qwenimage21 "$@"
  fi
  resolve_model_gpu qwenimage21 "$@"
  img_build="$work/build/$gpu/images"
  require_target_build images "$img_build"
  sd_server="$img_build/sd/bin/sd-server"
  native_check_runtime "$sd_server"
  export_gpu_env
  export INFERENIX_RT_SD_SERVER="$sd_server"
  exec "$py" -m inferenix qwenimage21 "$@"
fi

case $target_model in
  muse15glimmer|nemochonknano|sovomni1mini)
    if has_help_flag "$@"; then exec "$py" -m inferenix "$target_model" "$@"; fi
    resolve_model_gpu "$target_model" "$@"
    require_target_build "$target_model" "$build"
    case $target_model in
      muse15glimmer)
        IFS= read -r standalone_src < "$build/ready"
        if [[ -z $standalone_src || ! -f $standalone_src/terminal/serve/server.py ]]; then
          native_fail "Missing Strata server assets under ${standalone_src:-<unset>}. Run native/strata/fetch-sources.sh $target_model and native/strata/build.sh $target_model."
        fi
        if ! "$py" -c 'import numpy, jinja2, regex, yaml, tqdm, requests, PIL, psutil, zstandard' >/dev/null 2>&1; then
          native_fail 'Missing Strata HTTP frontend Python dependencies. See native/strata/USAGE.md.'
        fi
        export PYTHONPATH="$standalone_src/terminal:$PYTHONPATH"
        binary="$build/engine/strata-glimmer"; runtime_var=INFERENIX_RT_STRATA_GLIMMER
        ;;
      nemochonknano)
        native_require systemd-run
        binary="$build/engine/strata-nemochonk"; runtime_var=INFERENIX_RT_NEMOCHONK
        ;;
      sovomni1mini) binary="$build/engine/bin/llama-server"; runtime_var=INFERENIX_RT_LLAMA_SERVER ;;
    esac
    native_check_runtime "$binary"
    export_gpu_env
    export "$runtime_var=$binary"
    exec "$py" -m inferenix "$target_model" "$@"
    ;;
esac

# qwen4 or qwen38
export INFERENIX_RT_USAGE_CMD="native/strata/run.sh $target_model"
export INFERENIX_RT_PREPARE_CMD="./native/strata/prepare-$target_model.sh"
export INFERENIX_RT_HAS_GPU_FLAG=1
export INFERENIX_RT_BACKEND=hip
export INFERENIX_RT_SD_BACKEND=hip
export INFERENIX_RT_SD_MISSING_HINT='Run native/strata/build.sh images.'
export INFERENIX_RT_SUPERVISED=1
export INFERENIX_RT_SYSTEMD_MODE=local

if has_help_flag "$@"; then
  exec "$py" -m inferenix "$target_model" "$@"
fi

case ${1:-} in
  status|stop)
    native_require systemctl
    exec "$py" -m inferenix service-dispatch "strata-$target_model.service" 1 local "$py" -m inferenix "$target_model" -- "$@"
    ;;
  logs)
    native_require journalctl
    exec "$py" -m inferenix service-dispatch "strata-$target_model.service" 1 local "$py" -m inferenix "$target_model" -- "$@"
    ;;
  start)
    native_require systemctl systemd-run
    ;;
  *)
    native_require systemctl systemd-run
    ;;
esac

resolve_model_gpu "$target_model" "$@"
require_target_build "$target_model" "$build"
IFS= read -r strata_v2_src < "$build/ready"
if [[ -z $strata_v2_src || ! -f $strata_v2_src/terminal/serve/server.py ]]; then
  native_fail "Missing Strata server assets under ${strata_v2_src:-<unset>}. Run native/strata/fetch-sources.sh $target_model and native/strata/build.sh $target_model."
fi
if ! "$py" -c 'import numpy, jinja2, regex, yaml, tqdm, requests, PIL, psutil, zstandard' >/dev/null 2>&1; then
  native_fail "Missing or unusable Strata server Python packages in $py (need numpy, jinja2, regex, pyyaml, tqdm, requests, pillow, psutil, zstandard). See native/strata/USAGE.md."
fi

engine="$build/engine/strata"
vision="$build/vision/bin/strata-vision"
sd_cli=''
img_build="$work/build/$gpu/images"
if [[ -f $img_build/ready && -x $img_build/sd/bin/sd-cli ]]; then
  sd_cli="$img_build/sd/bin/sd-cli"
fi
native_check_runtime "$engine"
export_gpu_env

export PYTHONPATH="$strata_v2_src/terminal:$repo/runner${PYTHONPATH:+:$PYTHONPATH}"
export INFERENIX_RT_ENGINE="$engine"
export INFERENIX_RT_VISION="$vision"
export INFERENIX_RT_PYTHON="$py"
export INFERENIX_RT_DATA_DIR="$strata_v2_src/terminal/data"
export INFERENIX_RT_SD_CLI="$sd_cli"
if [[ $target_model == qwen38 ]]; then
  export INFERENIX_RT_PREFLIGHT_CMD="$py"$'\0'"-m"$'\0'"inferenix"$'\0'"memory-preflight"$'\0'"--"
fi

exec "$py" -m inferenix service-dispatch "strata-$target_model.service" 1 local "$py" -m inferenix "$target_model" -- "$@"
