#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=native/maya/common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

usage() {
  cat <<'HELP'
Usage: native/maya/run.sh [--gpu TARGET] [--config PATH] [--model PATH] [--mmproj PATH] [--model-name NAME] [SERVER_FLAGS...] [-- ENGINE_FLAGS...]
HELP
}

explicit_gpu=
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
    --)
      args+=("$@")
      break
      ;;
    *)
      args+=("$1")
      shift
      ;;
  esac
done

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
export INFERENIX_RT_USAGE_CMD='native/maya/run.sh'
export INFERENIX_RT_HAS_GPU_FLAG=1

for arg; do
  case $arg in
    --) break ;;
    -h|--help) exec "$py" -m inferenix inkling2mini-maya "$@" ;;
  esac
done

cfg_gpu=''
if [[ -z $explicit_gpu ]]; then
  cfg_gpu=$("$py" -m inferenix get-gpu inkling2mini "$@" 2>/dev/null || true)
fi
native_resolve_gpu maya "${explicit_gpu:-$cfg_gpu}"
native_apply_auto_visible_device

build="$work/build/$gpu/maya"
maya_src=''
if [[ -f $build/ready ]]; then
  IFS= read -r maya_src < "$build/ready"
fi
if [[ ! -f $build/ready || -z $maya_src ]]; then
  existing=$(native_existing_builds "$work" maya)
  if (( native_gpu_auto )); then
    build_cmd='native/maya/build.sh'
  else
    build_cmd="native/maya/build.sh --gpu $gpu"
  fi
  if [[ -n $existing ]]; then
    native_fail "No completed Maya build for $gpu. Run $build_cmd (existing builds: $existing)."
  else
    native_fail "No completed Maya build for $gpu. Run $build_cmd."
  fi
fi

maya_engine="$build/maya/maya-ik2"
maya_vision="$build/vision/bin/maya-vision"
native_check_runtime "$maya_engine"
if ! "$py" -c 'import jinja2, regex' >/dev/null 2>&1; then
  native_fail "Missing Maya Python dependencies (jinja2, regex) in $py. See native/maya/README.md."
fi

export PYTHONPATH="$maya_src:$maya_src/tools:$repo/runner${PYTHONPATH:+:$PYTHONPATH}"
export INFERENIX_RT_ENGINE="$maya_engine"
export INFERENIX_RT_VISION="$maya_vision"
export INFERENIX_RT_PYTHON="$py"
export INFERENIX_RT_SERVER_PY="$maya_src/serve/server.py"
export INFERENIX_RT_TOKENIZER_TOOL="$maya_src/tools/strata_tokenizer.py"
export INFERENIX_RT_CHAT_TEMPLATE="$maya_src/tools/ik2/chat_template.jinja"

exec "$py" -m inferenix inkling2mini-maya "$@"
