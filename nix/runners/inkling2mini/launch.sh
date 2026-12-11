# shellcheck shell=bash
inkling2mini_usage() {
  local cmd=${inkling2mini_usage_cmd:-${0##*/}}
  local gpu_synopsis='' gpu_opt='' doc_ref='nix/USAGE.md'
  if [[ ${inkling2mini_has_gpu_flag:-0} == 1 ]]; then
    gpu_synopsis=' [--gpu TARGET]'
    gpu_opt=$'  --gpu TARGET                    AMD GPU target, e.g. gfx1100 (default: auto-detect)\n'
    doc_ref='native/strata/USAGE.md'
  fi
  cat <<HELP
Usage: $cmd$gpu_synopsis [--env-file PATH] [--model PATH] [--model-name NAME] [SERVER_FLAGS...] [-- ENGINE_FLAGS...]

Serve Inkling 2 Mini on Niko Strata (HIP) behind the unbiased-strata HTTP server.

Runner options:
${gpu_opt}  --env-file PATH                 Source PATH instead of .env (overrides INFERENIX_ENV_FILE)
  --model, -m PATH                Local Inkling 2 Mini GGUF (overrides INFERENIX_MODEL_INKLING2MINI)
  --model-name, --alias, -a NAME  Served API model name (default: inkling-2-mini)
  -h, --help                      Show this help and exit

Pass-through flags:
  SERVER_FLAGS                    Extra flags forwarded to the HTTP server (unbiased-strata),
                                  e.g. --host 0.0.0.0 --port 8081 --temp 0.6
  -- ENGINE_FLAGS                 Literal '--' separator followed by flags forwarded to
                                  the strata-inkling engine, e.g. -- --kv fp8 --max-context 8192

Examples:
  $cmd --model /path/to/inkling-2-mini.gguf
  $cmd --model /path/to/inkling-2-mini.gguf --port 8081 -- --kv fp8

Config: reads --env-file, INFERENIX_ENV_FILE, or .env (see .env.template and $doc_ref).
HELP
}

strata_parse_env_args "$@"
# shellcheck disable=SC2154
set -- "${strata_launch_args[@]}"
if strata_has_help_flag "$@"; then
  inkling2mini_usage
  exit 0
fi

inferenix_source_env || exit $?
inferenix_apply_frontend INKLING2MINI
inferenix_apply INKLING2MINI MODEL STRATA_INKLING2MINI_MODEL
inferenix_apply INKLING2MINI MODEL_NAME STRATA_INKLING2MINI_MODEL_NAME
inferenix_apply INKLING2MINI CTX STRATA_INKLING2MINI_CTX
inferenix_apply INKLING2MINI KV STRATA_INKLING2MINI_KV
inferenix_apply INKLING2MINI DRAFT STRATA_INKLING2MINI_DRAFT
inferenix_apply INKLING2MINI VRAM_RESERVE_MIB STRATA_INKLING2MINI_VRAM_RESERVE_MIB
strata_configure_sampling

front_args=()
engine_args=()
while (( $# )); do
  if [[ "$1" == -- ]]; then
    shift
    engine_args=("$@")
    break
  elif [[ "$1" == --engine || "$1" == --engine=* ]]; then
    echo "--engine is managed by this runner. Pass engine flags after '--', e.g.: ${inkling2mini_usage_cmd:-${0##*/}} -- --kv fp8" >&2
    exit 2
  elif [[ "$1" == --model=* ]]; then
    STRATA_INKLING2MINI_MODEL=${1#*=}
    shift
  elif [[ "$1" == --model || "$1" == -m ]]; then
    if (( $# < 2 )); then
      echo "$1 requires a path." >&2
      exit 2
    fi
    STRATA_INKLING2MINI_MODEL=$2
    shift 2
  elif [[ "$1" == --alias=* || "$1" == --model-name=* ]]; then
    if [[ -z ${1#*=} ]]; then
      echo "${1%%=*} requires a value." >&2
      exit 2
    fi
    STRATA_INKLING2MINI_MODEL_NAME=${1#*=}
    shift
  elif [[ "$1" == --alias || "$1" == -a || "$1" == --model-name ]]; then
    if (( $# < 2 )) || [[ -z $2 ]]; then
      echo "$1 requires a value." >&2
      exit 2
    fi
    STRATA_INKLING2MINI_MODEL_NAME=$2
    shift 2
  else
    front_args+=("$1")
    shift
  fi
done

model=${STRATA_INKLING2MINI_MODEL:-}
if [[ "$model" != *.gguf || ! -f "$model" || ! -r "$model" ]]; then
  echo "Set INFERENIX_MODEL_INKLING2MINI or pass --model PATH with a readable Inkling 2 Mini GGUF." >&2
  exit 1
fi

if declare -F inkling2mini_preflight >/dev/null; then inkling2mini_preflight; fi

# shellcheck disable=SC2154
if [[ ! -x "$inkling2mini_frontend" || ! -x "$inkling2mini_engine" ]]; then
  echo "Missing Inkling engine or frontend." >&2
  exit 1
fi

kv=${STRATA_INKLING2MINI_KV:-}
# Let the engine see only the CLI setting if supplied. Its "auto" option
# does not reset a dtype set by an earlier flag.
for arg in "${engine_args[@]}"; do
  case $arg in
    --kv|--kv-dtype) kv=; break ;;
  esac
done
kv_args=()
case $kv in
  '') ;;
  auto|fp16|f16|fp8|fp8_e4m3) kv_args=(--kv "$kv") ;;
  *)
    echo "Unsupported Inkling HIP KV format '$kv'. Set INFERENIX_KV_INKLING2MINI to auto, fp16, or fp8." >&2
    exit 2
    ;;
esac

draft_args=()
if [[ -n ${STRATA_INKLING2MINI_DRAFT:-} ]]; then
  if [[ ! -f "$STRATA_INKLING2MINI_DRAFT" || ! -r "$STRATA_INKLING2MINI_DRAFT" ]]; then
    echo "INFERENIX_DRAFT_INKLING2MINI must point to a readable native Strata drafter." >&2
    exit 1
  fi
  draft_args=(--dspark "$STRATA_INKLING2MINI_DRAFT")
fi

# The front end uses only the supplied local model. Keep llama.cpp offline.
export LLAMA_ARG_OFFLINE=1

exec "$inkling2mini_frontend" --engine "$inkling2mini_engine" -m "$model" --alias "${STRATA_INKLING2MINI_MODEL_NAME:-inkling-2-mini}" \
  --host "${STRATA_HOST:-127.0.0.1}" --port "${STRATA_PORT:-8080}" "${strata_sampling_args[@]}" "${front_args[@]}" -- \
  --native "$model" --max-context "${STRATA_INKLING2MINI_CTX:-4096}" --parallel 1 \
  --vram-reserve-mib "${STRATA_INKLING2MINI_VRAM_RESERVE_MIB:-4096}" \
  "${kv_args[@]}" "${draft_args[@]}" "${engine_args[@]}"
