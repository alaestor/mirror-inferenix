# shellcheck shell=bash
qwen4_usage() {
  local cmd=${qwen4_usage_cmd:-${0##*/}}
  local gpu_synopsis='' gpu_opt='' doc_ref='nix/USAGE.md'
  if [[ ${qwen4_has_gpu_flag:-0} == 1 ]]; then
    gpu_synopsis=' [--gpu TARGET]'
    gpu_opt=$'  --gpu TARGET                AMD GPU target, e.g. gfx1100 (default: auto-detect)\n'
    doc_ref='native/strata/USAGE.md'
  fi
  cat <<HELP
Usage: $cmd$gpu_synopsis [--env-file PATH] [MODEL.gguf PREPARED_DIR] [SERVER_FLAGS...] [-- ENGINE_FLAGS...]

Serve Qwen4 (35B-A3B) on Strata (q4_lite) with optional CPU strata-vision
and optional Qwen-Image-2.1-Turbo generation (/v1/images/generations).

Runner options:
${gpu_opt}  --env-file PATH             Source PATH instead of .env (overrides INFERENIX_ENV_FILE)
  --ctx TOKENS                Context window size (overrides INFERENIX_CTX_QWEN4)
  --mmproj PATH               Optional vision projector GGUF for CPU strata-vision
  --allowed-hosts LIST        Comma-separated allowed HTTP Host headers
  --model-name NAME           Served API model name (default: qwen4-35b-a3b)
  --image-model PATH          Optional Qwen-Image-2.1-Turbo denoiser GGUF
  --image-vae PATH            Optional Qwen-Image VAE safetensors (auto-detected beside denoiser)
  --image-llm PATH            Optional Qwen3-VL-8B text encoder GGUF (auto-detected beside denoiser)
  --image-gpu-policy POLICY   GPU sharing policy during image jobs: auto|keep|shrink|unload (default: auto)
  --image-reload MODE         Reload policy after unload: lazy|eager (default: lazy)
  --image-offload             Stage sd-cli weights in RAM via --offload-to-cpu (default)
  --no-image-offload          Keep all sd-cli weights resident in VRAM simultaneously
  --image-mmap                Memory-map sd-cli weights via --mmap (default)
  --no-image-mmap             Load sd-cli weights into anonymous RAM instead of --mmap
  --image-vae-tiling          Decode VAE in 256x256 tiles (--vae-tiling --vae-tile-overlap 0.25)
  --no-image-vae-tiling       Decode VAE untiled (default on HIP/CUDA)
  -h, --help                  Show this help and exit

Pass-through flags:
  SERVER_FLAGS                Extra flags forwarded to Strata's HTTP server (serve.server),
                              e.g. --host 0.0.0.0 --port 8081
  -- ENGINE_FLAGS             Literal '--' separator followed by flags forwarded to
                              the strata engine, e.g. -- --kv int8 --prefill 2048

Examples:
  $cmd
  $cmd --ctx 65536 -- --prefill 2048

Config: reads --env-file, INFERENIX_ENV_FILE, or .env (see .env.template and $doc_ref).
HELP
}

strata_parse_env_args "$@"
set -- "${strata_launch_args[@]}"
if strata_has_help_flag "$@"; then
  qwen4_usage
  exit 0
fi
load_qwen4_env
if (( $# )) && [[ $1 != -* ]]; then
  if (( $# < 2 )) || [[ $2 == -* || -z $2 ]]; then
    qwen4_fail 'A positional model path requires a prepared directory.'
  fi
  STRATA_MODEL=$1
  STRATA_PREPARED_DIR=$2
  shift 2
fi

qwen4_check_model "$STRATA_MODEL"
ple_model=$(qwen4_resolve_ple_model "$STRATA_MODEL" "$STRATA_QWEN4_PLE_MODEL")
qwen4_check_ple_model "$ple_model"
qwen4_check_mmproj "${STRATA_MMPROJ:-}"

trunk=$STRATA_PREPARED_DIR/trunk40.gguf
pack=$STRATA_PREPARED_DIR/pack
mtp=$STRATA_PREPARED_DIR/mtp

if [[ ! -f $trunk || ! -r $trunk || ! -s $trunk ]]; then
  qwen4_fail "Missing prepared trunk GGUF: $trunk. Run ${qwen4_prepare_cmd:-strata-prepare-qwen4} first."
fi
qwen4_check_pack pack "$pack" ||
  qwen4_warn 'Trying the supplied pack anyway. If the backend fails, check the model and pack or run prepare into a fresh directory.'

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
    qwen4_fail "--engine is managed by this runner. Pass engine flags after '--', e.g.: ${qwen4_usage_cmd:-${0##*/}} -- --kv int8"
  elif [[ $arg == --ctx=* ]]; then
    STRATA_CTX=${arg#*=}
  elif [[ $arg == --ctx ]]; then
    [[ $# -gt 0 ]] || qwen4_fail '--ctx requires a value.'
    STRATA_CTX=$1
    shift
  elif [[ $arg == --mmproj=* ]]; then
    STRATA_MMPROJ=${arg#*=}
    qwen4_check_mmproj "$STRATA_MMPROJ"
  elif [[ $arg == --mmproj ]]; then
    [[ $# -gt 0 ]] || qwen4_fail '--mmproj requires a value.'
    STRATA_MMPROJ=$1
    qwen4_check_mmproj "$STRATA_MMPROJ"
    shift
  elif [[ $arg == --allowed-hosts=* ]]; then
    STRATA_QWEN4_ALLOWED_HOSTS=${arg#*=}
  elif [[ $arg == --allowed-hosts ]]; then
    [[ $# -gt 0 ]] || qwen4_fail '--allowed-hosts requires a value.'
    STRATA_QWEN4_ALLOWED_HOSTS=$1
    shift
  elif [[ $arg == --model-name=* ]]; then
    [[ -n ${arg#*=} ]] || qwen4_fail '--model-name requires a value.'
    STRATA_QWEN4_MODEL_NAME=${arg#*=}
  elif [[ $arg == --model-name ]]; then
    [[ $# -gt 0 && -n $1 ]] || qwen4_fail '--model-name requires a value.'
    STRATA_QWEN4_MODEL_NAME=$1
    shift
  elif [[ $arg == --image-model=* ]]; then
    [[ -n ${arg#*=} ]] || qwen4_fail '--image-model requires a value.'
    STRATA_IMAGE_MODEL=${arg#*=}
  elif [[ $arg == --image-model ]]; then
    [[ $# -gt 0 && -n $1 ]] || qwen4_fail '--image-model requires a value.'
    STRATA_IMAGE_MODEL=$1
    shift
  elif [[ $arg == --image-vae=* ]]; then
    [[ -n ${arg#*=} ]] || qwen4_fail '--image-vae requires a value.'
    STRATA_IMAGE_VAE=${arg#*=}
  elif [[ $arg == --image-vae ]]; then
    [[ $# -gt 0 && -n $1 ]] || qwen4_fail '--image-vae requires a value.'
    STRATA_IMAGE_VAE=$1
    shift
  elif [[ $arg == --image-llm=* ]]; then
    [[ -n ${arg#*=} ]] || qwen4_fail '--image-llm requires a value.'
    STRATA_IMAGE_LLM=${arg#*=}
  elif [[ $arg == --image-llm ]]; then
    [[ $# -gt 0 && -n $1 ]] || qwen4_fail '--image-llm requires a value.'
    STRATA_IMAGE_LLM=$1
    shift
  elif [[ $arg == --image-gpu-policy=* ]]; then
    [[ -n ${arg#*=} ]] || qwen4_fail '--image-gpu-policy requires a value.'
    STRATA_IMAGE_GPU_POLICY=${arg#*=}
  elif [[ $arg == --image-gpu-policy ]]; then
    [[ $# -gt 0 && -n $1 ]] || qwen4_fail '--image-gpu-policy requires a value.'
    STRATA_IMAGE_GPU_POLICY=$1
    shift
  elif [[ $arg == --image-reload=* ]]; then
    [[ -n ${arg#*=} ]] || qwen4_fail '--image-reload requires a value.'
    STRATA_IMAGE_RELOAD=${arg#*=}
  elif [[ $arg == --image-reload ]]; then
    [[ $# -gt 0 && -n $1 ]] || qwen4_fail '--image-reload requires a value.'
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

if declare -F qwen4_preflight >/dev/null; then qwen4_preflight; fi

strata_images_build_json qwen4_fail qwen4_warn \
  "${qwen4_sd_cli:-}" "${qwen4_sd_backend:-hip}" "${qwen4_sd_missing_hint:-}"

dflash2_active=false
dflash2_pack=''
want_dflash2=false
if [[ -n ${STRATA_QWEN4_USE_DFLASH2:-} ]]; then
  if qwen4_is_truthy "$STRATA_QWEN4_USE_DFLASH2"; then
    want_dflash2=true
  fi
elif [[ -n ${STRATA_QWEN4_DFLASH2_MODEL:-} ]]; then
  want_dflash2=true
fi

if [[ $want_dflash2 == true ]]; then
  if [[ -n ${STRATA_QWEN4_DFLASH2_MODEL:-} ]]; then
    if [[ ! -f $STRATA_QWEN4_DFLASH2_MODEL || ! -r $STRATA_QWEN4_DFLASH2_MODEL || ! -s $STRATA_QWEN4_DFLASH2_MODEL ]]; then
      qwen4_fail "DFlash2 pack is missing or unreadable: $STRATA_QWEN4_DFLASH2_MODEL"
    fi
    dflash2_pack=$STRATA_QWEN4_DFLASH2_MODEL
    dflash2_active=true
  elif [[ -f $STRATA_PREPARED_DIR/dflash2/dflash2.pack && -r $STRATA_PREPARED_DIR/dflash2/dflash2.pack && -s $STRATA_PREPARED_DIR/dflash2/dflash2.pack ]]; then
    dflash2_pack=$STRATA_PREPARED_DIR/dflash2/dflash2.pack
    dflash2_active=true
  else
    dflash2_matches=()
    if [[ -d $STRATA_PREPARED_DIR/dflash2 ]]; then
      shopt -s nullglob
      dflash2_matches=("$STRATA_PREPARED_DIR"/dflash2/*.pack)
      shopt -u nullglob
    fi
    if (( ${#dflash2_matches[@]} == 1 )) && [[ -f ${dflash2_matches[0]} && -r ${dflash2_matches[0]} && -s ${dflash2_matches[0]} ]]; then
      dflash2_pack=${dflash2_matches[0]}
      dflash2_active=true
    else
      qwen4_warn "INFERENIX_USE_DFLASH2_QWEN4 is enabled, but no DFlash2 pack exists under $STRATA_PREPARED_DIR/dflash2. Serving without DFlash2."
    fi
  fi
fi

if [[ $dflash2_active == true ]]; then
  STRATA_QWEN4_SPEC=${STRATA_QWEN4_SPEC:-5}
else
  STRATA_QWEN4_SPEC=${STRATA_QWEN4_SPEC:-4}
fi

engine_args=(
  --pack "$pack"
  --native "$trunk"
  --native-dense-gguf "$trunk"
  --ple-gguf "$ple_model"
  --expert-profile "$pack/expert-profile.bin"
  --expert-cache auto
  --prefill "$STRATA_QWEN4_PREFILL"
  --max-context "$STRATA_CTX"
  --kv "$STRATA_KV"
  --ple-io "$STRATA_QWEN4_PLE_IO"
  --spec "$STRATA_QWEN4_SPEC"
  --vram-reserve-mib "$STRATA_QWEN4_VRAM_RESERVE_MIB"
)

if [[ -n ${STRATA_RAM_CAP_GIB:-} ]]; then
  case ${STRATA_RAM_CAP_GIB,,} in
    0|none|off) ;;
    *) engine_args+=(--resident-budget-gib "$STRATA_RAM_CAP_GIB") ;;
  esac
fi
if [[ -n ${STRATA_THREADS:-} ]]; then
  engine_args+=(--pool-workers "$STRATA_THREADS")
fi
if [[ -n ${STRATA_QWEN4_CONVERSATION_CACHE_MIB:-} ]]; then
  engine_args+=(--conversation-cache-mib "$STRATA_QWEN4_CONVERSATION_CACHE_MIB")
fi

drafting_mode=''
if [[ $dflash2_active == true ]]; then
  drafting_mode=manual
  draft_conf=${STRATA_QWEN4_DRAFT_CONF:-0.5}
  engine_args+=(
    --draft dflash2
    --draft-model "$dflash2_pack"
    --draft-tap block-input
    --draft-fallback none
    --draft-conf "$draft_conf"
  )
  draft_vocab=''
  for candidate in \
    "$STRATA_PREPARED_DIR/dflash2/draft_vocab.bin" \
    "$mtp/draft_vocab.bin" \
    "${qwen4_data:+$qwen4_data/draft_vocab.bin}"; do
    if [[ -n $candidate && -f $candidate && -r $candidate && -s $candidate ]]; then
      draft_vocab=$candidate
      break
    fi
  done
  if [[ -n $draft_vocab ]]; then
    engine_args+=(--mtp-draft-vocab "$draft_vocab")
  fi
elif qwen4_is_truthy "$STRATA_QWEN4_USE_MTP"; then
  if [[ -d $mtp ]]; then
    qwen4_check_pack mtp "$mtp" ||
      qwen4_warn 'Trying the supplied draft pack anyway.'
    engine_args+=(--mtp "$mtp")
    if [[ -n ${STRATA_QWEN4_SPEC_MIN_P:-} ]]; then
      engine_args+=(--spec-min-p "$STRATA_QWEN4_SPEC_MIN_P")
    fi
  else
    qwen4_warn "INFERENIX_USE_MTP_QWEN4 is enabled, but no draft pack exists at $mtp. Serving without MTP."
  fi
fi

vision_json=null
if [[ -n ${STRATA_MMPROJ:-} ]]; then
  engine_args+=(--vision)
  vision_threads=${STRATA_QWEN4_VISION_THREADS:-${STRATA_THREADS:-4}}
  vision_json=$(jq -cn \
    --arg exe "$qwen4_vision" \
    --arg mmproj "$STRATA_MMPROJ" \
    --arg model "$trunk" \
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

allowed_hosts_json=$(jq -cn --arg raw "${STRATA_QWEN4_ALLOWED_HOSTS:-}" \
  '$raw | split(",") | map(gsub("^\\s+|\\s+$"; "")) | map(select(length > 0))')

spec_cost=0
if qwen4_is_truthy "${STRATA_QWEN4_SPEC_COST:-}"; then
  spec_cost=1
fi
rdna23=0
rdna23_exact=0
if [[ ${qwen4_backend:-} == hip ]]; then
  rdna23_setting=${STRATA_QWEN4_RDNA23:-1}
  if qwen4_is_truthy "$rdna23_setting"; then
    rdna23=1
    if qwen4_is_truthy "${STRATA_QWEN4_RDNA23_EXACT:-}"; then
      rdna23_exact=1
    fi
  fi
fi
ram_headroom=$(inferenix_ram_headroom_value "${STRATA_QWEN4_RAM_HEADROOM_GIB:-}")
env_json=$(jq -cn \
  --argjson spec_cost "$spec_cost" \
  --argjson rdna23 "$rdna23" \
  --argjson rdna23_exact "$rdna23_exact" \
  --arg ram_headroom "$ram_headroom" \
  '{ STRATA_NO_ARENA_THP: "1" }
   + (if $spec_cost == 1 then { STRATA_SPEC_COST: "1" } else {} end)
   + (if $rdna23 == 1 then { STRATA_RDNA23: "1" } else {} end)
   + (if $rdna23_exact == 1 then { STRATA_RDNA23_EXACT: "1" } else {} end)
   + (if $ram_headroom != "" then { STRATA_RESIDENT_HEADROOM_GIB: $ram_headroom } else {} end)')

runtime_dir=${RUNTIME_DIRECTORY:-${XDG_RUNTIME_DIR:-/tmp}}
mkdir -p -- "$runtime_dir"
cfg_file=$runtime_dir/inferenix-qwen4-${STRATA_PORT:-8080}.json
umask 077
jq -n \
  --arg exe "$qwen4_engine" \
  --arg backend "${qwen4_backend:-}" \
  --arg model_name "$STRATA_QWEN4_MODEL_NAME" \
  --arg drafting "$drafting_mode" \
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
  + (if $drafting != "" then { drafting: $drafting } else {} end)
  + (if $vision != null then { vision: $vision } else {} end)
  + (if $images != null then { images: $images } else {} end)
  + (if ($sampling | length) > 0 then { sampling: $sampling } else {} end)
  + (if ($allowed_hosts | length) > 0 then { allowed_hosts: $allowed_hosts } else {} end)' \
  > "$cfg_file"

qwen4_run "$qwen4_python" -m serve.server \
  --engine strata \
  --config "$cfg_file" \
  --tokenizer "$pack/tokenizer" \
  --offline \
  --host "${STRATA_HOST:-127.0.0.1}" \
  --port "${STRATA_PORT:-8080}" \
  "${server_extra_args[@]}"
