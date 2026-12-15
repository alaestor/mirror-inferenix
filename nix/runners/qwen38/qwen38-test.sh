#!/usr/bin/env bash
set -euo pipefail
common=$1
inputs=$2
prepare=$3
serve=$4
packaged_prepare=$5
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
mkdir 'config data' tools data raw runtime
export INFERENIX_ENV_FILE="$PWD/config data/empty"
touch "$INFERENIX_ENV_FILE"
printf 'weight data' > 'model shard.gguf'
printf 'vision data' > 'vision data.gguf'
printf 'manifest without pinned hash' > raw/mtp-manifest.json
printf 'profile' > data/expert-profile.bin
printf 'vocab' > data/draft_vocab.bin

run_prepare() (
  set -e
  source "$common"
  source "$inputs"
  qwen38_pack_tools=tools
  qwen38_pack_data=data
  python() {
    local tool=$1 in=$3 out=${*: -1}
    case $tool in
      tools/iq_pack.py)
        [[ $in == 'model shard.gguf' ]]
        mkdir -p "$out/tokenizer"
        printf data > "$out/dense.bin"
        if [[ ${FAIL_PACK:-} ]]; then return 42; fi
        printf data > "$out/index.txt"
        printf data > "$out/native_experts.txt"
        printf data > "$out/tokenizer/vocab.json"
        if [[ ${RACE_PACK:-} ]]; then
          local staging=${out%/*}
          mkdir "${staging%/*}/pack"
          printf winner > "${staging%/*}/pack/dense.bin"
        fi
        ;;
      tools/mtp_pack.py)
        [[ $in == raw ]]
        printf data > "$out"
        ;;
      tools/mtp_rt.py)
        [[ -s $in ]]
        mkdir "$out"
        printf data > "$out/dense.bin"
        printf data > "$out/dense.txt"
        printf data > "$out/experts.bin"
        ;;
      *) return 99 ;;
    esac
  }
  set -- "$@"
  source "$prepare"
)
run_serve() (
  export RUNTIME_DIRECTORY="$work/runtime"
  source "$common"
  source "$inputs"
  qwen38_engine=/fake/strata
  qwen38_backend=${FAKE_SD_BACKEND-hip}
  qwen38_vision=/fake/strata-vision
  qwen38_python=/fake/python
  qwen38_sd_cli=${FAKE_SD_CLI-/fake/sd-cli}
  qwen38_sd_backend=${FAKE_SD_BACKEND-hip}
  qwen38_sd_missing_hint=${FAKE_SD_HINT-}
  qwen38_run() { printf '%s\n' "$@"; }
  set -- "$@"
  source "$serve"
)
expect_failure() {
  local status=0
  "$@" > stdout 2> stderr || status=$?
  [[ $status != 0 ]]
}

# The installed wrapper gives actionable errors before creating outputs.
expect_failure "$packaged_prepare"
grep -F 'readable, nonempty model GGUF' stderr
expect_failure "$packaged_prepare" 'model shard.gguf' missing nonexistent
grep -F 'Draft source is not a readable GGUF or directory with mtp-manifest.json' stderr
[[ ! -e missing ]]

# Raw draft tensors with a caller-supplied manifest go straight to the converter.
run_prepare 'model shard.gguf' 'prepared data' raw > stdout
[[ -s 'prepared data/pack/dense.bin' && -s 'prepared data/mtp/draft_vocab.bin' ]]
[[ ! -e 'prepared data/mtp-q2_0.gguf' ]]
# Existing outputs stay intact; a rerun never needs to open the draft source.
run_prepare 'model shard.gguf' 'prepared data' nonexistent > stdout
grep -F 'No packs to prepare' stdout

# A failed converter publishes no partial pack or scratch directory.
set +e
FAIL_PACK=1 run_prepare 'model shard.gguf' failed raw > stdout 2> stderr
status=$?
set -e
[[ $status == 42 ]]
[[ -d failed && -z $(ls -A failed) ]]

# Another preparer can publish after the initial check. Keep that pack intact.
set +e
RACE_PACK=1 run_prepare 'model shard.gguf' racing > stdout 2> stderr
status=$?
set -e
[[ $status == 2 && $(cat racing/pack/dense.bin) == winner ]]
[[ $(ls -A racing) == pack && ! -s stdout ]]
grep -F 'Could not publish' stderr

# Prepare may produce a pack without a draft, and can fill in the draft later.
run_prepare 'model shard.gguf' nodraft > stdout 2> stderr
grep -F 'No draft source supplied' stderr
[[ -s nodraft/pack/dense.bin && ! -e nodraft/mtp ]]
printf 'existing' > nodraft/pack/dense.bin
printf 'packed MTP GGUF' > 'packed draft.gguf'
run_prepare 'model shard.gguf' nodraft 'packed draft.gguf' > stdout
[[ $(cat nodraft/pack/dense.bin) == existing && -s nodraft/mtp/experts.bin ]]

# Missing pack directory fails fast with the prepare command instead of passing an absent --pack to the engine.
expect_failure run_serve 'model shard.gguf' missing
grep -F 'Missing prepared pack directory: missing/pack' stderr
grep -F 'nix run .#prepare-qwen38' stderr
qwen38_prepare_cmd=./native/strata/prepare-qwen38.sh expect_failure run_serve 'model shard.gguf' missing
grep -F './native/strata/prepare-qwen38.sh' stderr

# Pointing PREPARED_DIR at pack/ itself fails with a parent-directory hint.
expect_failure run_serve 'model shard.gguf' 'prepared data/pack'
grep -F 'is the pack/ directory itself' stderr
grep -F '(prepared data)' stderr

cfg="$work/runtime/inferenix-qwen38-8080.json"

# An existing but incomplete pack directory still warns and proceeds so newer pack layouts are not blocked.
mkdir -p incomplete/pack
run_serve 'model shard.gguf' incomplete > stdout 2> stderr
grep -Fx '/fake/python' stdout
grep -Fx -- '--offline' stdout
jq -e '.args | index("--spec") as $i | $i != null and .[$i + 1] == "4"' "$cfg" >/dev/null
jq -e '.args | index("--mtp") == null' "$cfg" >/dev/null
grep -F 'Serving without MTP' stderr

# CPU vision + extra engine args after --.
run_serve 'model shard.gguf' incomplete --mmproj 'vision data.gguf' --image-max-tokens 512 -- --spec 2 > stdout 2> stderr
[[ $(jq -r '.exe' "$cfg") == /fake/strata ]]
[[ $(jq -r '.vision.exe' "$cfg") == /fake/strata-vision ]]
[[ $(jq -r '.vision.gpu' "$cfg") == false ]]
[[ $(jq -r '.vision.mmproj' "$cfg") == 'vision data.gguf' ]]
[[ $(jq -r '.vision.model' "$cfg") == 'model shard.gguf' ]]
[[ $(jq -r '.vision.max_tokens' "$cfg") == 512 ]]
jq -e '.args | index("model shard.gguf") != null' "$cfg" >/dev/null
jq -e '.args | index("incomplete/pack") != null' "$cfg" >/dev/null
jq -e '.args | index("--vision") != null' "$cfg" >/dev/null
jq -e '.args[-2:] == ["--spec", "2"]' "$cfg" >/dev/null
jq -e '.args | index("--mtp") == null' "$cfg" >/dev/null
grep -F 'Trying the supplied pack anyway' stderr
grep -F 'Serving without MTP' stderr

# Negative test: unreadable mmproj fails clearly.
expect_failure run_serve 'model shard.gguf' 'prepared data' --mmproj nonexistent.gguf
grep -F 'Vision projector (mmproj) is not a readable, nonempty file' stderr

# Default Arm 3b validated settings on a complete pack with MTP.
run_serve 'model shard.gguf' 'prepared data' > stdout 2> stderr
[[ $(jq -r '.model_name' "$cfg") == qwen3.8-flash-next ]]
[[ $(jq -r '.backend' "$cfg") == hip ]]
jq -e '.args | index("prepared data/mtp") != null' "$cfg" >/dev/null
jq -e '.args | index("--kv") as $i | $i != null and .[$i + 1] == "k8v4"' "$cfg" >/dev/null
jq -e '.args | index("--kv-resident") as $i | $i != null and .[$i + 1] == "20480"' "$cfg" >/dev/null
jq -e '.args | index("--ple-io") as $i | $i != null and .[$i + 1] == "direct"' "$cfg" >/dev/null
jq -e '.args | index("--vram-reserve-mib") as $i | $i != null and .[$i + 1] == "5120"' "$cfg" >/dev/null
jq -e '.args | index("--conversation-cache-mib") as $i | $i != null and .[$i + 1] == "512"' "$cfg" >/dev/null
jq -e '.env == { STRATA_NO_ARENA_THP: "1", STRATA_Q6_PACKED: "0", STRATA_SPEC_COST: "1" }' "$cfg" >/dev/null
jq -e 'has("vision") | not' "$cfg" >/dev/null
jq -e 'has("allowed_hosts") | not' "$cfg" >/dev/null
jq -e 'has("images") | not' "$cfg" >/dev/null
[[ ! -s stderr ]]

# Tuning overrides: PLE I/O, KV streaming off (=0), Q6_PACKED=1, SPEC_COST=0, USE_MTP=0, conversation cache off.
INFERENIX_PLE_IO_QWEN38=mmap \
INFERENIX_KV_QWEN38=int8 \
INFERENIX_KV_RESIDENT_QWEN38=0 \
INFERENIX_CONVERSATION_CACHE_MIB_QWEN38=0 \
INFERENIX_Q6_PACKED_QWEN38=1 \
INFERENIX_SPEC_COST_QWEN38=0 \
INFERENIX_USE_MTP_QWEN38=0 \
INFERENIX_SPEC_MIN_P_QWEN38=0.5 \
  run_serve 'model shard.gguf' 'prepared data' > stdout 2> stderr
jq -e '.args | index("--ple-io") as $i | $i != null and .[$i + 1] == "mmap"' "$cfg" >/dev/null
jq -e '.args | index("--kv") as $i | $i != null and .[$i + 1] == "int8"' "$cfg" >/dev/null
jq -e '.args | index("--kv-resident") == null' "$cfg" >/dev/null
jq -e '.args | index("--conversation-cache-mib") == null' "$cfg" >/dev/null
jq -e '.args | index("--mtp") == null' "$cfg" >/dev/null
jq -e '.args | index("--spec-min-p") == null' "$cfg" >/dev/null
jq -e '.env == { STRATA_NO_ARENA_THP: "1", STRATA_Q6_PACKED: "1" }' "$cfg" >/dev/null
[[ ! -s stderr ]]

# SPEC_MIN_P passes through when MTP is enabled.
INFERENIX_SPEC_MIN_P_QWEN38=0.5 run_serve 'model shard.gguf' 'prepared data' > stdout 2> stderr
jq -e '.args | index("--spec-min-p") as $i | $i != null and .[$i + 1] == "0.5"' "$cfg" >/dev/null
[[ ! -s stderr ]]

# Optional model name resolves through INFERENIX_MODEL_NAME_QWEN38 and yields to CLI overrides.
INFERENIX_MODEL_NAME_QWEN38=qwen3.8-fn-iq3s run_serve 'model shard.gguf' 'prepared data' > stdout 2> stderr
[[ $(jq -r '.model_name' "$cfg") == qwen3.8-fn-iq3s ]]
[[ ! -s stderr ]]
INFERENIX_MODEL_NAME_QWEN38=qwen3.8-fn-iq3s run_serve 'model shard.gguf' 'prepared data' --model-name qwen3.8-cli > stdout 2> stderr
[[ $(jq -r '.model_name' "$cfg") == qwen3.8-cli ]]
[[ ! -s stderr ]]
INFERENIX_MODEL_NAME_QWEN38=qwen3.8-fn-iq3s run_serve 'model shard.gguf' 'prepared data' --alias=qwen3.8-alias > stdout 2> stderr
[[ $(jq -r '.model_name' "$cfg") == qwen3.8-alias ]]
[[ ! -s stderr ]]
expect_failure run_serve 'model shard.gguf' 'prepared data' --model-name

# Allowed hosts split on commas and yield to family override and CLI --allowed-hosts.
INFERENIX_ALLOWED_HOSTS=' apc.tailnet.0x04.cc , , armatus.tailnet.0x04.cc ' \
  run_serve 'model shard.gguf' 'prepared data' > stdout 2> stderr
jq -e '.allowed_hosts == ["apc.tailnet.0x04.cc", "armatus.tailnet.0x04.cc"]' "$cfg" >/dev/null
INFERENIX_ALLOWED_HOSTS=apc.tailnet.0x04.cc INFERENIX_ALLOWED_HOSTS_QWEN38=q38.tailnet.0x04.cc \
  run_serve 'model shard.gguf' 'prepared data' > stdout 2> stderr
jq -e '.allowed_hosts == ["q38.tailnet.0x04.cc"]' "$cfg" >/dev/null
run_serve 'model shard.gguf' 'prepared data' --allowed-hosts=cli.example.com > stdout 2> stderr
jq -e '.allowed_hosts == ["cli.example.com"]' "$cfg" >/dev/null
expect_failure run_serve 'model shard.gguf' 'prepared data' --allowed-hosts

# Help and --engine guard work cleanly.
run_serve --help > stdout 2> stderr
grep -F 'SERVER_FLAGS' stdout
grep -F -- '-- ENGINE_FLAGS' stdout
expect_failure run_serve 'model shard.gguf' 'prepared data' --engine custom
grep -F -- '--engine is managed by this runner' stderr

# Optional Qwen-Image-2.1-Turbo generation: sibling auto-discovery, CLI overrides, and negative checks.
mkdir -p 'qwen image'
printf 'dit' > 'qwen image/qwen-image-2.1-turbo-Q6_K.gguf'
printf 'vae' > 'qwen image/qwen_image_2.1_vae_bf16.safetensors'
printf 'llm' > 'qwen image/Qwen3-VL-8B-Instruct-UD-Q4_K_XL.gguf'
INFERENIX_IMAGE_MODEL='qwen image/qwen-image-2.1-turbo-Q6_K.gguf' \
  run_serve 'model shard.gguf' 'prepared data' > stdout 2> stderr
jq -e '
  .images.exe == "/fake/sd-cli"
  and .images.backend == "hip"
  and .images.model_name == "qwen-image-2.1-turbo"
  and .images.quant == "Q6_K"
  and .images.diffusion_model == "qwen image/qwen-image-2.1-turbo-Q6_K.gguf"
  and .images.vae == "qwen image/qwen_image_2.1_vae_bf16.safetensors"
  and .images.llm == "qwen image/Qwen3-VL-8B-Instruct-UD-Q4_K_XL.gguf"
  and .images.args == ["--diffusion-fa", "--offload-to-cpu", "--mmap"]
  and .images.gpu_policy == "auto"
  and .images.reload == "lazy"
' "$cfg" >/dev/null
[[ ! -s stderr ]]
INFERENIX_IMAGE_MODEL='qwen image/qwen-image-2.1-turbo-Q6_K.gguf' \
INFERENIX_IMAGE_OFFLOAD=0 \
INFERENIX_IMAGE_MMAP=0 \
INFERENIX_IMAGE_VAE_TILING=1 \
  run_serve 'model shard.gguf' 'prepared data' > stdout 2> stderr
jq -e '.images.args == ["--diffusion-fa", "--vae-tiling", "--vae-tile-overlap", "0.25"]' "$cfg" >/dev/null
INFERENIX_IMAGE_MODEL='qwen image/qwen-image-2.1-turbo-Q6_K.gguf' \
INFERENIX_IMAGE_VAE_TILING=1 \
  run_serve 'model shard.gguf' 'prepared data' --no-image-vae-tiling --no-image-mmap > stdout 2> stderr
jq -e '.images.args == ["--diffusion-fa", "--offload-to-cpu"]' "$cfg" >/dev/null
status=0
INFERENIX_IMAGE_MODEL='qwen image/qwen-image-2.1-turbo-Q6_K.gguf' \
INFERENIX_IMAGE_MMAP=bogus \
  run_serve 'model shard.gguf' 'prepared data' > stdout 2> stderr || status=$?
[[ $status != 0 ]]
grep -F 'Invalid INFERENIX_IMAGE_MMAP value' stderr
status=0
INFERENIX_IMAGE_MODEL='qwen image/qwen-image-2.1-turbo-Q6_K.gguf' \
INFERENIX_IMAGE_VAE_TILING=bogus \
  run_serve 'model shard.gguf' 'prepared data' > stdout 2> stderr || status=$?
[[ $status != 0 ]]
grep -F 'Invalid INFERENIX_IMAGE_VAE_TILING value' stderr
INFERENIX_IMAGE_MODEL='qwen image/qwen-image-2.1-turbo-Q6_K.gguf' \
INFERENIX_IMAGE_MODEL_QWEN38='' \
  run_serve 'model shard.gguf' 'prepared data' > stdout 2> stderr
jq -e 'has("images") | not' "$cfg" >/dev/null
status=0
FAKE_SD_CLI='' FAKE_SD_HINT='Build images first.' \
INFERENIX_IMAGE_MODEL='qwen image/qwen-image-2.1-turbo-Q6_K.gguf' \
  run_serve 'model shard.gguf' 'prepared data' > stdout 2> stderr || status=$?
[[ $status != 0 ]]
grep -F 'Build images first.' stderr
expect_failure run_serve 'model shard.gguf' 'prepared data' --image-gpu-policy invalid \
  --image-model 'qwen image/qwen-image-2.1-turbo-Q6_K.gguf'

# Optional provenance is advisory, including for a renamed or replaced model.
printf '{"source_shards":[{"name":"model shard.gguf","size":1}]}' > 'prepared data/pack/conversions.json'
run_serve 'model shard.gguf' 'prepared data' > stdout 2> stderr
grep -F 'Shard size differs from the pack record' stderr
printf '{"source_shards":[{"name":"some other model.gguf","size":1}]}' > 'prepared data/pack/conversions.json'
run_serve 'model shard.gguf' 'prepared data' > stdout 2> stderr
grep -F 'Pack was prepared for some other model.gguf' stderr
grep -Fx '/fake/python' stdout

# RAM cap disable (0/none/off) omits --resident-budget-gib; RAM headroom forwards STRATA_RESIDENT_HEADROOM_GIB.
INFERENIX_RAM_CAP_GIB_QWEN38=0 INFERENIX_RAM_HEADROOM_GIB_QWEN38=none \
  run_serve 'model shard.gguf' 'prepared data' > stdout 2> stderr
jq -e '.args | index("--resident-budget-gib") == null' "$cfg" >/dev/null
jq -e '.env.STRATA_RESIDENT_HEADROOM_GIB == "0"' "$cfg" >/dev/null
