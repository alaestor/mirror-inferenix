# shellcheck shell=bash
maya_usage() {
  local cmd=${maya_usage_cmd:-${0##*/}}
  local gpu_synopsis='' gpu_opt='' doc_ref='nix/USAGE.md'
  if [[ ${maya_has_gpu_flag:-0} == 1 ]]; then
    gpu_synopsis=' [--gpu TARGET]'
    gpu_opt=$'  --gpu TARGET           AMD GPU target, e.g. gfx1100 (default: auto-detect)\n'
    doc_ref='native/maya/USAGE.md'
  fi
  cat <<HELP
Usage: $cmd$gpu_synopsis [--env-file PATH] [--model PATH] [--mmproj PATH] [--model-name NAME] [SERVER_FLAGS...] [-- ENGINE_FLAGS...]

Serve Inkling 2 Mini on Maya (maya-ik2 + optional CPU maya-vision).

Runner options:
${gpu_opt}  --env-file PATH        Source PATH instead of .env (overrides INFERENIX_ENV_FILE)
  --model, -m PATH       Local Inkling 2 Mini GGUF (overrides INFERENIX_MODEL_INKLING2MINI)
  --mmproj PATH          Optional vision projector GGUF for CPU maya-vision (empty disables)
  --model-name NAME      Served API model name (default: inkling-2-mini)
  -h, --help             Show this help and exit

Pass-through flags:
  SERVER_FLAGS           Extra flags forwarded to Maya's HTTP server (serve/server.py),
                         e.g. --host 0.0.0.0 --port 8081
  -- ENGINE_FLAGS        Literal '--' separator followed by flags forwarded to
                         maya-ik2, e.g. -- --chunk 1024

Examples:
  $cmd --model /path/to/Inkling-2-Mini-UD-Q4_K_M.gguf
  $cmd --model /path/to/Inkling-2-Mini-UD-Q4_K_M.gguf --mmproj /path/to/mmproj-BF16.gguf

Config: reads --env-file, INFERENIX_ENV_FILE, or .env (see .env.template and $doc_ref).
HELP
}

strata_parse_env_args "$@"
# shellcheck disable=SC2154
set -- "${strata_launch_args[@]}"
if strata_has_help_flag "$@"; then
  maya_usage
  exit 0
fi

inferenix_source_env || exit $?
inferenix_apply INKLING2MINI HOST
inferenix_apply INKLING2MINI PORT
inferenix_apply INKLING2MINI MODEL MAYA_INKLING2MINI_MODEL
inferenix_apply INKLING2MINI MODEL_NAME MAYA_INKLING2MINI_MODEL_NAME
inferenix_apply INKLING2MINI MMPROJ MAYA_INKLING2MINI_MMPROJ
inferenix_apply INKLING2MINI VISION_THREADS MAYA_INKLING2MINI_VISION_THREADS
inferenix_apply INKLING2MINI CTX MAYA_INKLING2MINI_CTX
inferenix_apply INKLING2MINI KV MAYA_INKLING2MINI_KV
inferenix_apply INKLING2MINI DRAFT MAYA_INKLING2MINI_DRAFT
inferenix_apply INKLING2MINI CACHE_DIR MAYA_INKLING2MINI_CACHE_DIR
inferenix_apply INKLING2MINI API_KEY MAYA_INKLING2MINI_API_KEY
inferenix_apply INKLING2MINI REASONING_EFFORT MAYA_INKLING2MINI_REASONING_EFFORT
inferenix_apply INKLING2MINI REASONING_EFFORT_MAX MAYA_INKLING2MINI_REASONING_EFFORT_MAX

front_args=()
engine_args=()
while (( $# )); do
  if [[ "$1" == -- ]]; then
    shift
    engine_args=("$@")
    break
  elif [[ "$1" == --engine || "$1" == --engine=* ]]; then
    echo "--engine is managed by this runner. Pass engine flags after '--', e.g.: ${maya_usage_cmd:-${0##*/}} -- --chunk 1024" >&2
    exit 2
  elif [[ "$1" == --model=* ]]; then
    MAYA_INKLING2MINI_MODEL=${1#*=}
    shift
  elif [[ "$1" == --model || "$1" == -m ]]; then
    if (( $# < 2 )); then
      echo "$1 requires a path." >&2
      exit 2
    fi
    MAYA_INKLING2MINI_MODEL=$2
    shift 2
  elif [[ "$1" == --mmproj=* ]]; then
    MAYA_INKLING2MINI_MMPROJ=${1#*=}
    shift
  elif [[ "$1" == --mmproj ]]; then
    if (( $# < 2 )); then
      echo "--mmproj requires a path." >&2
      exit 2
    fi
    MAYA_INKLING2MINI_MMPROJ=$2
    shift 2
  elif [[ "$1" == --model-name=* ]]; then
    if [[ -z ${1#*=} ]]; then
      echo "--model-name requires a value." >&2
      exit 2
    fi
    MAYA_INKLING2MINI_MODEL_NAME=${1#*=}
    shift
  elif [[ "$1" == --model-name ]]; then
    if (( $# < 2 )) || [[ -z $2 ]]; then
      echo "--model-name requires a value." >&2
      exit 2
    fi
    MAYA_INKLING2MINI_MODEL_NAME=$2
    shift 2
  else
    front_args+=("$1")
    shift
  fi
done

model=${MAYA_INKLING2MINI_MODEL:-}
if [[ "$model" != *.gguf || ! -f "$model" || ! -r "$model" ]]; then
  echo "Set INFERENIX_MODEL_INKLING2MINI or pass --model PATH with a readable Inkling 2 Mini GGUF (Unsloth UD-Q4_K_M / UD-Q4_K_XL)." >&2
  exit 1
fi

if declare -F inkling2mini_maya_preflight >/dev/null; then inkling2mini_maya_preflight; fi

# shellcheck disable=SC2154
if [[ ! -x "$maya_engine" || ! -f "$maya_server" || ! -f "$maya_tokenizer_tool" || ! -f "$maya_chat_template" ]]; then
  echo "Missing Maya Inkling engine or runtime assets." >&2
  exit 1
fi

kv=${MAYA_INKLING2MINI_KV:-fp8}
case $kv in
  auto|fp8|e4m3|fp8_e4m3) kv_env=fp8 ;;
  fp16|f16) kv_env=fp16 ;;
  *)
    echo "Unsupported Maya Inkling KV format '$kv'. Set INFERENIX_KV_INKLING2MINI to auto, fp8, or fp16." >&2
    exit 2
    ;;
esac

validate_inkling_effort() {
  local var=$1 val=$2 allow_auto=$3
  case $val in
    '') return 0 ;;
    auto)
      if [[ $allow_auto == 1 ]]; then return 0; fi
      ;;
    none|minimal|low|medium|high|xhigh|max) return 0 ;;
    *)
      if jq -en --arg v "$val" \
          '($v | test("^[0-9]+(\\.[0-9]+)?$")) and (($v | tonumber) >= 0) and (($v | tonumber) <= 0.99)' \
          >/dev/null 2>&1; then
        return 0
      fi
      ;;
  esac
  if [[ $allow_auto == 1 ]]; then
    echo "Unsupported $var '$val'. Use auto, none, minimal, low, medium, high, xhigh, max, or a decimal in 0..0.99." >&2
  else
    echo "Unsupported $var '$val'. Use none, minimal, low, medium, high, xhigh, max, or a decimal in 0..0.99." >&2
  fi
  exit 2
}

effort=${MAYA_INKLING2MINI_REASONING_EFFORT:-}
effort_max=${MAYA_INKLING2MINI_REASONING_EFFORT_MAX:-}
validate_inkling_effort INFERENIX_REASONING_EFFORT_INKLING2MINI "$effort" 1
validate_inkling_effort INFERENIX_REASONING_EFFORT_MAX_INKLING2MINI "$effort_max" 0

draft=${MAYA_INKLING2MINI_DRAFT:-}
if [[ -n $draft ]]; then
  if [[ ! -f "$draft" || ! -r "$draft" ]]; then
    echo "INFERENIX_DRAFT_INKLING2MINI must point to a readable Thinking Machines mtp.safetensors drafter." >&2
    exit 1
  fi
  if [[ "$draft" == *.gguf ]]; then
    echo "maya-ik2 PR #25 does not load GGUF dflash drafters; set INFERENIX_DRAFT_INKLING2MINI to mtp.safetensors or leave it unset." >&2
    exit 2
  fi
fi

mmproj=${MAYA_INKLING2MINI_MMPROJ:-}
mmproj_real=
vision_threads=${MAYA_INKLING2MINI_VISION_THREADS:-}
if [[ -n $vision_threads && ! $vision_threads =~ ^[1-9][0-9]*$ ]]; then
  echo "INFERENIX_VISION_THREADS_INKLING2MINI must be a positive integer." >&2
  exit 2
fi
if [[ -n $mmproj ]]; then
  if [[ "$mmproj" != *.gguf || ! -f "$mmproj" || ! -r "$mmproj" || ! -s "$mmproj" ]]; then
    echo "INFERENIX_MMPROJ_INKLING2MINI must point to a readable, nonempty Inkling 2 vision projector GGUF (mmproj-BF16.gguf)." >&2
    exit 1
  fi
  if [[ ! -x "${maya_vision:-}" ]]; then
    echo "Missing Maya vision encoder (maya-vision)." >&2
    exit 1
  fi
  mmproj_real=$(realpath -- "$mmproj")
fi

cache_dir=${MAYA_INKLING2MINI_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/inferenix/inkling2mini-maya}
mkdir -p -- "$cache_dir"

model_real=$(realpath -- "$model")
model_stat=$(stat -c '%s:%Y' -- "$model_real")
tpl_hash=$(sha256sum -- "$maya_chat_template")
tok_key=$(printf '%s\n%s\n%s\n' "$model_real" "$model_stat" "${tpl_hash%% *}" | sha256sum)
tok_root="$cache_dir/tok-${tok_key%% *}"
tok_dir="$tok_root/tokenizer"

if [[ ! -f "$tok_dir/tokenizer.json" || ! -f "$tok_dir/chat_template.jinja" ]]; then
  tok_tmp=$(mktemp -d -- "$cache_dir/.tok.XXXXXXXX")
  if ! "$maya_python" "$maya_tokenizer_tool" \
      --gguf "$model_real" --out "$tok_tmp" --chat-template "$maya_chat_template" >&2; then
    rm -rf -- "$tok_tmp"
    exit 1
  fi
  if [[ ! -e "$tok_root" ]]; then
    mv -T -- "$tok_tmp" "$tok_root" 2>/dev/null || rm -rf -- "$tok_tmp"
  else
    rm -rf -- "$tok_tmp"
  fi
fi

engine_cfg_args=(--model "$model_real" --max-context "${MAYA_INKLING2MINI_CTX:-163840}")
if [[ -n $draft ]]; then
  engine_cfg_args+=(--draft "$(realpath -- "$draft")")
fi
engine_cfg_args+=("${engine_args[@]}")

cfg_tmp=$(mktemp -- "$cache_dir/.config.XXXXXXXX")
if ! jq -n \
    --arg exe "$maya_engine" \
    --arg tok "$tok_dir" \
    --arg name "${MAYA_INKLING2MINI_MODEL_NAME:-inkling-2-mini}" \
    --arg effort "$effort" \
    --arg effort_max "$effort_max" \
    --arg vision_exe "${maya_vision:-}" \
    --arg mmproj "$mmproj_real" \
    --arg model "$model_real" \
    --arg vision_threads "$vision_threads" \
    '$ARGS.positional
     | {exe: $exe, args: ., tokenizer: $tok, model_name: $name}
     | if $effort != "" then . + {reasoning_effort: (try ($effort | tonumber) catch $effort)} else . end
     | if $effort_max != "" then . + {reasoning_effort_max: (try ($effort_max | tonumber) catch $effort_max)} else . end
     | if $mmproj != "" then . + {
         vision: (
           {exe: $vision_exe, mmproj: $mmproj, model: $model, gpu: false, resident: true}
           + (if $vision_threads != "" then {threads: ($vision_threads | tonumber)} else {} end)
         )
       } else . end' \
    --args -- "${engine_cfg_args[@]}" > "$cfg_tmp"; then
  rm -f -- "$cfg_tmp"
  exit 1
fi
cfg_path="$cache_dir/config.json"
mv -f -- "$cfg_tmp" "$cfg_path"

api_key_args=()
if [[ -n ${MAYA_INKLING2MINI_API_KEY:-} ]]; then
  api_key_args=(--api-key "$MAYA_INKLING2MINI_API_KEY")
fi

# Never check GitHub for upstream updates at runtime.
export MAYA_UPDATE_CHECK=0
# Validated RX 7900 XTX (gfx1100) tuning defaults; caller env vars still override.
export IK2_KV="$kv_env"
export IK2_FUSE_MASK="${IK2_FUSE_MASK:-0xf14f}"
export IK2_GRAPH="${IK2_GRAPH:-1}"
export IK2_HBPF="${IK2_HBPF:-183}"
export IK2_MEMTRIM="${IK2_MEMTRIM:-0x13}"
if [[ -n $draft ]]; then
  export IK2_DSC="${IK2_DSC:-7}"
fi

exec "$maya_python" "$maya_server" --engine maya --config "$cfg_path" \
  --host "${STRATA_HOST:-127.0.0.1}" --port "${STRATA_PORT:-8080}" \
  "${api_key_args[@]}" "${front_args[@]}"
