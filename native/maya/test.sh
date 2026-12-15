#!/usr/bin/env bash
# Test the native Maya entry points without ROCm, network access, or model weights.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
fixture="$scratch/inferenix test"
mkdir -p "$fixture/native/maya" "$fixture/native/strata/dependency-check" "$scratch/bin" "$scratch/kfd-empty"
cp "$here/../cpu.sh" "$here/../gpu.sh" "$fixture/native/"
cp "$here"/{common,sources,fetch-sources,build,run}.sh "$fixture/native/maya/"
cp -r "$here/../../pkgs" "$here/../../nix" "$here/../../runner" "$fixture/"

make_cpu_topology() {
  local root=$1 cores=$2 smt=${3:-2}
  local c t cpu siblings
  mkdir -p "$root"
  for (( c = 0; c < cores; c++ )); do
    siblings="$c"
    for (( t = 1; t < smt; t++ )); do
      siblings+=",$(( c + t * cores ))"
    done
    for (( t = 0; t < smt; t++ )); do
      cpu=$(( c + t * cores ))
      mkdir -p "$root/cpu$cpu/topology"
      printf '%s\n' "$siblings" > "$root/cpu$cpu/topology/core_cpus_list"
    done
  done
}
make_cpu_topology "$scratch/cpu-8c16t" 8 2
export INFERENIX_CPU_SYSFS_DIR="$scratch/cpu-8c16t"
real_git=$(command -v git)
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file
export REAL_GIT="$real_git" REMOTES="$scratch/remotes" FETCH_CALLS="$scratch/fetch-calls"
export PATH="$scratch/bin:$PATH" CALLS="$scratch/calls" PROBE_FAIL=0 BUILD_FAIL=0 CONFIGURE_FAIL=0
export INFERENIX_KFD_NODES_DIR="$scratch/kfd-empty" ROCM_PATH=
unset INFERENIX_CONFIG INFERENIX_GPU
unset HIP_VISIBLE_DEVICES ROCR_VISIBLE_DEVICES CUDA_VISIBLE_DEVICES GPU_DEVICE_ORDINAL HSA_OVERRIDE_GFX_VERSION

printf '#!%s\n' "$BASH" > "$scratch/bin/cmake"
cat >> "$scratch/bin/cmake" <<'MOCK'
set -eu
if [[ $1 == --version ]]; then echo 'cmake version 3.24.0'; exit 0; fi
printf '%s\n' "$*" >> "$CALLS"
if [[ $* == *dependency-check* && $PROBE_FAIL == 1 ]]; then
  echo 'Strata dependency: missing hipBLAS development package.'
  echo 'Raw CMake diagnostic'
  exit 1
fi
if [[ $1 == --fresh && $* != *dependency-check* && $CONFIGURE_FAIL == 1 ]]; then
  echo 'Raw configure diagnostic'
  exit 8
fi
if [[ $1 == --build && $* != *dependency-check* ]]; then exit "$BUILD_FAIL"; fi
MOCK
printf '#!%s\nexit 0\n' "$BASH" > "$scratch/bin/ninja"
printf '#!%s\n' "$BASH" > "$scratch/bin/git"
cat >> "$scratch/bin/git" <<'MOCK'
set -eu
args=("$@")
for i in "${!args[@]}"; do
  case ${args[i]} in
    https://github.com/alesha-pro/maya-inkling-mini.git) remote=maya ;;
    https://github.com/ggml-org/llama.cpp.git) remote=llama ;;
    https://*) echo "Unexpected fetch URL: ${args[i]}" >&2; exit 1 ;;
    *) continue ;;
  esac
  printf '%s\n' "$remote" >> "$FETCH_CALLS"
  args[i]="file://$REMOTES/$remote"
  if [[ $remote == maya && ${WRONG_FETCH:-0} == 1 ]]; then args[i+1]=HEAD; fi
  break
done
GIT_ALLOW_PROTOCOL=file exec "$REAL_GIT" "${args[@]}"
MOCK
chmod +x "$scratch/bin/"{cmake,ninja,git}
cd -- "$fixture"

run() {
  local expected=$1 actual=0
  shift
  : > "$CALLS"
  : > "$FETCH_CALLS"
  "$@" > "$scratch/output" 2>&1 || actual=$?
  if [[ $actual != "$expected" ]]; then
    cat "$scratch/output" >&2
    printf 'Expected exit %s, got %s: %s\n' "$expected" "$actual" "$*" >&2
    exit 1
  fi
}
says() { grep -Fq -- "$1" "$scratch/output" || { cat "$scratch/output" >&2; return 1; }; }
silent_about() {
  ! grep -F -- "$1" "$scratch/output" || { cat "$scratch/output" >&2; return 1; }
}

# Missing required commands are reported together before CMake runs.
mkdir "$scratch/minimal"
for tool in bash dirname cmake ninja; do ln -s "$(command -v "$tool")" "$scratch/minimal/$tool"; done
run 1 env PATH="$scratch/minimal" native/maya/build.sh
says 'Missing commands on PATH: jq sha256sum'
[[ ! -s $CALLS ]]

# Do not compile or try to download implicitly when sources are absent.
run 1 native/maya/build.sh --gpu gfx1100
says 'Run native/maya/fetch-sources.sh first'
[[ ! -s $CALLS ]]

commit_fixture() {
  git -C "$REMOTES/$1" -c user.name=Fixture -c user.email=fixture@example.invalid \
    -c commit.gpgSign=false commit --quiet -m "$2" || return
  git -C "$REMOTES/$1" rev-parse HEAD
}

mkdir -p "$REMOTES/llama/ggml" "$REMOTES/llama/tools/mtmd" "$REMOTES/maya/serve" "$REMOTES/maya/tools/ik2" "$REMOTES/maya/tools/vision"
for remote in llama maya; do
  git init --quiet --template= --object-format=sha1 "$REMOTES/$remote"
done
printf '# llama\n' > "$REMOTES/llama/ggml/CMakeLists.txt"
git -C "$REMOTES/llama" add -- ggml
llama_pin=$(commit_fixture llama 'Pinned llama.cpp')
printf '# mtmd\n' > "$REMOTES/llama/tools/mtmd/CMakeLists.txt"
git -C "$REMOTES/llama" add -- tools
llama_vision_pin=$(commit_fixture llama 'Pinned llama.cpp vision')
printf '# pinned\n' > "$REMOTES/maya/CMakeLists.txt"
printf '# vision\n' > "$REMOTES/maya/tools/vision/CMakeLists.txt"
printf '# server\n' > "$REMOTES/maya/serve/server.py"
printf '# tokenizer\n' > "$REMOTES/maya/tools/strata_tokenizer.py"
printf '{{ messages }}\n' > "$REMOTES/maya/tools/ik2/chat_template.jinja"
git -C "$REMOTES/maya" add -- CMakeLists.txt serve tools
maya_pin=$(commit_fixture maya 'Pinned Maya PR #25')
printf '# newer\n' > "$REMOTES/maya/CMakeLists.txt"
git -C "$REMOTES/maya" add -- CMakeLists.txt
commit_fixture maya 'Newer Maya' >/dev/null

manifest=pkgs/maya/sources.json
jq --arg maya "$maya_pin" --arg llama "$llama_pin" --arg llama_vision "$llama_vision_pin" \
  '.upstream.rev = $maya | .llama.rev = $llama | .llamaVision.rev = $llama_vision | .patches = ["fixture.patch"]' \
  "$manifest" > "$scratch/maya.json"
cat > pkgs/maya/patches/fixture.patch <<'PATCH'
--- a/CMakeLists.txt
+++ b/CMakeLists.txt
@@ -1 +1 @@
-# pinned
+# patched maya pin
PATCH

# A wrong commit must fail before publishing sources.
cp "$scratch/maya.json" "$manifest"
run 1 env WRONG_FETCH=1 native/maya/fetch-sources.sh
says 'Fetched commit for maya-inkling-mini does not match the pin'
[[ -z $(ls -A native/maya/.work/sources) ]]

# shellcheck source=native/maya/common.sh
source "$fixture/native/maya/common.sh"
# shellcheck source=native/maya/sources.sh
source "$fixture/native/maya/sources.sh"

# Export the pinned tree rather than the remote tip, patch it, and reuse it offline.
run 0 native/maya/fetch-sources.sh
[[ $(cat "$FETCH_CALLS") == $'maya\nllama\nllama' ]]
native_source_paths
grep -Fxq '# patched maya pin' "$maya_src/CMakeLists.txt"
grep -Fxq '# llama' "$llama_src/ggml/CMakeLists.txt"
grep -Fxq '# mtmd' "$llama_vision_src/tools/mtmd/CMakeLists.txt"
[[ ! -e $maya_src/.git && ! -e $llama_src/.git && ! -e $llama_vision_src/.git ]]
run 0 native/maya/fetch-sources.sh
[[ ! -s $FETCH_CALLS ]]

build=native/maya/.work/build/gfx1100/maya
run 0 native/maya/build.sh --gpu gfx1100 --jobs 2
says 'Building maya-ik2 for gfx1100 with up to 2 parallel jobs'
silent_about 'inferenix: warning:'
grep -Fq -- '-DFETCHCONTENT_FULLY_DISCONNECTED=ON' "$CALLS"
grep -Fq -- '-DSTRATA_HIP_IK2_SPIKE=ON' "$CALLS"
grep -Fq -- '-DSTRATA_PREFILL_MMQ=ON' "$CALLS"
grep -Fq -- "-DSTRATA_GGML_DIR=$llama_src" "$CALLS"
grep -Fq -- '--parallel 2 --target maya-ik2' "$CALLS"
grep -Fq -- "-DLLAMA_DIR=$llama_vision_src" "$CALLS"
grep -Fq -- '-DSTRATA_VISION_CUDA=OFF' "$CALLS"
grep -Fq -- '-DSTRATA_VISION_HIP=OFF' "$CALLS"
grep -Fq -- '--parallel 2 --target maya-vision' "$CALLS"
[[ -e $build/ready ]]
grep -Fxq "$maya_src" "$build/ready"

# A failed probe is advisory, and rebuilding cleans stale files from the build directory first.
touch "$build/stale-artifact"
export PROBE_FAIL=1
run 0 native/maya/build.sh --gpu gfx1100
[[ ! -e $build/stale-artifact ]]
says 'Trying the build anyway.'
says 'missing hipBLAS development package'
silent_about 'Raw CMake diagnostic'
grep -Fq 'Raw CMake diagnostic' "$build/dependencies.log"
[[ -e $build/ready ]]

# Configure or build failure clears ready.
export PROBE_FAIL=0 CONFIGURE_FAIL=1
run 8 native/maya/build.sh --gpu gfx1100
says 'configure-maya.log'
silent_about 'Raw configure diagnostic'
[[ ! -e $build/ready ]]

export CONFIGURE_FAIL=0
run 0 native/maya/build.sh --gpu gfx1100
export BUILD_FAIL=7
run 7 native/maya/build.sh --gpu gfx1100
[[ ! -e $build/ready ]]

# GPU auto-detection tests.
make_kfd_node() {
  local root=$1 id=$2 simds=$3 gfx_ver=$4 vram=${5:-0}
  mkdir -p "$root/$id"
  printf 'simd_count %s\ngfx_target_version %s\n' "$simds" "$gfx_ver" > "$root/$id/properties"
  if (( vram > 0 )); then
    mkdir -p "$root/$id/mem_banks/0"
    printf 'heap_type 1\nsize_in_bytes %s\n' "$vram" > "$root/$id/mem_banks/0/properties"
  fi
}

export BUILD_FAIL=0
# No GPU detected fails early instead of defaulting to gfx1100.
run 1 native/maya/build.sh
says 'Could not detect an AMD GPU. Pass --gpu TARGET'
[[ ! -s $CALLS ]]

# Hybrid iGPU + dGPU picks the discrete GPU automatically.
kfd_hybrid="$scratch/kfd-hybrid"
make_kfd_node "$kfd_hybrid" 0 0 0
make_kfd_node "$kfd_hybrid" 1 4 100306 536870912
make_kfd_node "$kfd_hybrid" 2 128 120001 17179869184
run 0 env INFERENIX_KFD_NODES_DIR="$kfd_hybrid" native/maya/build.sh --jobs=2
says 'Auto-detected primary AMD GPU: gfx1201'
says 'Building maya-ik2 for gfx1201 with up to 2 parallel jobs'
[[ -e native/maya/.work/build/gfx1201/maya/ready ]]

# Wave64 CDNA GPU (gfx942) is supported by Maya auto-detection.
kfd_mi300="$scratch/kfd-mi300"
make_kfd_node "$kfd_mi300" 0 0 0
make_kfd_node "$kfd_mi300" 1 304 90402 206158430208
run 0 env INFERENIX_KFD_NODES_DIR="$kfd_mi300" native/maya/build.sh
says 'Auto-detected primary AMD GPU: gfx942'
says 'Building maya-ik2 for gfx942 with up to 7 parallel jobs'
[[ -e native/maya/.work/build/gfx942/maya/ready ]]
run 0 native/maya/build.sh --help
says 'default: physical cores - 1, currently 7'
make_cpu_topology "$scratch/cpu-1c2t" 1 2
run 0 env INFERENIX_CPU_SYSFS_DIR="$scratch/cpu-1c2t" INFERENIX_KFD_NODES_DIR="$kfd_mi300" native/maya/build.sh
says 'Building maya-ik2 for gfx942 with up to 1 parallel jobs'

# Unsupported GPU fails clearly before CMake runs.
kfd_polaris="$scratch/kfd-polaris"
make_kfd_node "$kfd_polaris" 0 0 0
make_kfd_node "$kfd_polaris" 1 36 80003 8589934592
run 1 env INFERENIX_KFD_NODES_DIR="$kfd_polaris" native/maya/build.sh
says "Detected primary AMD GPU 'gfx803', which is not supported by maya."
[[ ! -s $CALLS ]]

# run.sh --help works with no GPU; missing build reports existing builds; --model works without inferenix.toml.
run 0 native/maya/run.sh --help
says 'Usage: native/maya/run.sh'
says 'SERVER_FLAGS'
says '-- ENGINE_FLAGS'
run 2 native/maya/run.sh --engine options
says '--engine is managed by this runner'
printf gguf > 'maya-test.gguf'
run 1 native/maya/run.sh --model 'maya-test.gguf' --gpu=gfx1101
says 'No completed Maya build for gfx1101. Run native/maya/build.sh --gpu gfx1101 (existing builds: gfx1201 gfx942).'
echo 'PASS: native Maya pinned fetch, GPU auto-detection, patch, build preflight, and runner wiring'
