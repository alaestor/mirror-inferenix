# shellcheck shell=bash
qwen38_usage() {
  local cmd=${qwen38_usage_cmd:-${0##*/}}
  local gpu_synopsis='' gpu_opt='' doc_ref='nix/USAGE.md'
  if [[ ${qwen38_has_gpu_flag:-0} == 1 ]]; then
    gpu_synopsis=' [--gpu TARGET]'
    gpu_opt=$'  --gpu TARGET                    AMD GPU target, e.g. gfx1100 (default: auto-detect)\n'
    doc_ref='native/strata/USAGE.md'
  fi
  cat <<HELP
Usage: $cmd$gpu_synopsis [--env-file PATH] [MODEL.gguf PREPARED_DIR] [SERVER_FLAGS...] [-- ENGINE_FLAGS...]

Serve Qwen3.8 Flash-Next on Strata (flash_next) with optional CPU strata-vision
and optional Qwen-Image-2.1-Turbo generation (/v1/images/generations).

Runner options:
${gpu_opt}  --env-file PATH                 Source PATH instead of .env (overrides INFERENIX_ENV_FILE)
  --ctx TOKENS                    Context window size (overrides INFERENIX_CTX_QWEN38)
  --mmproj PATH                   Optional vision projector GGUF for CPU strata-vision
  --image-max-tokens N            Maximum vision tokens per image (default: 1024)
  --allowed-hosts LIST            Comma-separated allowed HTTP Host headers
  --model-name, --alias, -a NAME  Served API model name (default: qwen3.8-flash-next)
  --image-model PATH              Optional Qwen-Image-2.1-Turbo denoiser GGUF
  --image-vae PATH                Optional Qwen-Image VAE safetensors (auto-detected beside denoiser)
  --image-llm PATH                Optional Qwen3-VL-8B text encoder GGUF (auto-detected beside denoiser)
  --image-gpu-policy POLICY       GPU sharing policy during image jobs: auto|keep|shrink|unload (default: auto)
  --image-reload MODE             Reload policy after unload: lazy|eager (default: lazy)
  --image-offload                 Stage sd-cli weights in RAM via --offload-to-cpu (default)
  --no-image-offload              Keep all sd-cli weights resident in VRAM simultaneously
  --image-mmap                    Memory-map sd-cli weights via --mmap (default)
  --no-image-mmap                 Load sd-cli weights into anonymous RAM instead of --mmap
  --image-vae-tiling              Decode VAE in 256x256 tiles (--vae-tiling --vae-tile-overlap 0.25)
  --no-image-vae-tiling           Decode VAE untiled (default on HIP/CUDA)
  -h, --help                      Show this help and exit

Pass-through flags:
  SERVER_FLAGS                    Extra flags forwarded to Strata's HTTP server (serve.server),
                                  e.g. --host 0.0.0.0 --port 8081
  -- ENGINE_FLAGS                 Literal '--' separator followed by flags forwarded to
                                  the strata engine, e.g. -- --spec 3 --kv int8

Examples:
  $cmd
  $cmd --ctx 16384 -- --kv int8

Config: reads --env-file, INFERENIX_ENV_FILE, or .env (see .env.template and $doc_ref).
HELP
}

strata_parse_env_args "$@"
set -- "${strata_launch_args[@]}"
if strata_has_help_flag "$@"; then
  qwen38_usage
  exit 0
fi
load_qwen38_env
if (( $# )) && [[ $1 != -* ]]; then
  if (( $# < 2 )) || [[ $2 == -* || -z $2 ]]; then
    qwen38_fail 'A positional model path requires a prepared directory.' || exit
  fi
  STRATA_MODEL=$1
  STRATA_PREPARED_DIR=$2
  shift 2
fi

qwen38_check_model "$STRATA_MODEL" || exit
qwen38_check_mmproj "${STRATA_MMPROJ:-}" || exit

pack=$STRATA_PREPARED_DIR/pack
mtp=$STRATA_PREPARED_DIR/mtp
if [[ ! -d $pack ]]; then
  if [[ -f $STRATA_PREPARED_DIR/dense.bin || -f $STRATA_PREPARED_DIR/native_experts.txt ]]; then
    if [[ $STRATA_PREPARED_DIR == */pack ]]; then
      qwen38_fail "$STRATA_PREPARED_DIR is the pack/ directory itself. Set INFERENIX_PREPARED_DIR_QWEN38 to its parent directory (${STRATA_PREPARED_DIR%/pack})." || exit
    elif [[ $STRATA_PREPARED_DIR == pack ]]; then
      qwen38_fail "$STRATA_PREPARED_DIR is the pack/ directory itself. Set INFERENIX_PREPARED_DIR_QWEN38 to its parent directory (.)." || exit
    else
      qwen38_fail "$STRATA_PREPARED_DIR looks like a pack/ directory itself. Set INFERENIX_PREPARED_DIR_QWEN38 to a parent directory containing pack/." || exit
    fi
  fi
  qwen38_fail "Missing prepared pack directory: $pack. Run ${qwen38_prepare_cmd:-nix run .#prepare-qwen38} first (or check INFERENIX_PREPARED_DIR_QWEN38)." || exit
fi
qwen38_check_pack pack "$pack" ||
  qwen38_warn 'Trying the supplied pack anyway. If the backend fails, check the model and pack or run prepare into a fresh directory.'
qwen38_warn_provenance "$pack" "$STRATA_MODEL"

server_extra_args=()
engine_extra_args=()
parsing_engine=false
while (( $# )); do
  arg=$1
  shift
  if [[ $arg == -- && $parsing_engine == false ]]; then
    parsing_engine=true
  elif [[ $parsing_engine == true ]]; then
    engine_extra_args+=("$arg")
  elif [[ $arg == --engine || $arg == --engine=* ]]; then
    qwen38_fail "--engine is managed by this runner. Pass engine flags after '--', e.g.: ${qwen38_usage_cmd:-${0##*/}} -- --kv int8" || exit 2
  elif [[ $arg == --ctx=* ]]; then
    STRATA_CTX=${arg#*=}
  elif [[ $arg == --ctx ]]; then
    [[ $# -gt 0 ]] || { qwen38_fail '--ctx requires a value.'; exit 2; }
    STRATA_CTX=$1
    shift
  elif [[ $arg == --mmproj=* ]]; then
    STRATA_MMPROJ=${arg#*=}
    qwen38_check_mmproj "$STRATA_MMPROJ" || exit
  elif [[ $arg == --mmproj ]]; then
    [[ $# -gt 0 ]] || { qwen38_fail '--mmproj requires a value.'; exit 2; }
    STRATA_MMPROJ=$1
    qwen38_check_mmproj "$STRATA_MMPROJ" || exit
    shift
  elif [[ $arg == --image-max-tokens=* ]]; then
    [[ -n ${arg#*=} ]] || { qwen38_fail '--image-max-tokens requires a value.'; exit 2; }
    STRATA_VISION_TOKENS=${arg#*=}
  elif [[ $arg == --image-max-tokens ]]; then
    [[ $# -gt 0 && -n $1 ]] || { qwen38_fail '--image-max-tokens requires a value.'; exit 2; }
    STRATA_VISION_TOKENS=$1
    shift
  elif [[ $arg == --allowed-hosts=* ]]; then
    STRATA_QWEN38_ALLOWED_HOSTS=${arg#*=}
  elif [[ $arg == --allowed-hosts ]]; then
    [[ $# -gt 0 ]] || { qwen38_fail '--allowed-hosts requires a value.'; exit 2; }
    STRATA_QWEN38_ALLOWED_HOSTS=$1
    shift
  elif [[ $arg == --model-name=* || $arg == --alias=* ]]; then
    [[ -n ${arg#*=} ]] || { qwen38_fail "${arg%%=*} requires a value."; exit 2; }
    STRATA_QWEN38_MODEL_NAME=${arg#*=}
  elif [[ $arg == --model-name || $arg == --alias || $arg == -a ]]; then
    [[ $# -gt 0 && -n $1 ]] || { qwen38_fail "$arg requires a value."; exit 2; }
    STRATA_QWEN38_MODEL_NAME=$1
    shift
  elif [[ $arg == --image-model=* ]]; then
    [[ -n ${arg#*=} ]] || { qwen38_fail '--image-model requires a value.'; exit 2; }
    STRATA_IMAGE_MODEL=${arg#*=}
  elif [[ $arg == --image-model ]]; then
    [[ $# -gt 0 && -n $1 ]] || { qwen38_fail '--image-model requires a value.'; exit 2; }
    STRATA_IMAGE_MODEL=$1
    shift
  elif [[ $arg == --image-vae=* ]]; then
    [[ -n ${arg#*=} ]] || { qwen38_fail '--image-vae requires a value.'; exit 2; }
    STRATA_IMAGE_VAE=${arg#*=}
  elif [[ $arg == --image-vae ]]; then
    [[ $# -gt 0 && -n $1 ]] || { qwen38_fail '--image-vae requires a value.'; exit 2; }
    STRATA_IMAGE_VAE=$1
    shift
  elif [[ $arg == --image-llm=* ]]; then
    [[ -n ${arg#*=} ]] || { qwen38_fail '--image-llm requires a value.'; exit 2; }
    STRATA_IMAGE_LLM=${arg#*=}
  elif [[ $arg == --image-llm ]]; then
    [[ $# -gt 0 && -n $1 ]] || { qwen38_fail '--image-llm requires a value.'; exit 2; }
    STRATA_IMAGE_LLM=$1
    shift
  elif [[ $arg == --image-gpu-policy=* ]]; then
    [[ -n ${arg#*=} ]] || { qwen38_fail '--image-gpu-policy requires a value.'; exit 2; }
    STRATA_IMAGE_GPU_POLICY=${arg#*=}
  elif [[ $arg == --image-gpu-policy ]]; then
    [[ $# -gt 0 && -n $1 ]] || { qwen38_fail '--image-gpu-policy requires a value.'; exit 2; }
    STRATA_IMAGE_GPU_POLICY=$1
    shift
  elif [[ $arg == --image-reload=* ]]; then
    [[ -n ${arg#*=} ]] || { qwen38_fail '--image-reload requires a value.'; exit 2; }
    STRATA_IMAGE_RELOAD=${arg#*=}
  elif [[ $arg == --image-reload ]]; then
    [[ $# -gt 0 && -n $1 ]] || { qwen38_fail '--image-reload requires a value.'; exit 2; }
    STRATA_IMAGE_RELOAD=$1
    shift
  elif [[ $arg == --image-offload ]]; then
    STRATA_IMAGE_OFFLOAD=1
  elif [[ $arg == --no-image-offload ]]; then
    STRATA_IMAGE_OFFLOAD=0
  elif [[ $arg == --image-mmap ]]; then
    STRATA_IMAGE_MMAP=1
  elif [[ $arg == --no-image-mmap ]]; then
    STRATA_IMAGE_MMAP=0
  elif [[ $arg == --image-vae-tiling ]]; then
    STRATA_IMAGE_VAE_TILING=1
  elif [[ $arg == --no-image-vae-tiling ]]; then
    STRATA_IMAGE_VAE_TILING=0
  else
    server_extra_args+=("$arg")
  fi
done

if declare -F qwen38_preflight >/dev/null; then qwen38_preflight; fi

strata_images_build_json qwen38_fail qwen38_warn \
  "${qwen38_sd_cli:-}" "${qwen38_sd_backend:-hip}" "${qwen38_sd_missing_hint:-}" || exit

kv=${STRATA_KV:-k8v4}
kv_resident=${STRATA_QWEN38_KV_RESIDENT:-20480}
prefill=${STRATA_QWEN38_PREFILL:-auto}
ple_io=${STRATA_QWEN38_PLE_IO:-direct}
spec=${STRATA_QWEN38_SPEC:-4}
vram_reserve=${STRATA_QWEN38_VRAM_RESERVE_MIB:-5120}
conv_cache=${STRATA_QWEN38_CONVERSATION_CACHE_MIB:-512}

engine_args=(
  --native "$STRATA_MODEL"
  --pack "$pack"
  --expert-profile "$pack/expert-profile.bin"
  --expert-cache auto
  --prefill "$prefill"
  --resident-experts
  --max-context "$STRATA_CTX"
  --kv "$kv"
  --ple-io "$ple_io"
  --spec "$spec"
  --vram-reserve-mib "$vram_reserve"
)

if [[ -n $kv_resident && $kv_resident != 0 ]]; then
  engine_args+=(--kv-resident "$kv_resident")
fi
if [[ -n ${STRATA_RAM_CAP_GIB:-} ]]; then
  case ${STRATA_RAM_CAP_GIB,,} in
    0|none|off) ;;
    *) engine_args+=(--resident-budget-gib "$STRATA_RAM_CAP_GIB") ;;
  esac
fi
if [[ -n ${STRATA_THREADS:-} ]]; then
  engine_args+=(--pool-workers "$STRATA_THREADS")
fi
if [[ -n $conv_cache && $conv_cache != 0 ]]; then
  engine_args+=(--conversation-cache-mib "$conv_cache")
fi

if qwen38_is_truthy "${STRATA_QWEN38_USE_MTP:-1}"; then
  if [[ -d $mtp ]]; then
    qwen38_check_pack mtp "$mtp" ||
      qwen38_warn 'Trying the supplied draft pack anyway.'
    engine_args+=(--mtp "$mtp")
    if [[ -n ${STRATA_QWEN38_SPEC_MIN_P:-} ]]; then
      engine_args+=(--spec-min-p "$STRATA_QWEN38_SPEC_MIN_P")
    fi
  else
    qwen38_warn "No draft pack at $mtp. Serving without MTP."
  fi
fi

vision_json=null
if [[ -n ${STRATA_MMPROJ:-} ]]; then
  engine_args+=(--vision)
  vision_threads=${STRATA_QWEN38_VISION_THREADS:-${STRATA_THREADS:-4}}
  vision_json=$(jq -cn \
    --arg exe "$qwen38_vision" \
    --arg mmproj "$STRATA_MMPROJ" \
    --arg model "$STRATA_MODEL" \
    --argjson max_tokens "$STRATA_VISION_TOKENS" \
    --argjson threads "$vision_threads" \
    '{exe: $exe, mmproj: $mmproj, model: $model, gpu: false, max_tokens: $max_tokens, threads: $threads}')
fi

if [[ ${strata_images_need_elastic:-0} == 1 ]]; then
  has_vram_elastic=false
  for arg in "${engine_extra_args[@]}"; do
    if [[ $arg == --vram-elastic ]]; then
      has_vram_elastic=true
      break
    fi
  done
  if [[ $has_vram_elastic == false ]]; then
    engine_args+=(--vram-elastic)
  fi
fi

engine_args+=("${engine_extra_args[@]}")

sampling_json=$(jq -cn \
  --arg temp "${STRATA_TEMPERATURE:-}" \
  --arg top_p "${STRATA_TOP_P:-}" \
  --arg top_k "${STRATA_TOP_K:-}" \
  --arg min_p "${STRATA_MIN_P:-}" \
  '{}
   + (if $temp != "" then {temperature: ($temp | tonumber)} else {} end)
   + (if $top_p != "" then {top_p: ($top_p | tonumber)} else {} end)
   + (if $top_k != "" then {top_k: ($top_k | tonumber)} else {} end)
   + (if $min_p != "" then {min_p: ($min_p | tonumber)} else {} end)')

args_json=$(printf '%s\0' "${engine_args[@]}" | jq -Rs 'split("\u0000")[:-1]')

allowed_hosts_json=$(jq -cn --arg raw "${STRATA_QWEN38_ALLOWED_HOSTS:-}" \
  '$raw | split(",") | map(gsub("^\\s+|\\s+$"; "")) | map(select(length > 0))')

spec_cost=0
if qwen38_is_truthy "${STRATA_QWEN38_SPEC_COST:-1}"; then
  spec_cost=1
fi
q6_packed=0
if qwen38_is_truthy "${STRATA_QWEN38_Q6_PACKED:-0}"; then
  q6_packed=1
fi
ram_headroom=$(inferenix_ram_headroom_value "${STRATA_QWEN38_RAM_HEADROOM_GIB:-}")
env_json=$(jq -cn \
  --argjson spec_cost "$spec_cost" \
  --argjson q6_packed "$q6_packed" \
  --arg ram_headroom "$ram_headroom" \
  '{ STRATA_NO_ARENA_THP: "1", STRATA_Q6_PACKED: ($q6_packed | tostring) }
   + (if $spec_cost == 1 then { STRATA_SPEC_COST: "1" } else {} end)
   + (if $ram_headroom != "" then { STRATA_RESIDENT_HEADROOM_GIB: $ram_headroom } else {} end)')

runtime_dir=${RUNTIME_DIRECTORY:-${XDG_RUNTIME_DIR:-/tmp}}
mkdir -p -- "$runtime_dir"
cfg_file=$runtime_dir/inferenix-qwen38-${STRATA_PORT:-8080}.json
umask 077
jq -n \
  --arg exe "$qwen38_engine" \
  --arg backend "${qwen38_backend:-}" \
  --arg model_name "$STRATA_QWEN38_MODEL_NAME" \
  --argjson args "$args_json" \
  --argjson env "$env_json" \
  --argjson vision "$vision_json" \
  --argjson images "$strata_images_json" \
  --argjson sampling "$sampling_json" \
  --argjson allowed_hosts "$allowed_hosts_json" \
  '{
    exe: $exe,
    model_name: $model_name,
    args: $args,
    env: $env
  }
  + (if $backend != "" then { backend: $backend } else {} end)
  + (if $vision != null then { vision: $vision } else {} end)
  + (if $images != null then { images: $images } else {} end)
  + (if ($sampling | length) > 0 then { sampling: $sampling } else {} end)
  + (if ($allowed_hosts | length) > 0 then { allowed_hosts: $allowed_hosts } else {} end)' \
  > "$cfg_file"

qwen38_run "$qwen38_python" -m serve.server \
  --engine strata \
  --config "$cfg_file" \
  --tokenizer "$pack/tokenizer" \
  --offline \
  --host "${STRATA_HOST:-127.0.0.1}" \
  --port "${STRATA_PORT:-8080}" \
  "${server_extra_args[@]}"
