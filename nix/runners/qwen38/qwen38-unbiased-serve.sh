# shellcheck shell=bash
qwen38_unbiased_usage() {
  local cmd=${qwen38_usage_cmd:-${0##*/}}
  local gpu_synopsis='' gpu_opt='' doc_ref='nix/USAGE.md'
  if [[ ${qwen38_has_gpu_flag:-0} == 1 ]]; then
    gpu_synopsis=' [--gpu TARGET]'
    gpu_opt=$'  --gpu TARGET                    AMD GPU target, e.g. gfx1100 (default: auto-detect)\n'
    doc_ref='native/strata/USAGE.md'
  fi
  cat <<HELP
Usage: $cmd$gpu_synopsis [--env-file PATH] [MODEL.gguf PREPARED_DIR] [SERVER_FLAGS...] [-- ENGINE_FLAGS...]

Serve Qwen3.8 Flash-Next on UnbiasedStrata behind the unbiased-strata HTTP server.

Runner options:
${gpu_opt}  --env-file PATH                 Source PATH instead of .env (overrides INFERENIX_ENV_FILE)
  --ctx TOKENS                    Context window size (overrides INFERENIX_CTX_QWEN38)
  --mmproj PATH                   Vision projector GGUF
  --image-max-tokens N            Maximum vision tokens per image
  --model-name, --alias, -a NAME  Served API model name
  -h, --help                      Show this help and exit

Pass-through flags:
  SERVER_FLAGS                    Extra flags forwarded to the HTTP server (unbiased-strata),
                                  e.g. --host 0.0.0.0 --port 8081 --temp 0.6
  -- ENGINE_FLAGS                 Literal '--' separator followed by flags forwarded to
                                  the strata engine, e.g. -- --kv q4_0 --ple-io mmap

Examples:
  $cmd
  $cmd --port 8081 -- --ple-io direct

Config: reads --env-file, INFERENIX_ENV_FILE, or .env (see .env.template and $doc_ref).
HELP
}

strata_parse_env_args "$@"
set -- "${strata_launch_args[@]}"
if strata_has_help_flag "$@"; then
  qwen38_unbiased_usage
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
