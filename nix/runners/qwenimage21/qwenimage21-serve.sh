# Standalone Qwen-Image-2.1-Turbo launcher (stable-diffusion.cpp sd-server).
# Sourced or embedded by nix/runners/qwenimage21/launcher.nix and native/strata/run.sh.

qwenimage21_fail() {
  echo "error: $*" >&2
  exit 1
}

qwenimage21_usage() {
  cat <<'EOF'
Usage: inferenix-qwenimage21 [options] [-- extra sd-server args]

Serve Qwen-Image-2.1-Turbo standalone via stable-diffusion.cpp (sd-server)
without loading a chat LLM. Exposes OpenAI-compatible GET /v1/models,
POST /v1/images/generations, and POST /v1/images/edits.

Options:
  --env-file PATH             Read a trusted Bash config file instead of .env
  --host HOST                 Bind address (default: 127.0.0.1)
  --port PORT                 Listen port (default: 8080)
  --model, --image-model PATH Path to Qwen-Image-2.1-Turbo denoiser GGUF (required)
  --image-vae PATH            Path to qwen_image_2.1_vae_bf16.safetensors (auto-discovered)
  --image-llm PATH            Path to Qwen3-VL-8B text encoder GGUF (auto-discovered)
  --image-llm-vision PATH     Path to Qwen3-VL-8B vision mmproj GGUF (optional; needed for /v1/images/edits)
  --model-name, --image-model-name NAME
                              Model ID reported by /v1/models (default: qwen-image-2.1-turbo)
  --image-offload             Stage weights in RAM via --offload-to-cpu (default)
  --no-image-offload          Keep all weights resident in VRAM simultaneously
  --image-mmap                Memory-map GGUF weights via --mmap (default)
  --no-image-mmap             Load GGUF weights into anonymous RAM instead of --mmap
  --image-vae-tiling          Enable --vae-tiling --vae-tile-overlap 0.25 (for 16 GiB GPUs)
  --no-image-vae-tiling       Decode VAE untiled (default)
  --steps N                   Default sampling steps (default: 8, with Turbo sigmas)
  --width PX                  Default output width (default: 1024)
  --height PX                 Default output height (default: 1024)
  --ui                        Serve the bundled local web UI at / (off by default)
  --no-ui                     Disable the bundled web UI (default)
  -h, --help                  Show this help and exit

Settings resolve from CLI flags -> INFERENIX_<SETTING>_QWENIMAGE21 -> INFERENIX_<SETTING> -> defaults.
EOF
}

qwenimage21_bool() {
  case $1 in
    1|true|TRUE|yes|YES|on|ON) printf '1\n' ;;
    0|false|FALSE|no|NO|off|OFF) printf '0\n' ;;
    *) qwenimage21_fail "Invalid boolean value for $2: $1 (expected 0 or 1)" ;;
  esac
}

qwenimage21_uint() {
  if [[ ! $1 =~ ^[1-9][0-9]*$ ]]; then
    qwenimage21_fail "Invalid positive integer for $2: $1"
  fi
}

if strata_has_help_flag "$@"; then
  qwenimage21_usage
  exit 0
fi

strata_parse_env_args "$@"
set -- "${strata_launch_args[@]}"
inferenix_source_env

inferenix_apply QWENIMAGE21 HOST Q21_HOST
inferenix_apply QWENIMAGE21 PORT Q21_PORT
inferenix_apply QWENIMAGE21 IMAGE_MODEL Q21_MODEL
inferenix_apply QWENIMAGE21 IMAGE_VAE Q21_VAE
inferenix_apply QWENIMAGE21 IMAGE_LLM Q21_LLM
inferenix_apply QWENIMAGE21 IMAGE_LLM_VISION Q21_LLM_VISION
inferenix_apply QWENIMAGE21 IMAGE_MODEL_NAME Q21_MODEL_NAME
if [[ -z $Q21_MODEL_NAME ]]; then
  inferenix_apply QWENIMAGE21 MODEL_NAME Q21_MODEL_NAME
fi
inferenix_apply QWENIMAGE21 IMAGE_OFFLOAD Q21_OFFLOAD
inferenix_apply QWENIMAGE21 IMAGE_MMAP Q21_MMAP
inferenix_apply QWENIMAGE21 IMAGE_VAE_TILING Q21_VAE_TILING
inferenix_apply QWENIMAGE21 IMAGE_STEPS Q21_STEPS
inferenix_apply QWENIMAGE21 IMAGE_WIDTH Q21_WIDTH
inferenix_apply QWENIMAGE21 IMAGE_HEIGHT Q21_HEIGHT
inferenix_apply QWENIMAGE21 IMAGE_UI Q21_UI

extra_args=()
while [[ $# -gt 0 ]]; do
  case $1 in
    --env-file) shift 2 ;;
    --env-file=*) shift ;;
    --host) [[ $# -ge 2 ]] || qwenimage21_fail "--host requires a value"; Q21_HOST=$2; shift 2 ;;
    --host=*) Q21_HOST=${1#*=}; shift ;;
    --port) [[ $# -ge 2 ]] || qwenimage21_fail "--port requires a value"; Q21_PORT=$2; shift 2 ;;
    --port=*) Q21_PORT=${1#*=}; shift ;;
    --model|--image-model) [[ $# -ge 2 ]] || qwenimage21_fail "$1 requires a value"; Q21_MODEL=$2; shift 2 ;;
    --model=*|--image-model=*) Q21_MODEL=${1#*=}; shift ;;
    --image-vae) [[ $# -ge 2 ]] || qwenimage21_fail "--image-vae requires a value"; Q21_VAE=$2; shift 2 ;;
    --image-vae=*) Q21_VAE=${1#*=}; shift ;;
    --image-llm) [[ $# -ge 2 ]] || qwenimage21_fail "--image-llm requires a value"; Q21_LLM=$2; shift 2 ;;
    --image-llm=*) Q21_LLM=${1#*=}; shift ;;
    --image-llm-vision) [[ $# -ge 2 ]] || qwenimage21_fail "--image-llm-vision requires a value"; Q21_LLM_VISION=$2; shift 2 ;;
    --image-llm-vision=*) Q21_LLM_VISION=${1#*=}; shift ;;
    --model-name|--image-model-name) [[ $# -ge 2 ]] || qwenimage21_fail "$1 requires a value"; Q21_MODEL_NAME=$2; shift 2 ;;
    --model-name=*|--image-model-name=*) Q21_MODEL_NAME=${1#*=}; shift ;;
    --image-offload) Q21_OFFLOAD=1; shift ;;
    --no-image-offload) Q21_OFFLOAD=0; shift ;;
    --image-mmap) Q21_MMAP=1; shift ;;
    --no-image-mmap) Q21_MMAP=0; shift ;;
    --image-vae-tiling) Q21_VAE_TILING=1; shift ;;
    --no-image-vae-tiling) Q21_VAE_TILING=0; shift ;;
    --steps) [[ $# -ge 2 ]] || qwenimage21_fail "--steps requires a value"; Q21_STEPS=$2; shift 2 ;;
    --steps=*) Q21_STEPS=${1#*=}; shift ;;
    --width) [[ $# -ge 2 ]] || qwenimage21_fail "--width requires a value"; Q21_WIDTH=$2; shift 2 ;;
    --width=*) Q21_WIDTH=${1#*=}; shift ;;
    --height) [[ $# -ge 2 ]] || qwenimage21_fail "--height requires a value"; Q21_HEIGHT=$2; shift 2 ;;
    --height=*) Q21_HEIGHT=${1#*=}; shift ;;
    --ui) Q21_UI=1; shift ;;
    --no-ui) Q21_UI=0; shift ;;
    --) shift; extra_args=("$@"); break ;;
    -h|--help) qwenimage21_usage; exit 0 ;;
    *) qwenimage21_fail "Unknown option: $1 (pass extra sd-server flags after --)" ;;
  esac
done

Q21_HOST=${Q21_HOST:-127.0.0.1}
Q21_PORT=${Q21_PORT:-8080}
Q21_MODEL_NAME=${Q21_MODEL_NAME:-qwen-image-2.1-turbo}
Q21_OFFLOAD=$(qwenimage21_bool "${Q21_OFFLOAD:-1}" INFERENIX_IMAGE_OFFLOAD)
Q21_MMAP=$(qwenimage21_bool "${Q21_MMAP:-1}" INFERENIX_IMAGE_MMAP)
Q21_VAE_TILING=$(qwenimage21_bool "${Q21_VAE_TILING:-0}" INFERENIX_IMAGE_VAE_TILING)
Q21_STEPS=${Q21_STEPS:-8}
Q21_WIDTH=${Q21_WIDTH:-1024}
Q21_HEIGHT=${Q21_HEIGHT:-1024}
Q21_UI=$(qwenimage21_bool "${Q21_UI:-0}" INFERENIX_IMAGE_UI)

qwenimage21_uint "$Q21_PORT" INFERENIX_PORT
if (( Q21_PORT > 65535 )); then
  qwenimage21_fail "Invalid port: $Q21_PORT (must be 1..65535)"
fi
qwenimage21_uint "$Q21_STEPS" INFERENIX_IMAGE_STEPS
qwenimage21_uint "$Q21_WIDTH" INFERENIX_IMAGE_WIDTH
qwenimage21_uint "$Q21_HEIGHT" INFERENIX_IMAGE_HEIGHT

if [[ -z ${qwenimage21_sd_server:-} || ! -x $qwenimage21_sd_server ]]; then
  qwenimage21_fail "sd-server binary is missing or not executable.${qwenimage21_sd_missing_hint:+ $qwenimage21_sd_missing_hint}"
fi

if [[ -z $Q21_MODEL ]]; then
  qwenimage21_fail "INFERENIX_IMAGE_MODEL (or --image-model) is required."
fi
if [[ ! -f $Q21_MODEL || ! -r $Q21_MODEL || ! -s $Q21_MODEL ]]; then
  qwenimage21_fail "Image denoiser file is missing, unreadable, or empty: $Q21_MODEL"
fi

image_dir=$(dirname -- "$Q21_MODEL")
Q21_VAE=${Q21_VAE:-$image_dir/qwen_image_2.1_vae_bf16.safetensors}
if [[ ! -f $Q21_VAE || ! -r $Q21_VAE || ! -s $Q21_VAE ]]; then
  qwenimage21_fail "Image VAE file is missing, unreadable, or empty: $Q21_VAE (set INFERENIX_IMAGE_VAE or place qwen_image_2.1_vae_bf16.safetensors beside $Q21_MODEL)."
fi

Q21_LLM=${Q21_LLM:-$image_dir/Qwen3-VL-8B-Instruct-UD-Q4_K_XL.gguf}
if [[ ! -f $Q21_LLM || ! -r $Q21_LLM || ! -s $Q21_LLM ]]; then
  qwenimage21_fail "Image text encoder GGUF is missing, unreadable, or empty: $Q21_LLM (set INFERENIX_IMAGE_LLM or place Qwen3-VL-8B-Instruct-UD-Q4_K_XL.gguf beside $Q21_MODEL)."
fi
if [[ -n ${Q21_LLM_VISION:-} && ( ! -f $Q21_LLM_VISION || ! -r $Q21_LLM_VISION || ! -s $Q21_LLM_VISION ) ]]; then
  qwenimage21_fail "Image vision mmproj GGUF is missing, unreadable, or empty: $Q21_LLM_VISION"
fi

turbo_sigmas="1.0,0.978453,0.95418,0.926626,0.89508,0.845148,0.704534,0.414568,0.0"

args=(
  --listen-ip "$Q21_HOST"
  --listen-port "$Q21_PORT"
  --model-name "$Q21_MODEL_NAME"
  --diffusion-model "$Q21_MODEL"
  --vae "$Q21_VAE"
  --llm "$Q21_LLM"
  --steps "$Q21_STEPS"
  --cfg-scale 1.0
  --strength 1.0
  --seed -1
  --sampling-method euler
  -W "$Q21_WIDTH"
  -H "$Q21_HEIGHT"
  --diffusion-fa
)
if [[ -n ${Q21_LLM_VISION:-} ]]; then
  args+=(--llm_vision "$Q21_LLM_VISION")
fi
if [[ $Q21_STEPS == 8 ]]; then
  args+=(--sigmas "$turbo_sigmas")
fi
if [[ $Q21_OFFLOAD == 1 ]]; then
  args+=(--offload-to-cpu)
fi
if [[ $Q21_MMAP == 1 ]]; then
  args+=(--mmap)
fi
if [[ $Q21_VAE_TILING == 1 ]]; then
  args+=(--vae-tiling --vae-tile-overlap 0.25)
fi
if [[ $Q21_UI == 1 ]]; then
  if [[ -z ${qwenimage21_ui_html:-} || ! -f $qwenimage21_ui_html || ! -r $qwenimage21_ui_html ]]; then
    qwenimage21_fail "Bundled UI file is missing or unreadable: ${qwenimage21_ui_html:-<unset>}"
  fi
  args+=(--serve-html-path "$qwenimage21_ui_html")
fi

qwenimage21_run "$qwenimage21_sd_server" "${args[@]}" "${extra_args[@]}"
