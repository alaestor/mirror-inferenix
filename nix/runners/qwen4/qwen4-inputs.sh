# shellcheck shell=bash
qwen4_warn() { printf 'qwen4: warning: %s\n' "$*" >&2; }
qwen4_fail() { printf 'qwen4: %s\n' "$*" >&2; return 2; }

qwen4_is_truthy() {
  case ${1:-} in
    1|true|TRUE|yes|YES|on|ON) return 0 ;;
    *) return 1 ;;
  esac
}

qwen4_check_model() {
  if [[ -z $1 || ! -f $1 || ! -r $1 || ! -s $1 ]]; then
    qwen4_fail "Set INFERENIX_MODEL_QWEN4 or pass a readable, nonempty model GGUF. Got: ${1:-<unset>}"
    return
  fi
  if [[ $1 != *.gguf ]]; then
    qwen4_warn "Model path does not end in .gguf: $1. The backend will check its format."
  fi
}

qwen4_resolve_ple_model() {
  local model=$1 explicit=${2:-}
  if [[ -n $explicit ]]; then
    printf '%s\n' "$explicit"
    return 0
  fi
  if [[ $model == *-00001-of-00002.gguf ]]; then
    printf '%s\n' "${model%-00001-of-00002.gguf}-00002-of-00002.gguf"
    return 0
  fi
  qwen4_fail "Could not derive PLE shard 2 from $model. Set INFERENIX_PLE_MODEL_QWEN4 explicitly."
}

qwen4_check_ple_model() {
  if [[ -z $1 || ! -f $1 || ! -r $1 || ! -s $1 ]]; then
    qwen4_fail "PLE shard 2 is missing or unreadable: ${1:-<unset>}. Set INFERENIX_PLE_MODEL_QWEN4 or place shard 2 beside shard 1."
    return
  fi
}

qwen4_check_mmproj() {
  if [[ -n $1 && ( ! -f $1 || ! -r $1 || ! -s $1 ) ]]; then
    qwen4_fail "Vision projector (mmproj) is not a readable, nonempty file: $1"
    return
  fi
}

qwen4_check_pack() {
  local kind=$1 path=$2 file
  local -a files
  case $kind in
    pack) files=(dense.bin index.txt native_experts.txt expert-profile.bin tokenizer/vocab.json) ;;
    mtp) files=(dense.bin dense.txt experts.bin experts.txt) ;;
    *) return 2 ;;
  esac
  if [[ ! -d $path ]]; then
    qwen4_warn "No $kind directory at $path."
    return 1
  fi
  local status=0
  for file in "${files[@]}"; do
    if [[ ! -f $path/$file || ! -r $path/$file || ! -s $path/$file ]]; then
      qwen4_warn "Expected readable, nonempty $kind file: $path/$file"
      status=1
    fi
  done
  return "$status"
}
