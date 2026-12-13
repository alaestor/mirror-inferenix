#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=native/strata/common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
# shellcheck source=native/strata/sources.sh
source "$native_dir/sources.sh"

qwen4_prepare_dependencies() {
  native_require jq sha256sum cat mkdir mktemp cp mv rm
  native_source_paths qwen4
  if [[ ! -f $strata_v2_src/terminal/tools/qwen4_split_gguf.py || ! -d $strata_v2_src/engine/third_party/strata-gguf-py ]]; then
    native_fail 'Packing tools are missing. Run native/strata/fetch-sources.sh qwen4 first.'
    return
  fi
  qwen4_python=$(native_python)
  native_require "$qwen4_python"
  if ! "$qwen4_python" -c 'import numpy, regex, yaml, tqdm' > /dev/null 2>&1; then
    native_fail "Missing or unusable Qwen preparation packages in $qwen4_python (need numpy, regex, pyyaml, tqdm). See native/strata/USAGE.md."
    return
  fi
  # shellcheck disable=SC2034
  qwen4_tools=$strata_v2_src/terminal/tools
  # shellcheck disable=SC2034
  qwen4_data=$strata_v2_src/terminal/data
  export PYTHONPATH="$strata_v2_src/terminal${PYTHONPATH:+:$PYTHONPATH}"
  export STRATA_GGUF_PY="$strata_v2_src/engine/third_party/strata-gguf-py"
}

# shellcheck source=nix/runners/launcher-common.sh
source "$repo/nix/runners/launcher-common.sh"
# shellcheck source=nix/runners/qwen4/qwen4-inputs.sh
source "$repo/nix/runners/qwen4/qwen4-inputs.sh"
# shellcheck source=nix/runners/qwen4/qwen4-prepare.sh
source "$repo/nix/runners/qwen4/qwen4-prepare.sh"
