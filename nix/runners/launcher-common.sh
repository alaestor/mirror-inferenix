# shellcheck shell=bash
# Shared by the packaged launchers. .env is trusted shell configuration.
strata_parse_env_args() {
  strata_launch_args=()
  while (( $# )); do
    case $1 in
      --env-file)
        if (( $# < 2 )) || [[ -z $2 || $2 == -* ]]; then
          echo '--env-file requires a nonempty path.' >&2
          return 2
        fi
        INFERENIX_ENV_FILE=$2
        shift 2
        ;;
      --env-file=*)
        INFERENIX_ENV_FILE=${1#*=}
        if [[ -z $INFERENIX_ENV_FILE ]]; then
          echo '--env-file requires a nonempty path.' >&2
          return 2
        fi
        shift
        ;;
      --)
        strata_launch_args+=("$@")
        break
        ;;
      *) strata_launch_args+=("$1"); shift ;;
    esac
  done
}

strata_has_help_flag() {
  local arg
  for arg; do
    case $arg in
      --) return 1 ;;
      -h|--help) return 0 ;;
    esac
  done
  return 1
}

inferenix_source_env() {
  local selected=${INFERENIX_ENV_FILE:-}
  local env_file=${selected:-.env}
  if [[ -f "$env_file" && -r "$env_file" ]]; then
    [[ $env_file == /* ]] || env_file=./$env_file
    # shellcheck disable=SC1090
    source "$env_file"
  elif [[ -n $selected || -e $env_file || -L $env_file ]]; then
    echo "Cannot read configuration file: $env_file" >&2
    return 1
  fi
}

# The family override wins over the shared key, including an explicit empty
# value. Clear the internal value when neither key is set.
inferenix_apply() {
  local family=$1 key=$2
  local shared="INFERENIX_$key" specific="INFERENIX_${key}_$family"
  local target=${3:-STRATA_$key}
  if [[ -v $specific ]]; then
    printf -v "$target" '%s' "${!specific}"
  elif [[ -v $shared ]]; then
    printf -v "$target" '%s' "${!shared}"
  else
    printf -v "$target" '%s' ""
  fi
}

inferenix_apply_frontend() {
  local key
  for key in HOST PORT TEMPERATURE TOP_P TOP_K MIN_P PRESENCE_PENALTY REPEAT_PENALTY; do
    inferenix_apply "$1" "$key"
  done
}

inferenix_apply_qwen() {
  local key
  inferenix_apply_frontend "$1"
  for key in MODEL MODEL_NAME CTX KV THREADS MMPROJ VISION_TOKENS; do
    inferenix_apply "$1" "$key"
  done
}

load_strata_env() {
  inferenix_source_env || return
  STRATA_ENGINE_KIND=poly
  inferenix_apply_qwen QWEN36
}

load_qwen38_env() {
  inferenix_source_env || return
  STRATA_ENGINE_KIND=flash
  inferenix_apply_qwen QWEN38
  inferenix_apply QWEN38 PREPARED_DIR
  inferenix_apply QWEN38 RAM_CAP_GIB
  inferenix_apply QWEN38 MTP_SOURCE STRATA_QWEN38_MTP_SOURCE
  inferenix_apply QWEN38 USE_MTP STRATA_QWEN38_USE_MTP
  inferenix_apply QWEN38 MEMORY_MAX STRATA_QWEN38_MEMORY_MAX
  inferenix_apply QWEN38 VRAM_RESERVE_MIB STRATA_QWEN38_VRAM_RESERVE_MIB
  inferenix_apply QWEN38 PLE_IO STRATA_QWEN38_PLE_IO
  inferenix_apply QWEN38 KV_RESIDENT STRATA_QWEN38_KV_RESIDENT
  inferenix_apply QWEN38 PREFILL STRATA_QWEN38_PREFILL
  inferenix_apply QWEN38 SPEC STRATA_QWEN38_SPEC
  inferenix_apply QWEN38 SPEC_MIN_P STRATA_QWEN38_SPEC_MIN_P
  inferenix_apply QWEN38 SPEC_COST STRATA_QWEN38_SPEC_COST
  inferenix_apply QWEN38 Q6_PACKED STRATA_QWEN38_Q6_PACKED
  inferenix_apply QWEN38 VISION_THREADS STRATA_QWEN38_VISION_THREADS
  inferenix_apply QWEN38 CONVERSATION_CACHE_MIB STRATA_QWEN38_CONVERSATION_CACHE_MIB
  inferenix_apply QWEN38 ALLOWED_HOSTS STRATA_QWEN38_ALLOWED_HOSTS
  STRATA_PREPARED_DIR=${STRATA_PREPARED_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/unbiased-strata/qwen38}
  STRATA_CTX=${STRATA_CTX:-8192}
  STRATA_RAM_CAP_GIB=${STRATA_RAM_CAP_GIB:-40}
  STRATA_VISION_TOKENS=${STRATA_VISION_TOKENS:-1024}
  STRATA_QWEN38_MODEL_NAME=${STRATA_MODEL_NAME:-qwen3.8-flash-next}
}

load_qwen4_env() {
  inferenix_source_env || return
  STRATA_ENGINE_KIND=q4lite
  inferenix_apply_qwen QWEN4
  inferenix_apply QWEN4 PLE_MODEL STRATA_QWEN4_PLE_MODEL
  inferenix_apply QWEN4 PREPARED_DIR
  inferenix_apply QWEN4 RAM_CAP_GIB
  inferenix_apply QWEN4 MTP_SOURCE STRATA_QWEN4_MTP_SOURCE
  inferenix_apply QWEN4 USE_MTP STRATA_QWEN4_USE_MTP
  inferenix_apply QWEN4 MEMORY_MAX STRATA_QWEN4_MEMORY_MAX
  inferenix_apply QWEN4 VRAM_RESERVE_MIB STRATA_QWEN4_VRAM_RESERVE_MIB
  inferenix_apply QWEN4 PLE_IO STRATA_QWEN4_PLE_IO
  inferenix_apply QWEN4 PREFILL STRATA_QWEN4_PREFILL
  inferenix_apply QWEN4 SPEC STRATA_QWEN4_SPEC
  inferenix_apply QWEN4 SPEC_MIN_P STRATA_QWEN4_SPEC_MIN_P
  inferenix_apply QWEN4 SPEC_COST STRATA_QWEN4_SPEC_COST
  inferenix_apply QWEN4 VISION_THREADS STRATA_QWEN4_VISION_THREADS
  inferenix_apply QWEN4 CONVERSATION_CACHE_MIB STRATA_QWEN4_CONVERSATION_CACHE_MIB
  inferenix_apply QWEN4 ALLOWED_HOSTS STRATA_QWEN4_ALLOWED_HOSTS
  STRATA_PREPARED_DIR=${STRATA_PREPARED_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/inferenix/qwen4}
  STRATA_CTX=${STRATA_CTX:-180224}
  STRATA_KV=${STRATA_KV:-int8}
  STRATA_VISION_TOKENS=${STRATA_VISION_TOKENS:-300}
  STRATA_QWEN4_PREFILL=${STRATA_QWEN4_PREFILL:-2048}
  STRATA_QWEN4_VRAM_RESERVE_MIB=${STRATA_QWEN4_VRAM_RESERVE_MIB:-1024}
  STRATA_QWEN4_PLE_IO=${STRATA_QWEN4_PLE_IO:-direct}
  STRATA_QWEN4_SPEC=${STRATA_QWEN4_SPEC:-4}
  STRATA_QWEN4_USE_MTP=${STRATA_QWEN4_USE_MTP:-0}
  STRATA_QWEN4_MODEL_NAME=${STRATA_MODEL_NAME:-qwen4-35b-a3b}
}

strata_configure_sampling() {
  strata_sampling_args=()
  local name flag
  while read -r name flag; do
    if [[ -n ${!name:-} ]]; then
      strata_sampling_args+=("$flag" "${!name}")
    fi
  done <<'SAMPLING'
STRATA_TEMPERATURE --temp
STRATA_TOP_P --top-p
STRATA_TOP_K --top-k
STRATA_MIN_P --min-p
STRATA_PRESENCE_PENALTY --presence-penalty
STRATA_REPEAT_PENALTY --repeat-penalty
SAMPLING
}

strata_configure_args() {
  strata_server_args=(--host "${STRATA_HOST:-127.0.0.1}" --port "${STRATA_PORT:-8080}")
  strata_configure_sampling
  strata_server_args+=("${strata_sampling_args[@]}")
  local kv=${STRATA_KV:-} kind=${STRATA_ENGINE_KIND:-poly}
  if [[ $kind == flash ]]; then
    kv=${kv:-q4_0}
  else
    kv=${kv:-q8_0}
  fi
  strata_engine_args=(--max-context "${STRATA_CTX:-32768}" --kv "$kv")
  if [[ $kind == flash && -n ${STRATA_RAM_CAP_GIB:-} ]]; then
    strata_engine_args+=(--resident-budget-gib "$STRATA_RAM_CAP_GIB")
  fi
  if [[ -n ${STRATA_MMPROJ:-} ]]; then
    strata_server_args+=(--mmproj "$STRATA_MMPROJ" --image-max-tokens "${STRATA_VISION_TOKENS:-1024}")
    if [[ $kind == flash ]]; then strata_engine_args+=(--vision); fi
  fi
  if [[ -n ${STRATA_THREADS:-} ]]; then
    strata_server_args+=(--threads "$STRATA_THREADS")
    if [[ $kind == flash ]]; then
      strata_engine_args+=(--pool-workers "$STRATA_THREADS")
    else
      strata_engine_args+=(--threads "$STRATA_THREADS")
    fi
  fi
  local engine=false arg has_cli_alias=false
  local cli_server_args=()
  while [[ $# -gt 0 ]]; do
    arg=$1
    shift
    if [[ $arg == -- && $engine == false ]]; then
      engine=true
    elif [[ $engine == true ]]; then
      strata_engine_args+=("$arg")
    elif [[ $arg == --engine || $arg == --engine=* ]]; then
      echo "--engine is managed by this runner. Pass engine flags after '--', e.g.: -- --kv q4_0" >&2
      return 2
    elif [[ $arg == --ctx=* ]]; then
      strata_engine_args+=(--max-context "${arg#*=}")
    elif [[ $arg == --mmproj=* ]]; then
      cli_server_args+=("$arg")
      if [[ $kind == flash ]]; then strata_engine_args+=(--vision); fi
    elif [[ $arg == --ctx ]]; then
      [[ $# -gt 0 ]] || { echo "$arg requires a value" >&2; return 2; }
      strata_engine_args+=(--max-context "$1")
      shift
    elif [[ $arg == --image-max-tokens ]]; then
      [[ $# -gt 0 ]] || { echo "$arg requires a value" >&2; return 2; }
      cli_server_args+=(--image-max-tokens "$1")
      shift
    elif [[ $arg == --mmproj ]]; then
      [[ $# -gt 0 ]] || { echo "$arg requires a value" >&2; return 2; }
      cli_server_args+=(--mmproj "$1")
      if [[ $kind == flash ]]; then strata_engine_args+=(--vision); fi
      shift
    elif [[ $arg == --alias || $arg == -a || $arg == --model-name ]]; then
      [[ $# -gt 0 && -n $1 ]] || { echo "$arg requires a value" >&2; return 2; }
      has_cli_alias=true
      cli_server_args+=(--alias "$1")
      shift
    elif [[ $arg == --alias=* || $arg == --model-name=* ]]; then
      has_cli_alias=true
      if [[ -n ${arg#*=} ]]; then
        cli_server_args+=(--alias "${arg#*=}")
      fi
    else
      cli_server_args+=("$arg")
    fi
  done
  if [[ $has_cli_alias == false && -n ${STRATA_MODEL_NAME:-} ]]; then
    strata_server_args+=(--alias "$STRATA_MODEL_NAME")
  fi
  strata_server_args+=("${cli_server_args[@]}")
}
