#!/usr/bin/env bash
set -euo pipefail

common=$1
serve_script=$2
ui_html=$3

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

fake_sd="$tmp/sd-server"
printf '#!%s\nprintf "%%s\\n" "$@"\n' "$BASH" > "$fake_sd"
chmod +x "$fake_sd"

mkdir -p "$tmp/qwen-image"
dit="$tmp/qwen-image/qwen-image-2.1-turbo-Q4_K.gguf"
vae="$tmp/qwen-image/qwen_image_2.1_vae_bf16.safetensors"
llm="$tmp/qwen-image/Qwen3-VL-8B-Instruct-UD-Q4_K_XL.gguf"
printf 'dit' > "$dit"
printf 'vae' > "$vae"
printf 'llm' > "$llm"

run_serve() {
  local env_file=$1
  shift
  bash -c '
    set -euo pipefail
    source "$1"
    qwenimage21_run() { "$@"; }
    qwenimage21_sd_server=${FAKE_SD_SERVER}
    qwenimage21_sd_missing_hint=""
    qwenimage21_ui_html=${UI_HTML}
    serve_script=$2
    shift 2
    source "$serve_script"
  ' _ "$common" "$serve_script" --env-file "$env_file" "$@"
}

# 1. Defaults + sibling VAE/LLM auto-discovery.
cat > "$tmp/default.env" <<EOF
INFERENIX_IMAGE_MODEL=$dit
EOF
out=$(FAKE_SD_SERVER=$fake_sd UI_HTML=$ui_html run_serve "$tmp/default.env")
grep -Fx -- '--listen-ip' <<< "$out" >/dev/null
grep -Fx -- '127.0.0.1' <<< "$out" >/dev/null
grep -Fx -- '--listen-port' <<< "$out" >/dev/null
grep -Fx -- '8080' <<< "$out" >/dev/null
grep -Fx -- '--model-name' <<< "$out" >/dev/null
grep -Fx -- 'qwen-image-2.1-turbo' <<< "$out" >/dev/null
grep -Fx -- "$dit" <<< "$out" >/dev/null
grep -Fx -- "$vae" <<< "$out" >/dev/null
grep -Fx -- "$llm" <<< "$out" >/dev/null
grep -Fx -- '--diffusion-fa' <<< "$out" >/dev/null
grep -Fx -- '--strength' <<< "$out" >/dev/null
grep -Fx -- '1.0' <<< "$out" >/dev/null
grep -Fx -- '--seed' <<< "$out" >/dev/null
grep -Fx -- '-1' <<< "$out" >/dev/null
grep -Fx -- '--offload-to-cpu' <<< "$out" >/dev/null
grep -Fx -- '--mmap' <<< "$out" >/dev/null
grep -Fx -- '--sigmas' <<< "$out" >/dev/null
if grep -Fx -- '--vae-tiling' <<< "$out" >/dev/null; then
  echo 'expected --vae-tiling off by default' >&2
  exit 1
fi
if grep -Fx -- '--serve-html-path' <<< "$out" >/dev/null; then
  echo 'expected --serve-html-path off by default' >&2
  exit 1
fi
if grep -Fx -- '--llm_vision' <<< "$out" >/dev/null; then
  echo 'expected --llm_vision omitted by default' >&2
  exit 1
fi

# 1b. Opt-in --ui serves the bundled frontend HTML.
out=$(FAKE_SD_SERVER=$fake_sd UI_HTML=$ui_html run_serve "$tmp/default.env" --ui)
grep -Fx -- '--serve-html-path' <<< "$out" >/dev/null
grep -Fx -- "$ui_html" <<< "$out" >/dev/null

# 2. Family-specific overrides beat shared settings, and CLI overrides both.
alt_vae="$tmp/alt-vae.safetensors"
alt_llm="$tmp/alt-llm.gguf"
alt_vision="$tmp/alt-mmproj.gguf"
printf 'alt-vae' > "$alt_vae"
printf 'alt-llm' > "$alt_llm"
printf 'alt-vision' > "$alt_vision"
cat > "$tmp/override.env" <<EOF
INFERENIX_HOST=0.0.0.0
INFERENIX_HOST_QWENIMAGE21=100.64.0.9
INFERENIX_PORT=9000
INFERENIX_PORT_QWENIMAGE21=9090
INFERENIX_IMAGE_MODEL=$dit
INFERENIX_IMAGE_VAE=$alt_vae
INFERENIX_IMAGE_LLM=$alt_llm
INFERENIX_IMAGE_LLM_VISION_QWENIMAGE21=$alt_vision
INFERENIX_IMAGE_OFFLOAD=1
INFERENIX_IMAGE_OFFLOAD_QWENIMAGE21=0
INFERENIX_IMAGE_MMAP_QWENIMAGE21=0
INFERENIX_IMAGE_VAE_TILING_QWENIMAGE21=1
INFERENIX_IMAGE_MODEL_NAME_QWENIMAGE21=custom-turbo
EOF
out=$(FAKE_SD_SERVER=$fake_sd UI_HTML=$ui_html run_serve "$tmp/override.env" --steps 12 --width 512 --height 768 -- --threads 8)
grep -Fx -- '100.64.0.9' <<< "$out" >/dev/null
grep -Fx -- '9090' <<< "$out" >/dev/null
grep -Fx -- 'custom-turbo' <<< "$out" >/dev/null
grep -Fx -- "$alt_vae" <<< "$out" >/dev/null
grep -Fx -- "$alt_llm" <<< "$out" >/dev/null
grep -Fx -- '--llm_vision' <<< "$out" >/dev/null
grep -Fx -- "$alt_vision" <<< "$out" >/dev/null
grep -Fx -- '--vae-tiling' <<< "$out" >/dev/null
grep -Fx -- '0.25' <<< "$out" >/dev/null
grep -Fx -- '12' <<< "$out" >/dev/null
grep -Fx -- '512' <<< "$out" >/dev/null
grep -Fx -- '768' <<< "$out" >/dev/null
grep -Fx -- '--threads' <<< "$out" >/dev/null
if grep -Fx -- '--offload-to-cpu' <<< "$out" >/dev/null; then
  echo 'expected --offload-to-cpu disabled' >&2
  exit 1
fi
if grep -Fx -- '--mmap' <<< "$out" >/dev/null; then
  echo 'expected --mmap disabled' >&2
  exit 1
fi
if grep -Fx -- '--sigmas' <<< "$out" >/dev/null; then
  echo 'expected Turbo --sigmas omitted when steps != 8' >&2
  exit 1
fi

# 3. Negative cases: missing model, missing sibling VAE, invalid port, missing binary, missing UI.
: > "$tmp/empty.env"
if FAKE_SD_SERVER=$fake_sd UI_HTML=$ui_html run_serve "$tmp/empty.env" 2>/dev/null; then
  echo 'expected failure without INFERENIX_IMAGE_MODEL' >&2
  exit 1
fi

mkdir -p "$tmp/incomplete"
printf 'dit' > "$tmp/incomplete/qwen-image-2.1-turbo-Q4_K.gguf"
cat > "$tmp/incomplete.env" <<EOF
INFERENIX_IMAGE_MODEL=$tmp/incomplete/qwen-image-2.1-turbo-Q4_K.gguf
EOF
if FAKE_SD_SERVER=$fake_sd UI_HTML=$ui_html run_serve "$tmp/incomplete.env" 2>/dev/null; then
  echo 'expected failure with missing sibling VAE/LLM' >&2
  exit 1
fi

if FAKE_SD_SERVER=$fake_sd UI_HTML=$ui_html run_serve "$tmp/default.env" --port 70000 2>/dev/null; then
  echo 'expected failure on out-of-range port' >&2
  exit 1
fi

if FAKE_SD_SERVER=/nonexistent/sd-server UI_HTML=$ui_html run_serve "$tmp/default.env" 2>/dev/null; then
  echo 'expected failure when sd-server binary is absent' >&2
  exit 1
fi

if FAKE_SD_SERVER=$fake_sd UI_HTML=/nonexistent/index.html run_serve "$tmp/default.env" --ui 2>/dev/null; then
  echo 'expected failure when bundled UI file is absent' >&2
  exit 1
fi

if FAKE_SD_SERVER=$fake_sd UI_HTML=$ui_html run_serve "$tmp/default.env" --image-llm-vision /nonexistent/mmproj.gguf 2>/dev/null; then
  echo 'expected failure when --image-llm-vision file is absent' >&2
  exit 1
fi
