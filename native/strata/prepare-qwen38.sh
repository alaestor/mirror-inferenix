#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=native/strata/common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
# shellcheck source=native/strata/sources.sh
source "$native_dir/sources.sh"

py=$(native_python)
native_require "$py"
export PYTHONPATH="$repo/runner${PYTHONPATH:+:$PYTHONPATH}"

if [[ ${1:-} == --help || ${1:-} == -h ]]; then
  exec "$py" -m inferenix prepare-qwen38 "$@"
fi

native_source_paths qwen38
export PYTHONPATH="$strata_v2_src/terminal:$repo/runner${PYTHONPATH:+:$PYTHONPATH}"
export STRATA_GGUF_PY="$strata_v2_src/engine/third_party/strata-gguf-py"
export INFERENIX_RT_PYTHON="$py"
export INFERENIX_RT_TOOLS_DIR="$strata_v2_src/terminal/tools"
export INFERENIX_RT_DATA_DIR="$strata_v2_src/terminal/data"

exec "$py" -m inferenix prepare-qwen38 "$@"
