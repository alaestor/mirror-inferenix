#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=native/maya/common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

usage() {
  cat <<'HELP'
Usage: native/maya/run.sh [--gpu TARGET] [--env-file PATH] [--model PATH] [--mmproj PATH] [--model-name NAME] [SERVER_FLAGS...] [-- ENGINE_FLAGS...]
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

runners=$repo/nix/runners
# shellcheck source=nix/runners/launcher-common.sh
source "$runners/launcher-common.sh"

# shellcheck disable=SC2034
maya_usage_cmd='native/maya/run.sh'
# shellcheck disable=SC2034
maya_has_gpu_flag=1

build=
maya_src=
maya_engine=
maya_vision=
maya_python=
maya_server=
maya_tokenizer_tool=
maya_chat_template=

inkling2mini_maya_preflight() {
  local resolved_env='' existing build_cmd
  if [[ -z $explicit_gpu ]]; then
    inferenix_apply INKLING2MINI GPU resolved_env
  fi
  native_resolve_gpu maya "${explicit_gpu:-$resolved_env}"
  native_apply_auto_visible_device
  build="$work/build/$gpu/maya"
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
    return
  fi
  maya_engine="$build/maya/maya-ik2"
  maya_vision="$build/vision/bin/maya-vision"
  maya_python=$(native_python)
  maya_server="$maya_src/serve/server.py"
  maya_tokenizer_tool="$maya_src/tools/strata_tokenizer.py"
  maya_chat_template="$maya_src/tools/ik2/chat_template.jinja"

  native_require jq realpath stat sha256sum "$maya_python"
  native_check_runtime "$maya_engine"
  if ! "$maya_python" -c 'import jinja2, regex' >/dev/null 2>&1; then
    native_fail "Missing Maya Python dependencies (jinja2, regex) in $maya_python. See native/maya/README.md."
  fi
  export PYTHONPATH="$maya_src:$maya_src/tools${PYTHONPATH:+:$PYTHONPATH}"
}

# shellcheck source=nix/runners/inkling2mini/maya-launch.sh
source "$runners/inkling2mini/maya-launch.sh"
