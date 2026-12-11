# shellcheck shell=bash
set -euo pipefail

launcher_common=$1
qwen4_inputs=$2
qwen4_prepare=$3
qwen4_serve=$4

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/models" "$tmp/prepared/pack/tokenizer" "$tmp/prepared/mtp" "$tmp/runtime"
printf 'shard1' > "$tmp/models/Qwen4-35B-A3B-UD-Q6_K_XL-00001-of-00002.gguf"
printf 'shard2' > "$tmp/models/Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf"
printf 'mmproj' > "$tmp/models/mmproj-BF16.gguf"
printf 'trunk' > "$tmp/prepared/trunk40.gguf"
for f in dense.bin index.txt native_experts.txt expert-profile.bin tokenizer/vocab.json; do
  printf 'ok' > "$tmp/prepared/pack/$f"
done
for f in dense.bin dense.txt experts.bin experts.txt; do
  printf 'ok' > "$tmp/prepared/mtp/$f"
done

cat > "$tmp/base.env" <<EOF
INFERENIX_HOST_QWEN4=0.0.0.0
INFERENIX_PORT_QWEN4=8081
INFERENIX_MODEL_QWEN4=$tmp/models/Qwen4-35B-A3B-UD-Q6_K_XL-00001-of-00002.gguf
INFERENIX_PREPARED_DIR_QWEN4=$tmp/prepared
INFERENIX_MMPROJ_QWEN4=$tmp/models/mmproj-BF16.gguf
INFERENIX_VISION_THREADS_QWEN4=4
INFERENIX_CTX_QWEN4=180224
INFERENIX_KV_QWEN4=int8
INFERENIX_PLE_IO_QWEN4=direct
INFERENIX_VRAM_RESERVE_MIB_QWEN4=1024
EOF

run_serve() {
  local env_file=$1
  shift
  RUNTIME_DIRECTORY=$tmp/runtime bash -c '
    set -euo pipefail
    source "$1"
    source "$2"
    serve_script=$3
    qwen4_engine=/fake/strata
    qwen4_vision=/fake/strata-vision
    qwen4_python=/fake/python
    qwen4_run() { printf "%s\n" "$@"; }
    shift 3
    source "$serve_script"
  ' _ "$launcher_common" "$qwen4_inputs" "$qwen4_serve" --env-file "$env_file" "$@"
}

out=$(run_serve "$tmp/base.env")
grep -Fx '/fake/python' <<< "$out" >/dev/null
grep -Fx -- '--offline' <<< "$out" >/dev/null
grep -Fx '0.0.0.0' <<< "$out" >/dev/null
grep -Fx '8081' <<< "$out" >/dev/null
cfg=$tmp/runtime/inferenix-qwen4-8081.json
[[ $(jq -r '.exe' "$cfg") == /fake/strata ]]
[[ $(jq -r '.model_name' "$cfg") == qwen4-35b-a3b ]]
[[ $(jq -r '.vision.exe' "$cfg") == /fake/strata-vision ]]
[[ $(jq -r '.vision.gpu' "$cfg") == false ]]
[[ $(jq -r '.vision.threads' "$cfg") == 4 ]]
[[ $(jq -r '.vision.mmproj' "$cfg") == "$tmp/models/mmproj-BF16.gguf" ]]
jq -e '.args | index("--vision") != null' "$cfg" >/dev/null
jq -e '.args | index("--mtp") == null' "$cfg" >/dev/null
jq -e --arg ple "$tmp/models/Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf" '.args | index($ple) != null' "$cfg" >/dev/null
jq -e '.args | index("--spec") != null' "$cfg" >/dev/null
jq -e '.args | index("--spec-min-p") == null' "$cfg" >/dev/null
jq -e '.args | index("int8") != null' "$cfg" >/dev/null
jq -e '.env == { STRATA_NO_ARENA_THP: "1" }' "$cfg" >/dev/null
jq -e 'has("allowed_hosts") | not' "$cfg" >/dev/null

# Shared INFERENIX_ALLOWED_HOSTS splits on commas and trims whitespace
cp "$tmp/base.env" "$tmp/allowed-shared.env"
echo 'INFERENIX_ALLOWED_HOSTS=" armatus.tailnet.0x04.cc , , apc.tailnet.0x04.cc "' >> "$tmp/allowed-shared.env"
run_serve "$tmp/allowed-shared.env" >/dev/null
jq -e '.allowed_hosts == ["armatus.tailnet.0x04.cc", "apc.tailnet.0x04.cc"]' "$cfg" >/dev/null

# Family override wins over shared INFERENIX_ALLOWED_HOSTS
cp "$tmp/allowed-shared.env" "$tmp/allowed-family.env"
echo 'INFERENIX_ALLOWED_HOSTS_QWEN4=qwen4.tailnet.0x04.cc' >> "$tmp/allowed-family.env"
run_serve "$tmp/allowed-family.env" >/dev/null
jq -e '.allowed_hosts == ["qwen4.tailnet.0x04.cc"]' "$cfg" >/dev/null

# Explicit empty family override clears shared INFERENIX_ALLOWED_HOSTS
cp "$tmp/allowed-shared.env" "$tmp/allowed-clear.env"
echo 'INFERENIX_ALLOWED_HOSTS_QWEN4=' >> "$tmp/allowed-clear.env"
run_serve "$tmp/allowed-clear.env" >/dev/null
jq -e 'has("allowed_hosts") | not' "$cfg" >/dev/null

# CLI --allowed-hosts overrides env file
run_serve "$tmp/allowed-family.env" --allowed-hosts "cli1.example.com, cli2.example.com" >/dev/null
jq -e '.allowed_hosts == ["cli1.example.com", "cli2.example.com"]' "$cfg" >/dev/null
run_serve "$tmp/allowed-family.env" --allowed-hosts=cli3.example.com >/dev/null
jq -e '.allowed_hosts == ["cli3.example.com"]' "$cfg" >/dev/null

# Negative test: --engine is rejected before --
if run_serve "$tmp/base.env" --engine custom 2>/dev/null; then
  echo 'serve should have failed when --engine is passed before --' >&2
  exit 1
fi
help_out=$(run_serve "$tmp/base.env" --help)
grep -Fq -- 'SERVER_FLAGS' <<< "$help_out"
grep -Fq -- '-- ENGINE_FLAGS' <<< "$help_out"

# Negative test: --allowed-hosts without a value fails clearly
if run_serve "$tmp/base.env" --allowed-hosts 2>/dev/null; then
  echo 'serve should have failed when --allowed-hosts has no value' >&2
  exit 1
fi

# Model name resolves from env and yields to CLI --model-name
cp "$tmp/base.env" "$tmp/model-name.env"
echo 'INFERENIX_MODEL_NAME_QWEN4=qwen4-35b-a3b-q6kxl' >> "$tmp/model-name.env"
run_serve "$tmp/model-name.env" >/dev/null
[[ $(jq -r '.model_name' "$cfg") == qwen4-35b-a3b-q6kxl ]]
run_serve "$tmp/model-name.env" --model-name qwen4-cli >/dev/null
[[ $(jq -r '.model_name' "$cfg") == qwen4-cli ]]
run_serve "$tmp/model-name.env" --model-name=qwen4-eq >/dev/null
[[ $(jq -r '.model_name' "$cfg") == qwen4-eq ]]
if run_serve "$tmp/base.env" --model-name 2>/dev/null; then
  echo 'serve should have failed when --model-name has no value' >&2
  exit 1
fi
if run_serve "$tmp/base.env" --model-name= 2>/dev/null; then
  echo 'serve should have failed when --model-name= is empty' >&2
  exit 1
fi

# Inherited STRATA_ALLOWED_HOSTS is not clobbered when INFERENIX_ALLOWED_HOSTS* is unset
preserved=$(
  STRATA_ALLOWED_HOSTS=external.tailnet.0x04.cc RUNTIME_DIRECTORY=$tmp/runtime bash -c '
    set -euo pipefail
    source "$1"
    source "$2"
    serve_script=$3
    qwen4_engine=/fake/strata
    qwen4_vision=/fake/strata-vision
    qwen4_python=/fake/python
    qwen4_run() { printf "%s\n" "$STRATA_ALLOWED_HOSTS"; }
    shift 3
    source "$serve_script"
  ' _ "$launcher_common" "$qwen4_inputs" "$qwen4_serve" --env-file "$tmp/base.env"
)
[[ $preserved == external.tailnet.0x04.cc ]]

# Enabling USE_MTP includes --mtp, optional --spec-min-p, and optional STRATA_SPEC_COST
cp "$tmp/base.env" "$tmp/mtp.env"
cat >> "$tmp/mtp.env" <<'EOF'
INFERENIX_USE_MTP_QWEN4=1
INFERENIX_SPEC_MIN_P_QWEN4=0.5
INFERENIX_SPEC_COST_QWEN4=1
EOF
run_serve "$tmp/mtp.env" >/dev/null
jq -e --arg mtp "$tmp/prepared/mtp" '.args | index("--mtp") != null and index($mtp) != null' "$cfg" >/dev/null
jq -e '.args | index("--spec-min-p") as $i | $i != null and .[$i + 1] == "0.5"' "$cfg" >/dev/null
jq -e '.env == { STRATA_NO_ARENA_THP: "1", STRATA_SPEC_COST: "1" }' "$cfg" >/dev/null

# With USE_MTP=0, --spec-min-p is omitted; SPEC_COST=0 leaves STRATA_SPEC_COST unset
cp "$tmp/base.env" "$tmp/nomtp-spec.env"
cat >> "$tmp/nomtp-spec.env" <<'EOF'
INFERENIX_USE_MTP_QWEN4=0
INFERENIX_SPEC_MIN_P_QWEN4=0.5
INFERENIX_SPEC_COST_QWEN4=0
EOF
run_serve "$tmp/nomtp-spec.env" >/dev/null
jq -e '.args | index("--mtp") == null' "$cfg" >/dev/null
jq -e '.args | index("--spec-min-p") == null' "$cfg" >/dev/null
jq -e '.env == { STRATA_NO_ARENA_THP: "1" }' "$cfg" >/dev/null

# Negative test: qwen4_check_pack mtp rejects a pack missing experts.txt
mkdir -p "$tmp/bad-mtp"
for f in dense.bin dense.txt experts.bin; do
  printf 'ok' > "$tmp/bad-mtp/$f"
done
if bash -c 'set -euo pipefail; source "$1"; qwen4_check_pack mtp "$2"' _ "$qwen4_inputs" "$tmp/bad-mtp" 2>/dev/null; then
  echo 'qwen4_check_pack mtp should have failed when experts.txt is missing' >&2
  exit 1
fi

# Omitting mmproj drops vision section and --vision
grep -v '^INFERENIX_MMPROJ_QWEN4=' "$tmp/base.env" > "$tmp/novision.env"
run_serve "$tmp/novision.env" >/dev/null
jq -e 'has("vision") | not' "$cfg" >/dev/null
jq -e '.args | index("--vision") == null' "$cfg" >/dev/null

# Explicit INFERENIX_PLE_MODEL_QWEN4 works for standalone n-gram tables (e.g. Swift/ISTA GSQ-RCO)
printf 'solo' > "$tmp/models/custom.gguf"
printf 'ngram' > "$tmp/models/Qwen4-35B-A3B-ngram-BF16.gguf"
sed "s|Qwen4-35B-A3B-UD-Q6_K_XL-00001-of-00002.gguf|custom.gguf|" "$tmp/novision.env" > "$tmp/nople.env"
cp "$tmp/nople.env" "$tmp/explicit-ple.env"
echo "INFERENIX_PLE_MODEL_QWEN4=$tmp/models/Qwen4-35B-A3B-ngram-BF16.gguf" >> "$tmp/explicit-ple.env"
run_serve "$tmp/explicit-ple.env" >/dev/null
jq -e --arg ple "$tmp/models/Qwen4-35B-A3B-ngram-BF16.gguf" '.args | index("--ple-gguf") as $i | $i != null and .[$i + 1] == $ple' "$cfg" >/dev/null

# Negative test: missing shard 2 fails clearly
if run_serve "$tmp/nople.env" 2>/dev/null; then
  echo 'serve should have failed when PLE shard 2 could not be derived' >&2
  exit 1
fi

# Negative test: missing prepared trunk fails clearly
rm -f "$tmp/prepared/trunk40.gguf"
if run_serve "$tmp/base.env" 2>/dev/null; then
  echo 'serve should have failed when trunk40.gguf is missing' >&2
  exit 1
fi

# Prepare script: verify help and staging with stub python
{
  printf '#!%s\n' "$(command -v bash)"
  cat <<'EOF'
set -euo pipefail
script=$1
shift
if [[ -n ${FAKE_PYTHON_LOG:-} ]]; then
  printf '%s' "$(basename "$script")" >> "$FAKE_PYTHON_LOG"
  for a in "$@"; do printf ' %s' "$a" >> "$FAKE_PYTHON_LOG"; done
  printf '\n' >> "$FAKE_PYTHON_LOG"
fi
out=""
while (( $# )); do
  if [[ $1 == --out ]]; then out=$2; shift 2; else shift; fi
done
case $(basename "$script") in
  qwen4_split_gguf.py)
    printf 'trunk' > "$out"
    ;;
  iq_pack.py)
    mkdir -p "$out/tokenizer"
    printf 'ok' > "$out/dense.bin"
    printf 'ok' > "$out/index.txt"
    printf 'ok' > "$out/native_experts.txt"
    printf 'ok' > "$out/tokenizer/vocab.json"
    ;;
  make_profile.py)
    printf 'ok' > "$out"
    ;;
  qwen4_mtp_rt.py)
    mkdir -p "$out"
    printf 'ok' > "$out/dense.bin"
    printf 'ok' > "$out/dense.txt"
    printf 'ok' > "$out/experts.bin"
    printf 'ok' > "$out/experts.txt"
    ;;
esac
EOF
} > "$tmp/fake-python"
chmod +x "$tmp/fake-python"

mkdir -p "$tmp/data"
printf 'vocab' > "$tmp/data/draft_vocab.bin"

run_prepare() {
  local log=$1
  shift
  FAKE_PYTHON_LOG=$log bash -c '
    set -euo pipefail
    source "$1"
    source "$2"
    prep_script=$3
    qwen4_python=$4
    qwen4_tools=/fake/tools
    qwen4_data=$5
    shift 5
    source "$prep_script"
  ' _ "$launcher_common" "$qwen4_inputs" "$qwen4_prepare" "$tmp/fake-python" "$tmp/data" "$@"
}

mkdir -p "$tmp/prep-out"
run_prepare "$tmp/prep-nomtp.log" \
  "$tmp/models/Qwen4-35B-A3B-UD-Q6_K_XL-00001-of-00002.gguf" "$tmp/prep-out" >/dev/null
[[ -s $tmp/prep-out/trunk40.gguf ]]
[[ -s $tmp/prep-out/pack/expert-profile.bin ]]
[[ ! -e $tmp/prep-out/mtp ]]

# Prepare with in-file GGUF MTP (shard 1 itself) uses --gguf --experts native and copies draft_vocab.bin
mkdir -p "$tmp/prep-gguf-mtp"
run_prepare "$tmp/prep-gguf-mtp.log" \
  "$tmp/models/Qwen4-35B-A3B-UD-Q6_K_XL-00001-of-00002.gguf" \
  "$tmp/prep-gguf-mtp" \
  "$tmp/models/Qwen4-35B-A3B-UD-Q6_K_XL-00001-of-00002.gguf" >/dev/null
[[ -s $tmp/prep-gguf-mtp/mtp/experts.txt ]]
[[ -s $tmp/prep-gguf-mtp/mtp/draft_vocab.bin ]]
grep -Eq "^qwen4_mtp_rt\\.py --gguf $tmp/models/Qwen4-35B-A3B-UD-Q6_K_XL-00001-of-00002\\.gguf --out .+ --experts native$" "$tmp/prep-gguf-mtp.log"

# Prepare with safetensors MTP uses --safetensors --experts q8_0 and copies draft_vocab.bin
printf 'sf' > "$tmp/models/mtp-head.safetensors"
mkdir -p "$tmp/prep-sf-mtp"
run_prepare "$tmp/prep-sf-mtp.log" \
  "$tmp/models/Qwen4-35B-A3B-UD-Q6_K_XL-00001-of-00002.gguf" \
  "$tmp/prep-sf-mtp" \
  "$tmp/models/mtp-head.safetensors" >/dev/null
[[ -s $tmp/prep-sf-mtp/mtp/experts.txt ]]
[[ -s $tmp/prep-sf-mtp/mtp/draft_vocab.bin ]]
grep -Eq "^qwen4_mtp_rt\\.py --safetensors $tmp/models/mtp-head\\.safetensors --out .+ --experts q8_0$" "$tmp/prep-sf-mtp.log"

echo 'qwen4-test: all checks passed'
