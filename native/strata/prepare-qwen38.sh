#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=native/strata/common.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
# shellcheck source=native/strata/sources.sh
source "$native_dir/sources.sh"

qwen38_prepare_dependencies() {
  native_require jq sha256sum cat mkdir mktemp cp mv rm
  native_source_paths qwen38
  if [[ ! -f $strata_v2_src/terminal/tools/iq_pack.py || ! -d $strata_v2_src/engine/third_party/strata-gguf-py ]]; then
    native_fail 'Packing tools are missing. Run native/strata/fetch-sources.sh qwen38 first.'
    return
  fi
  qwen38_python=$(native_python)
  native_require "$qwen38_python"
  if ! "$qwen38_python" -c 'import numpy, regex, yaml, tqdm' > /dev/null 2>&1; then
    native_fail "Missing or unusable Qwen preparation packages in $qwen38_python (need numpy, regex, pyyaml, tqdm). See native/strata/USAGE.md."
    return
  fi
  # shellcheck disable=SC2034
  qwen38_pack_tools=$strata_v2_src/terminal/tools
  # shellcheck disable=SC2034
  qwen38_pack_data=$strata_v2_src/terminal/data
  export PYTHONPATH="$strata_v2_src/terminal${PYTHONPATH:+:$PYTHONPATH}"
  export STRATA_GGUF_PY="$strata_v2_src/engine/third_party/strata-gguf-py"
}

# shellcheck source=nix/runners/launcher-common.sh
source "$repo/nix/runners/launcher-common.sh"
# shellcheck source=nix/runners/qwen38/qwen38-inputs.sh
source "$repo/nix/runners/qwen38/qwen38-inputs.sh"
# shellcheck source=nix/runners/qwen38/qwen38-prepare.sh
source "$repo/nix/runners/qwen38/qwen38-prepare.sh"
