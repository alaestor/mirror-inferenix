#!/usr/bin/env bash
set -euo pipefail

common=$(realpath -- "${1:?launcher-common.sh}")
launcher=$(realpath -- "${2:?maya-launch.sh}")
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd -- "$work"

unset INFERENIX_ENV_FILE INFERENIX_HOST INFERENIX_PORT INFERENIX_CTX INFERENIX_KV
unset INFERENIX_MMPROJ INFERENIX_VISION_THREADS
unset INFERENIX_MODEL_NAME INFERENIX_MODEL_NAME_INKLING2MINI
unset INFERENIX_REASONING_EFFORT INFERENIX_REASONING_EFFORT_MAX
unset INFERENIX_MODEL_INKLING2MINI INFERENIX_MMPROJ_INKLING2MINI INFERENIX_VISION_THREADS_INKLING2MINI
unset INFERENIX_CTX_INKLING2MINI INFERENIX_KV_INKLING2MINI
unset INFERENIX_DRAFT_INKLING2MINI INFERENIX_CACHE_DIR_INKLING2MINI INFERENIX_API_KEY_INKLING2MINI
unset INFERENIX_REASONING_EFFORT_INKLING2MINI INFERENIX_REASONING_EFFORT_MAX_INKLING2MINI
unset IK2_KV IK2_FUSE_MASK IK2_GRAPH IK2_HBPF IK2_MEMTRIM IK2_DSC MAYA_UPDATE_CHECK

printf '#!%s\nexit 0\n' "$BASH" > maya-ik2
chmod +x maya-ik2
printf '#!%s\nexit 0\n' "$BASH" > maya-vision
chmod +x maya-vision
touch server.py strata_tokenizer.py
printf '{{ messages }}\n' > chat_template.jinja
printf 'gguf' > 'model file.gguf'
printf 'mmproj' > 'mmproj file.gguf'
: > empty-mmproj.gguf
printf 'not-gguf' > mmproj.bin
printf 'safetensors' > draft.safetensors
printf 'gguf' > draft.gguf

EXTRACT_COUNT="$work/extract-count"
: > "$EXTRACT_COUNT"

printf '#!%s\n' "$BASH" > fake-python
cat >> fake-python <<'STUB'
set -eu
script=$1
shift
if [[ $script == *strata_tokenizer.py ]]; then
  echo extracted >> "$EXTRACT_COUNT"
  out=
  while (( $# )); do
    if [[ $1 == --out ]]; then out=$2; shift 2; else shift; fi
  done
  mkdir -p "$out/tokenizer"
  printf '{}\n' > "$out/tokenizer/tokenizer.json"
  printf '{{ messages }}\n' > "$out/tokenizer/chat_template.jinja"
  exit 0
fi
printf 'ENV:UPDATE=%s KV=%s FUSE=%s GRAPH=%s HBPF=%s MEMTRIM=%s DSC=%s\n' \
  "${MAYA_UPDATE_CHECK:-}" "${IK2_KV:-}" "${IK2_FUSE_MASK:-}" "${IK2_GRAPH:-}" \
  "${IK2_HBPF:-}" "${IK2_MEMTRIM:-}" "${IK2_DSC:-}"
cfg=
args=("$@")
for (( i=0; i<${#args[@]}; i++ )); do
  if [[ ${args[i]} == --config ]]; then cfg=${args[i+1]}; fi
done
printf 'ARGS:%s\n' "$*"
printf 'CFG:%s\n' "$(jq -c . "$cfg")"
STUB
chmod +x fake-python
export EXTRACT_COUNT

cat > .env <<ENV
INFERENIX_MODEL_INKLING2MINI="$work/model file.gguf"
INFERENIX_CACHE_DIR_INKLING2MINI="$work/cache"
ENV

run() (
  # shellcheck disable=SC2034
  maya_engine="$work/maya-ik2"
  # shellcheck disable=SC2034
  maya_vision="${TEST_MAYA_VISION-$work/maya-vision}"
  # shellcheck disable=SC2034
  maya_python="$work/fake-python"
  # shellcheck disable=SC2034
  maya_server="$work/server.py"
  # shellcheck disable=SC2034
  maya_tokenizer_tool="$work/strata_tokenizer.py"
  # shellcheck disable=SC2034
  maya_chat_template="$work/chat_template.jinja"
  # shellcheck disable=SC1090
  source "$common"
  # shellcheck disable=SC1090
  source "$launcher"
)

# Default run extracts tokenizer once and writes expected config + gfx11 tuning env.
run > actual
[[ $(wc -l < "$EXTRACT_COUNT") -eq 1 ]]
grep -Fq 'ENV:UPDATE=0 KV=fp8 FUSE=0xf14f GRAPH=1 HBPF=183 MEMTRIM=0x13 DSC=' actual
grep -Fq "ARGS:--engine maya --config $work/cache/config.json --host 127.0.0.1 --port 8080" actual
grep -Fq "\"exe\":\"$work/maya-ik2\"" actual
grep -Fq "\"args\":[\"--model\",\"$work/model file.gguf\",\"--max-context\",\"163840\"]" actual
grep -Fq '"model_name":"inkling-2-mini"' actual
if grep -Fq '"vision"' actual; then exit 1; fi

# Second run reuses cached tokenizer without re-extracting.
run > actual2
[[ $(wc -l < "$EXTRACT_COUNT") -eq 1 ]]

# Empty family KV override or auto resets to fp8 default.
INFERENIX_KV=q4_0 INFERENIX_KV_INKLING2MINI='' run > actual
grep -Fq 'KV=fp8 ' actual
INFERENIX_KV=q4_0 INFERENIX_KV_INKLING2MINI=auto run > actual
grep -Fq 'KV=fp8 ' actual

# Caller env overrides for IK2_* are preserved.
IK2_GRAPH=0 IK2_HBPF=0 INFERENIX_KV_INKLING2MINI=fp16 run > actual
grep -Fq 'KV=fp16 FUSE=0xf14f GRAPH=0 HBPF=0 MEMTRIM=0x13' actual
if grep -Fq '"reasoning_effort"' actual; then exit 1; fi

# Reasoning effort default and ceiling: decimals serialize as JSON numbers, names as strings.
INFERENIX_REASONING_EFFORT=high \
  INFERENIX_REASONING_EFFORT_INKLING2MINI=0.25 \
  INFERENIX_REASONING_EFFORT_MAX_INKLING2MINI=0.3 \
  run > actual
grep -Fq '"reasoning_effort":0.25' actual
grep -Fq '"reasoning_effort_max":0.3' actual

INFERENIX_REASONING_EFFORT_INKLING2MINI=low \
  INFERENIX_REASONING_EFFORT_MAX_INKLING2MINI=medium \
  run > actual
grep -Fq '"reasoning_effort":"low"' actual
grep -Fq '"reasoning_effort_max":"medium"' actual

# Draft safetensors, custom env-file, API key, frontend args, and engine passthrough.
cat > 'other profile' <<ENV
INFERENIX_MODEL_INKLING2MINI="$work/model file.gguf"
INFERENIX_CACHE_DIR_INKLING2MINI="$work/cache"
INFERENIX_DRAFT_INKLING2MINI="$work/draft.safetensors"
INFERENIX_CTX_INKLING2MINI=131072
INFERENIX_KV_INKLING2MINI=fp16
INFERENIX_HOST=localhost
INFERENIX_PORT=8091
INFERENIX_API_KEY_INKLING2MINI=secret-token
ENV
run --env-file 'other profile' --fit-max-tokens -- --chunk 1024 > actual
grep -Fq 'ENV:UPDATE=0 KV=fp16 FUSE=0xf14f GRAPH=1 HBPF=183 MEMTRIM=0x13 DSC=7' actual
grep -Fq -- '--host localhost --port 8091 --api-key secret-token --fit-max-tokens' actual
grep -Fq "\"args\":[\"--model\",\"$work/model file.gguf\",\"--max-context\",\"131072\",\"--draft\",\"$work/draft.safetensors\",\"--chunk\",\"1024\"]" actual

# Optional CPU vision encoder via env var, CLI flag override, and threads.
INFERENIX_MMPROJ_INKLING2MINI="$work/mmproj file.gguf" run > actual
grep -Fq "\"vision\":{\"exe\":\"$work/maya-vision\",\"mmproj\":\"$work/mmproj file.gguf\",\"model\":\"$work/model file.gguf\",\"gpu\":false,\"resident\":true}" actual

INFERENIX_VISION_THREADS_INKLING2MINI=8 run --mmproj "$work/mmproj file.gguf" > actual
grep -Fq "\"vision\":{\"exe\":\"$work/maya-vision\",\"mmproj\":\"$work/mmproj file.gguf\",\"model\":\"$work/model file.gguf\",\"gpu\":false,\"resident\":true,\"threads\":8}" actual
if grep -Fq -- '--mmproj' actual; then exit 1; fi

INFERENIX_MMPROJ_INKLING2MINI="$work/mmproj file.gguf" run --mmproj= > actual
if grep -Fq '"vision"' actual; then exit 1; fi

# CLI --model / -m overrides env.
printf 'gguf' > 'cli model.gguf'
run --model "$work/cli model.gguf" > actual
grep -Fq "\"args\":[\"--model\",\"$work/cli model.gguf\",\"--max-context\",\"163840\"]" actual
run --model="$work/cli model.gguf" > actual
grep -Fq "\"args\":[\"--model\",\"$work/cli model.gguf\",\"--max-context\",\"163840\"]" actual
run -m "$work/cli model.gguf" > actual
grep -Fq "\"args\":[\"--model\",\"$work/cli model.gguf\",\"--max-context\",\"163840\"]" actual

# Model name resolves from INFERENIX_MODEL_NAME_INKLING2MINI and yields to CLI --model-name.
INFERENIX_MODEL_NAME_INKLING2MINI=inkling-2-mini-q4km run > actual
grep -Fq '"model_name":"inkling-2-mini-q4km"' actual
INFERENIX_MODEL_NAME_INKLING2MINI=inkling-2-mini-q4km run --model-name inkling-cli > actual
grep -Fq '"model_name":"inkling-cli"' actual
INFERENIX_MODEL_NAME_INKLING2MINI=inkling-2-mini-q4km run --model-name=inkling-eq > actual
grep -Fq '"model_name":"inkling-eq"' actual

run --help > actual
grep -Fq -- 'SERVER_FLAGS' actual
grep -Fq -- '-- ENGINE_FLAGS' actual

# Negative cases.
fails_with() {
  local expected=$1
  shift
  if (run "$@") > actual 2>&1; then
    echo "Unexpected launch success: $*" >&2
    exit 1
  fi
  grep -Fq -- "$expected" actual || { cat actual >&2; exit 1; }
}
fails_with '--engine is managed by this runner' --engine options
fails_with '--engine is managed by this runner' --engine=options
fails_with '--model requires a path' --model
fails_with 'Cannot read configuration' --env-file missing
INFERENIX_KV=q4_0 fails_with "Unsupported Maya Inkling KV format 'q4_0'"
INFERENIX_REASONING_EFFORT_INKLING2MINI=1.0 fails_with "Unsupported INFERENIX_REASONING_EFFORT_INKLING2MINI '1.0'"
INFERENIX_REASONING_EFFORT_INKLING2MINI=-0.1 fails_with "Unsupported INFERENIX_REASONING_EFFORT_INKLING2MINI '-0.1'"
INFERENIX_REASONING_EFFORT_MAX_INKLING2MINI=auto fails_with "Unsupported INFERENIX_REASONING_EFFORT_MAX_INKLING2MINI 'auto'"
INFERENIX_REASONING_EFFORT_MAX_INKLING2MINI=bogus fails_with "Unsupported INFERENIX_REASONING_EFFORT_MAX_INKLING2MINI 'bogus'"
INFERENIX_DRAFT_INKLING2MINI="$work/draft.gguf" fails_with 'does not load GGUF dflash drafters'
INFERENIX_DRAFT_INKLING2MINI="$work/missing.safetensors" fails_with 'INFERENIX_DRAFT_INKLING2MINI'
INFERENIX_MMPROJ_INKLING2MINI="$work/missing-mmproj.gguf" fails_with 'INFERENIX_MMPROJ_INKLING2MINI'
INFERENIX_MMPROJ_INKLING2MINI="$work/empty-mmproj.gguf" fails_with 'INFERENIX_MMPROJ_INKLING2MINI'
INFERENIX_MMPROJ_INKLING2MINI="$work/mmproj.bin" fails_with 'INFERENIX_MMPROJ_INKLING2MINI'
TEST_MAYA_VISION="$work/missing-vision" INFERENIX_MMPROJ_INKLING2MINI="$work/mmproj file.gguf" fails_with 'Missing Maya vision encoder'
INFERENIX_VISION_THREADS_INKLING2MINI=0 fails_with 'INFERENIX_VISION_THREADS_INKLING2MINI'
fails_with '--mmproj requires a path' --mmproj
fails_with '--model-name requires a value' --model-name
fails_with '--model-name requires a value' --model-name=
mv -- 'model file.gguf' unavailable.gguf
fails_with 'INFERENIX_MODEL_INKLING2MINI'
