#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=native/maya/common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

usage() {
  cat <<'HELP'
Usage: native/maya/run.sh [--gpu gfx1100] [--env-file PATH] [--mmproj PATH] [server options] [-- maya-ik2 options]
HELP
}
if [[ ${1:-} == --help || ${1:-} == -h ]]; then usage; exit 0; fi
gpu=gfx1100
if [[ ${1:-} == --gpu ]]; then
  gpu=${2:-}
  native_gpu "$gpu"
  shift 2
fi
build="$work/build/$gpu/maya"
runners=$repo/nix/runners
# shellcheck source=nix/runners/launcher-common.sh
source "$runners/launcher-common.sh"

maya_src=
if [[ -f $build/ready ]]; then
  IFS= read -r maya_src < "$build/ready"
fi
maya_engine="$build/maya/maya-ik2"
maya_vision="$build/vision/bin/maya-vision"
maya_python=python3
if [[ -x $repo/.venv/bin/python ]]; then maya_python=$repo/.venv/bin/python; fi
maya_server="$maya_src/serve/server.py"
maya_tokenizer_tool="$maya_src/tools/strata_tokenizer.py"
maya_chat_template="$maya_src/tools/ik2/chat_template.jinja"

inkling2mini_maya_preflight() {
  [[ -f $build/ready && -n $maya_src ]] ||
    native_fail "No completed Maya build for $gpu. Run native/maya/build.sh --gpu $gpu."
  native_require jq realpath stat sha256sum "$maya_python"
  native_check_runtime "$maya_engine"
  if ! "$maya_python" -c 'import jinja2, regex' >/dev/null 2>&1; then
    native_fail "Missing Maya Python dependencies (jinja2, regex) in $maya_python. See native/maya/README.md."
  fi
  export PYTHONPATH="$maya_src:$maya_src/tools${PYTHONPATH:+:$PYTHONPATH}"
}

# shellcheck source=nix/runners/inkling2mini/maya-launch.sh
source "$runners/inkling2mini/maya-launch.sh"
