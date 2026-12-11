# shellcheck shell=bash
strata_parse_env_args "$@"
set -- "${strata_launch_args[@]}"
if [[ ${1:-} == --help || ${1:-} == -h ]]; then
  echo 'Usage: serve [--env-file PATH] [MODEL.gguf PREPARED_DIR] [frontend options] [-- engine options]'
  exit 0
fi
load_qwen38_env
if (( $# )) && [[ $1 != -* ]]; then
  if (( $# < 2 )) || [[ $2 == -* || -z $2 ]]; then
    qwen38_fail 'A positional model path requires a prepared directory.'
  fi
  STRATA_MODEL=$1
  STRATA_PREPARED_DIR=$2
  shift 2
fi
qwen38_check_model "$STRATA_MODEL"
strata_configure_args "$@"

pack=$STRATA_PREPARED_DIR/pack
mtp=$STRATA_PREPARED_DIR/mtp
if [[ ! -d $pack ]]; then
  if [[ -f $STRATA_PREPARED_DIR/dense.bin || -f $STRATA_PREPARED_DIR/native_experts.txt ]]; then
    if [[ $STRATA_PREPARED_DIR == */pack ]]; then
      qwen38_fail "$STRATA_PREPARED_DIR is the pack/ directory itself. Set INFERENIX_PREPARED_DIR_QWEN38 to its parent directory (${STRATA_PREPARED_DIR%/pack})." || return
    elif [[ $STRATA_PREPARED_DIR == pack ]]; then
      qwen38_fail "$STRATA_PREPARED_DIR is the pack/ directory itself. Set INFERENIX_PREPARED_DIR_QWEN38 to its parent directory (.)." || return
    else
      qwen38_fail "$STRATA_PREPARED_DIR looks like a pack/ directory itself. Set INFERENIX_PREPARED_DIR_QWEN38 to a parent directory containing pack/." || return
    fi
  fi
  qwen38_fail "Missing prepared pack directory: $pack. Run ${qwen38_prepare_cmd:-nix run .#prepare-qwen38} first (or check INFERENIX_PREPARED_DIR_QWEN38)." || return
fi
qwen38_check_pack pack "$pack" ||
  qwen38_warn 'Trying the supplied pack anyway. If the backend fails, check the model and pack or run prepare into a fresh directory.'
qwen38_warn_provenance "$pack" "$STRATA_MODEL"
draft_args=()
if [[ -d $mtp ]]; then
  qwen38_check_pack mtp "$mtp" ||
    qwen38_warn 'Trying the supplied draft pack anyway.'
  draft_args=(--mtp "$mtp")
else
  qwen38_warn "No draft pack at $mtp. Serving without MTP."
fi

if declare -F qwen38_preflight >/dev/null; then qwen38_preflight; fi

export LLAMA_ARG_OFFLINE=1
qwen38_run "$qwen38_frontend" --engine strata --model "$STRATA_MODEL" \
  "${strata_server_args[@]}" -- \
  --native "$STRATA_MODEL" --pack "$pack" "${draft_args[@]}" --spec 4 \
  --expert-profile "$pack/expert-profile.bin" --expert-cache auto --prefill auto \
  --resident-experts --ple-io "${STRATA_QWEN38_PLE_IO:-mmap}" \
  --vram-reserve-mib "${STRATA_QWEN38_VRAM_RESERVE_MIB:-4096}" \
  "${strata_engine_args[@]}"
