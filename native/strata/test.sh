#!/usr/bin/env bash
# Test the native entry points without ROCm, network access, or model weights.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
fixture="$scratch/inferenix test"
mkdir -p "$fixture/native/strata" "$scratch/bin" "$scratch/kfd-empty" "$scratch/cpu-empty"
cp "$here/../cpu.sh" "$here/../gpu.sh" "$fixture/native/"
cp "$here"/{common,sources,fetch-sources,build,prepare-qwen4,prepare-qwen38,run}.sh "$fixture/native/strata/"
cp -r "$here/../../pkgs" "$here/../../nix" "$here/../../runner" "$fixture/"

make_cpu_topology() {
  local root=$1 cores=$2 smt=${3:-2} offline_cores=${4:-0}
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
      if (( c >= cores - offline_cores )); then
        printf '0\n' > "$root/cpu$cpu/online"
      else
        printf '1\n' > "$root/cpu$cpu/online"
      fi
    done
  done
}
make_cpu_topology "$scratch/cpu-8c16t" 8 2
export INFERENIX_CPU_SYSFS_DIR="$scratch/cpu-8c16t"
real_git=$(command -v git)
real_python=$(command -v python3)
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file
export REAL_GIT="$real_git" REMOTES="$scratch/remotes" FETCH_CALLS="$scratch/fetch-calls"
export PATH="$scratch/bin:$PATH" CALLS="$scratch/calls" PROBE_FAIL=0 BUILD_FAIL=0 CONFIGURE_FAIL=0
cat > "$scratch/bin/python3" <<MOCK
#!$BASH
if [[ \${1:-} == -c && \${2:-} == 'import numpy, jinja2, regex, yaml, tqdm, requests, PIL, psutil, zstandard' ]]; then exit 0; fi
exec "$real_python" "\$@"
MOCK
chmod +x "$scratch/bin/python3"
export INFERENIX_KFD_NODES_DIR="$scratch/kfd-empty" ROCM_PATH=
unset INFERENIX_CONFIG INFERENIX_NATIVE_HIPCC INFERENIX_GPU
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
if [[ $1 == --build && $* != *dependency-check* ]]; then
  if [[ $BUILD_FAIL == 0 && $* == *--target\ strata-inkling* ]]; then
    mkdir -p "$2"
    printf '#!%s\necho strata-inkling 0.1.67\n' "$BASH" > "$2/strata-inkling"
    chmod +x "$2/strata-inkling"
  elif [[ $BUILD_FAIL == 0 && $* == *--target\ sd-cli* ]]; then
    mkdir -p "$2/bin"
    printf '#!%s\necho sd-cli help\n' "$BASH" > "$2/bin/sd-cli"
    printf '#!%s\necho sd-server help\n' "$BASH" > "$2/bin/sd-server"
    chmod +x "$2/bin/sd-cli" "$2/bin/sd-server"
  fi
  exit "$BUILD_FAIL"
fi
MOCK
printf '#!%s\nexit 0\n' "$BASH" > "$scratch/bin/ninja"
printf '#!%s\n' "$BASH" > "$scratch/bin/git"
cat >> "$scratch/bin/git" <<'MOCK'
set -eu
args=("$@")
for i in "${!args[@]}"; do
  case ${args[i]} in
    https://github.com/robertkarl/UnbiasedStrata.git) remote=upstream ;;
    https://github.com/robertkarl/llama.cpp.git) remote=llama ;;
    https://github.com/Niko1221/Strata.git) remote=strata ;;
    https://github.com/leejet/stable-diffusion.cpp.git) remote=sd ;;
    https://github.com/leejet/ggml.git) remote=sd_ggml ;;
    https://*) echo "Unexpected fetch URL: ${args[i]}" >&2; exit 1 ;;
    *) continue ;;
  esac
  printf '%s\n' "$remote" >> "$FETCH_CALLS"
  args[i]="file://$REMOTES/$remote"
  if [[ ($remote == upstream || $remote == sd || $remote == strata) && ${WRONG_FETCH:-0} == 1 ]]; then
    args[i+1]=HEAD
  fi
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
run 1 env PATH="$scratch/minimal" native/strata/build.sh qwen38
says 'Missing commands on PATH: jq sha256sum'
[[ ! -s $CALLS ]]

# Do not compile or try to download implicitly when sources are absent.
run 1 native/strata/build.sh qwen4 --gpu gfx1201
says 'Run native/strata/fetch-sources.sh qwen4 first'
[[ ! -s $CALLS ]]
run 1 native/strata/build.sh images --gpu gfx1201
says 'Run native/strata/fetch-sources.sh images first'
[[ ! -s $CALLS ]]

commit_fixture() {
  git -C "$REMOTES/$1" -c user.name=Fixture -c user.email=fixture@example.invalid \
    -c commit.gpgSign=false commit --quiet -m "$2" || return
  git -C "$REMOTES/$1" rev-parse HEAD
}

mkdir -p "$REMOTES/llama/ggml" "$REMOTES/upstream" \
  "$REMOTES/strata/engine/src/inkling2" "$REMOTES/strata/terminal/tools/vision" "$REMOTES/strata/terminal/serve" \
  "$REMOTES/sd_ggml" "$REMOTES/sd"
for remote in llama upstream strata sd sd_ggml; do
  git init --quiet --template= --object-format=sha1 "$REMOTES/$remote"
done
printf '# llama\n' > "$REMOTES/llama/ggml/CMakeLists.txt"
git -C "$REMOTES/llama" add -- ggml
llama_pin=$(commit_fixture llama 'Pinned llama.cpp')
printf '# pinned\n' > "$REMOTES/upstream/CMakeLists.txt"
git -C "$REMOTES/upstream" add -- CMakeLists.txt
git -C "$REMOTES/upstream" update-index --add --cacheinfo "160000,$llama_pin,third_party/llama.cpp"
upstream_pin=$(commit_fixture upstream 'Pinned upstream')
printf '# newer\n' > "$REMOTES/upstream/CMakeLists.txt"
git -C "$REMOTES/upstream" add -- CMakeLists.txt
commit_fixture upstream 'Newer upstream' >/dev/null

# Two commits on Niko Strata remote: inkling (older) and v2 (newer)
printf '# inkling\n' > "$REMOTES/strata/engine/src/inkling2/CMakeLists.txt"
git -C "$REMOTES/strata" add -- engine
inkling_pin=$(commit_fixture strata 'Pinned Inkling')
printf '# strata-v2 engine\n' > "$REMOTES/strata/engine/CMakeLists.txt"
printf '# strata-v2 vision\n' > "$REMOTES/strata/terminal/tools/vision/CMakeLists.txt"
printf '# server\n' > "$REMOTES/strata/terminal/serve/server.py"
git -C "$REMOTES/strata" add -- engine terminal
strata_v2_pin=$(commit_fixture strata 'Pinned Strata v2')
printf '# newer strata\n' > "$REMOTES/strata/engine/CMakeLists.txt"
git -C "$REMOTES/strata" add -- engine
commit_fixture strata 'Newer Strata' >/dev/null

# stable-diffusion.cpp + ggml submodule
printf '# sd ggml\n' > "$REMOTES/sd_ggml/CMakeLists.txt"
git -C "$REMOTES/sd_ggml" add -- CMakeLists.txt
sd_ggml_pin=$(commit_fixture sd_ggml 'Pinned sd ggml')
printf '# sd-cpp\n' > "$REMOTES/sd/CMakeLists.txt"
git -C "$REMOTES/sd" add -- CMakeLists.txt
git -C "$REMOTES/sd" update-index --add --cacheinfo "160000,$sd_ggml_pin,ggml"
sd_pin=$(commit_fixture sd 'Pinned sd-cpp')
printf '# newer sd\n' > "$REMOTES/sd/CMakeLists.txt"
git -C "$REMOTES/sd" add -- CMakeLists.txt
commit_fixture sd 'Newer sd-cpp' >/dev/null

manifest=pkgs/strata-unbiased/sources.json
jq --arg upstream "$upstream_pin" --arg llama "$llama_pin" \
  '.upstream.rev = $upstream | .llama.rev = $llama | .patches = ["fixture.patch"]' \
  "$manifest" > "$scratch/strata.json"
cp "$scratch/strata.json" "$manifest"

jq --arg inkling "$inkling_pin" '.rev = $inkling | .patches = ["fixture.patch"]' \
  pkgs/strata/source.json > "$scratch/inkling.json"
mv "$scratch/inkling.json" pkgs/strata/source.json

jq --arg v2 "$strata_v2_pin" '.rev = $v2 | .patches = ["fixture.patch"]' \
  pkgs/strata/q4lite-source.json > "$scratch/q4lite.json"
mv "$scratch/q4lite.json" pkgs/strata/q4lite-source.json

sd_manifest=pkgs/stable-diffusion-cpp/sources.json
jq --arg sd "$sd_pin" --arg ggml "$sd_ggml_pin" \
  '.upstream.rev = $sd | .ggml.rev = $ggml | .patches = ["fixture.patch"]' \
  "$sd_manifest" > "$scratch/sd.json"
cp "$scratch/sd.json" "$sd_manifest"

mkdir -p pkgs/stable-diffusion-cpp/patches
cat > pkgs/stable-diffusion-cpp/patches/fixture.patch <<'PATCH'
--- a/CMakeLists.txt
+++ b/CMakeLists.txt
@@ -1 +1 @@
-# sd-cpp
+# sd-cpp patched
PATCH

cat > pkgs/strata-unbiased/patches/fixture.patch <<'PATCH'
--- a/CMakeLists.txt
+++ b/CMakeLists.txt
@@ -1 +1 @@
-# pinned
+# patched pin
PATCH
cat > pkgs/strata/patches/fixture.patch <<'PATCH'
--- a/engine/src/inkling2/CMakeLists.txt
+++ b/engine/src/inkling2/CMakeLists.txt
@@ -1 +1 @@
-# inkling
+# patched inkling
PATCH

# A different commit or a mismatched gitlink must fail before publishing sources.
run 1 env WRONG_FETCH=1 native/strata/fetch-sources.sh qwen4
says 'Fetched commit for Strata does not match the pin'
[[ -z $(ls -A native/strata/.work/sources) ]]

run 1 env WRONG_FETCH=1 native/strata/fetch-sources.sh images
says 'Fetched commit for stable-diffusion.cpp does not match the pin'
[[ -z $(ls -A native/strata/.work/sources) ]]

jq --arg wrong "$sd_pin" '.ggml.rev = $wrong' "$scratch/sd.json" > "$sd_manifest"
run 1 native/strata/fetch-sources.sh images
says 'ggml gitlink does not match the pin'
[[ -z $(ls -A native/strata/.work/sources) ]]
cp "$scratch/sd.json" "$sd_manifest"

jq --arg wrong "$upstream_pin" '.llama.rev = $wrong' "$scratch/strata.json" > "$manifest"
run 1 native/strata/fetch-sources.sh inkling2mini
says 'third_party/llama.cpp gitlink does not match the pin'
[[ -z $(ls -A native/strata/.work/sources) ]]
cp "$scratch/strata.json" "$manifest"

# shellcheck source=native/strata/common.sh
source "$fixture/native/strata/common.sh"
# shellcheck source=native/strata/sources.sh
source "$fixture/native/strata/sources.sh"

# Fetch Strata v2 (shared by qwen4 and qwen38), export pinned commit, and reuse offline.
run 0 native/strata/fetch-sources.sh qwen4
[[ $(cat "$FETCH_CALLS") == strata ]]
native_source_paths qwen4
grep -Fxq '# strata-v2 engine' "$strata_v2_src/engine/CMakeLists.txt"
[[ ! -e $strata_v2_src/.git ]]
run 0 native/strata/fetch-sources.sh qwen38
[[ ! -s $FETCH_CALLS ]]

# Fetch images (stable-diffusion.cpp + ggml) and reuse offline.
run 0 native/strata/fetch-sources.sh images
[[ $(cat "$FETCH_CALLS") == $'sd\nsd_ggml' ]]
native_source_paths images
grep -Fxq '# sd-cpp patched' "$sd_src/CMakeLists.txt"
grep -Fxq '# sd ggml' "$sd_src/ggml/CMakeLists.txt"
[[ ! -e $sd_src/.git && ! -e $sd_src/ggml/.git ]]
run 0 native/strata/fetch-sources.sh images
[[ ! -s $FETCH_CALLS ]]

# Build qwen38 (flash_next + strata-vision), qwen4 (q4_lite + strata-vision), and images (sd-cli).
build=native/strata/.work/build/gfx1201/qwen38
run 0 native/strata/build.sh qwen38 --gpu gfx1201 --jobs 2
says 'Building qwen38 for gfx1201 with up to 2 parallel jobs'
silent_about 'inferenix: warning:'
grep -Fq -- '-DFETCHCONTENT_FULLY_DISCONNECTED=ON' "$CALLS"
grep -Fq -- '-DSTRATA_GEOMETRY=flash_next' "$CALLS"
grep -Fq -- "/$build/dependency-check --parallel 2" "$CALLS"
grep -Fq -- '--parallel 2 --target strata' "$CALLS"
grep -Fq -- '--parallel 2 --target strata-vision' "$CALLS"
[[ -e $build/ready ]]

run 0 native/strata/build.sh qwen4 --gpu gfx1201 --jobs 2
says 'Building qwen4 for gfx1201 with up to 2 parallel jobs'
grep -Fq -- '-DSTRATA_GEOMETRY=q4_lite' "$CALLS"
grep -Fq -- '--parallel 2 --target strata' "$CALLS"
grep -Fq -- '--parallel 2 --target strata-vision' "$CALLS"
[[ -e native/strata/.work/build/gfx1201/qwen4/ready ]]

run 0 native/strata/build.sh images --gpu gfx1201 --jobs 2
says 'Building images for gfx1201 with up to 2 parallel jobs'
grep -Fq -- '-DSD_HIPBLAS=ON' "$CALLS"
grep -Fq -- '-DGPU_TARGETS=gfx1201' "$CALLS"
grep -Fq -- '-DSD_SERVER_BUILD_FRONTEND=OFF' "$CALLS"
grep -Fq -- '--parallel 2 --target sd-cli sd-server' "$CALLS"
[[ -e native/strata/.work/build/gfx1201/images/ready ]]

# A failed probe is advisory. The real build may work with this toolchain.
# Rebuilding also cleans stale files from the build directory first.
touch "$build/stale-artifact"
export PROBE_FAIL=1
run 0 native/strata/build.sh qwen38 --gpu gfx1201
[[ ! -e $build/stale-artifact ]]
says 'Trying the build anyway.'
says 'missing hipBLAS development package'
silent_about 'Raw CMake diagnostic'
grep -Fq 'Raw CMake diagnostic' "$build/dependencies.log"
[[ -e $build/ready ]]

# A real configure failure stops the build and points to the full log.
export PROBE_FAIL=0 CONFIGURE_FAIL=1
run 8 native/strata/build.sh qwen38 --gpu gfx1201
says 'configure-engine.log'
silent_about 'Raw configure diagnostic'
grep -Fq 'Raw configure diagnostic' "$build/configure-engine.log"
[[ ! -e $build/ready ]]
if grep -Fq -- '--target' "$CALLS"; then exit 1; fi

export CONFIGURE_FAIL=0
run 0 native/strata/build.sh qwen38 --gpu gfx1201
export BUILD_FAIL=7
run 7 native/strata/build.sh qwen38 --gpu gfx1201
[[ ! -e $build/ready ]]

# Helper to synthesize KFD topology nodes for GPU detection tests.
make_kfd_node() {
  local root=$1 id=$2 simds=$3 gfx_ver=$4 vram=${5:-0} heap=${6:-1}
  mkdir -p "$root/$id"
  printf 'simd_count %s\ngfx_target_version %s\n' "$simds" "$gfx_ver" > "$root/$id/properties"
  if (( vram > 0 )); then
    mkdir -p "$root/$id/mem_banks/0"
    printf 'heap_type %s\nsize_in_bytes %s\n' "$heap" "$vram" > "$root/$id/mem_banks/0/properties"
  fi
}

# Fetch inkling2mini (UnbiasedStrata + llama.cpp + Niko 0.1.67) and verify patches.
run 0 native/strata/fetch-sources.sh inkling2mini
[[ $(cat "$FETCH_CALLS") == $'upstream\nllama\nstrata' ]]
native_source_paths inkling2mini
grep -Fxq '# patched pin' "$strata_src/CMakeLists.txt"
grep -Fxq '# llama' "$strata_src/third_party/llama.cpp/ggml/CMakeLists.txt"
grep -Fxq '# patched inkling' "$inkling_src/engine/src/inkling2/CMakeLists.txt"

# Without a detected GPU or explicit target, build fails early instead of guessing gfx1100.
run 1 native/strata/build.sh inkling2mini
says 'Could not detect an AMD GPU. Pass --gpu TARGET'
[[ ! -s $CALLS ]]

# Auto-detect single supported GPU from KFD sysfs when --gpu is omitted.
kfd_single="$scratch/kfd-single"
make_kfd_node "$kfd_single" 0 0 0
make_kfd_node "$kfd_single" 1 128 120001 17179869184
run 8 env INFERENIX_KFD_NODES_DIR="$kfd_single" CONFIGURE_FAIL=1 native/strata/build.sh inkling2mini
says 'Auto-detected primary AMD GPU: gfx1201'
says 'Building inkling2mini for gfx1201 with up to 7 parallel jobs'
says 'configure-engine.log'

# Physical core job defaults: single core clamps to 1, offline cores are excluded, lscpu fallback works, and --help shows current default.
run 0 native/strata/build.sh --help
says 'default: physical cores - 1, currently 7'
make_cpu_topology "$scratch/cpu-1c2t" 1 2
run 8 env INFERENIX_CPU_SYSFS_DIR="$scratch/cpu-1c2t" INFERENIX_KFD_NODES_DIR="$kfd_single" CONFIGURE_FAIL=1 native/strata/build.sh inkling2mini
says 'Building inkling2mini for gfx1201 with up to 1 parallel jobs'
make_cpu_topology "$scratch/cpu-8c-2off" 8 2 2
run 8 env INFERENIX_CPU_SYSFS_DIR="$scratch/cpu-8c-2off" INFERENIX_KFD_NODES_DIR="$kfd_single" CONFIGURE_FAIL=1 native/strata/build.sh inkling2mini
says 'Building inkling2mini for gfx1201 with up to 5 parallel jobs'
cat > "$scratch/bin/lscpu" <<'MOCK'
#!/usr/bin/env bash
printf '# Socket,Core\n0,0\n0,1\n0,2\n0,3\n0,4\n0,5\n0,0\n0,1\n0,2\n0,3\n0,4\n0,5\n'
MOCK
chmod +x "$scratch/bin/lscpu"
run 8 env INFERENIX_CPU_SYSFS_DIR="$scratch/cpu-empty" INFERENIX_KFD_NODES_DIR="$kfd_single" CONFIGURE_FAIL=1 native/strata/build.sh inkling2mini
says 'Building inkling2mini for gfx1201 with up to 5 parallel jobs'
rm -f "$scratch/bin/lscpu"
if grep -Fq -- '-DSTRATA_HIP_CXX=' "$CALLS"; then exit 1; fi
run 1 env INFERENIX_KFD_NODES_DIR="$kfd_single" INFERENIX_NATIVE_HIPCC="$scratch/missing-compiler" native/strata/build.sh inkling2mini
says 'Fix the path or unset it for automatic discovery.'
[[ ! -s $CALLS ]]

# Prefer discrete GPU over integrated GPU in multi-GPU topology (iGPU at ordinal 0, dGPU at ordinal 1).
kfd_hybrid="$scratch/kfd-hybrid"
make_kfd_node "$kfd_hybrid" 0 0 0
make_kfd_node "$kfd_hybrid" 1 4 100306 536870912
make_kfd_node "$kfd_hybrid" 2 192 110000 25753026560
run 0 env INFERENIX_KFD_NODES_DIR="$kfd_hybrid" BUILD_FAIL=0 native/strata/build.sh all --jobs=2
says 'Auto-detected primary AMD GPU: gfx1100'
says 'Building qwen4 for gfx1100 with up to 2 parallel jobs'
says 'Building qwen38 for gfx1100 with up to 2 parallel jobs'
says 'Building images for gfx1100 with up to 2 parallel jobs'
says 'Building inkling2mini for gfx1100 with up to 2 parallel jobs'
[[ -e native/strata/.work/build/gfx1100/qwen4/ready ]]
[[ -e native/strata/.work/build/gfx1100/qwen38/ready ]]
[[ -e native/strata/.work/build/gfx1100/images/ready ]]
[[ -e native/strata/.work/build/gfx1100/inkling2mini/ready ]]

# Respect HIP_VISIBLE_DEVICES and report unsupported primary GPUs clearly.
run 1 env INFERENIX_KFD_NODES_DIR="$kfd_hybrid" HIP_VISIBLE_DEVICES=0 native/strata/build.sh qwen38
says "Detected primary AMD GPU 'gfx1036', which is not supported by qwen38."
[[ ! -s $CALLS ]]
run 1 env INFERENIX_KFD_NODES_DIR="$kfd_hybrid" HIP_VISIBLE_DEVICES=5 native/strata/build.sh qwen38
says 'Selected GPU ordinal 5 (HIP_VISIBLE_DEVICES=5) was not found; detected 2 AMD GPU(s).'
[[ ! -s $CALLS ]]

# HSA_OVERRIDE_GFX_VERSION overrides the detected ISA to match ROCm runtime.
run 0 env INFERENIX_KFD_NODES_DIR="$kfd_hybrid" HIP_VISIBLE_DEVICES=0 HSA_OVERRIDE_GFX_VERSION=10.3.0 BUILD_FAIL=0 \
  native/strata/build.sh qwen38
says 'Auto-detected primary AMD GPU: gfx1030'
[[ -e native/strata/.work/build/gfx1030/qwen38/ready ]]

# Unsupported primary GPU fails cleanly and points out any other supported GPU present.
kfd_unsup="$scratch/kfd-unsup"
make_kfd_node "$kfd_unsup" 0 0 0
make_kfd_node "$kfd_unsup" 1 120 90010 68719476736
make_kfd_node "$kfd_unsup" 2 128 120001 17179869184
run 1 env INFERENIX_KFD_NODES_DIR="$kfd_unsup" native/strata/build.sh qwen38
says "Detected primary AMD GPU 'gfx90a', which is not supported by qwen38."
says 'Another detected GPU is supported: gfx1201 (device 1'
[[ ! -s $CALLS ]]

# INFERENIX_GPU and --gpu=TARGET work in any flag order, and ROCM_PATH is forwarded.
run 0 env INFERENIX_GPU=gfx1101 ROCM_PATH="$scratch/fake-rocm" BUILD_FAIL=0 native/strata/build.sh --jobs=2 qwen38
says 'Building qwen38 for gfx1101 with up to 2 parallel jobs'
grep -Fq -- "-DCMAKE_HIP_COMPILER_ROCM_ROOT=$scratch/fake-rocm" "$CALLS"

# Fallback to rocminfo when KFD sysfs has no GPUs (picks higher CU count).
cat > "$scratch/bin/rocminfo" <<'MOCK'
#!/usr/bin/env bash
cat <<'OUT'
*******
Agent 1
*******
  Name:                    AMD Ryzen 9
  Device Type:             CPU
*******
Agent 2
*******
  Name:                    gfx1036
  Device Type:             GPU
  Compute Unit:            2
*******
Agent 3
*******
  Name:                    gfx1201
  Device Type:             GPU
  Compute Unit:            64
OUT
MOCK
chmod +x "$scratch/bin/rocminfo"
run 0 env BUILD_FAIL=0 native/strata/build.sh qwen38
says 'Auto-detected primary AMD GPU: gfx1201'
rm -f "$scratch/bin/rocminfo"

# run.sh --help works without a GPU for all models.
run 0 native/strata/run.sh --help
says 'native/strata/run.sh <model> --help'
run 0 native/strata/run.sh qwen4 --help
says 'Usage: native/strata/run.sh qwen4'
says '--image-model PATH'
says 'SERVER_FLAGS'
says '-- ENGINE_FLAGS'
run 0 native/strata/run.sh qwen38 --help
says 'Usage: native/strata/run.sh qwen38'
says '--image-model PATH'
says 'SERVER_FLAGS'
says '-- ENGINE_FLAGS'
run 0 native/strata/run.sh inkling2mini --help
says 'Usage: native/strata/run.sh inkling2mini'
says 'SERVER_FLAGS'
says '-- ENGINE_FLAGS'
silent_about 'front-end options'
run 0 native/strata/run.sh inkling2mini --model nonexistent.gguf --help
says 'Usage: native/strata/run.sh inkling2mini'
run 2 native/strata/run.sh inkling2mini --engine options
says '--engine is managed by this runner'
printf gguf > 'inkling-test.gguf'
run 1 env INFERENIX_KFD_NODES_DIR="$kfd_single" native/strata/run.sh inkling2mini --model 'inkling-test.gguf'
says 'No completed build for inkling2mini (gfx1201). Run native/strata/build.sh inkling2mini (existing builds: gfx1100).'
# When iGPU is ordinal 0 and primary dGPU is ordinal 1, run.sh auto-selects ROCR_VISIBLE_DEVICES=1.
run 1 env INFERENIX_KFD_NODES_DIR="$kfd_hybrid" native/strata/run.sh inkling2mini --model 'inkling-test.gguf'
says 'using primary GPU gfx1100 (device 1; ROCR_VISIBLE_DEVICES=1)'
# [inkling2mini].gpu in --config overrides auto-detection in run.sh.
cat > gpu-override.toml <<TOML
config_version = "1.0.0"

[inkling2mini]
model = "$PWD/inkling-test.gguf"
gpu = "gfx1101"
TOML
run 1 env INFERENIX_KFD_NODES_DIR="$kfd_single" native/strata/run.sh inkling2mini --config gpu-override.toml
says 'No completed build for inkling2mini (gfx1101). Run native/strata/build.sh inkling2mini --gpu gfx1101 (existing builds: gfx1100).'

# qwen4 run.sh checks its engine before handing image configuration to Python.
mkdir -p q4-packs/pack/tokenizer q4-images
printf 's1' > 'q4-00001-of-00002.gguf'
printf 's2' > 'q4-00002-of-00002.gguf'
printf 'trunk' > q4-packs/trunk40.gguf
for f in dense.bin index.txt native_experts.txt expert-profile.bin tokenizer/vocab.json; do
  printf 'ok' > "q4-packs/pack/$f"
done
printf 'dit' > q4-images/qwen-image-2.1-turbo-Q8_0.gguf
printf 'vae' > q4-images/qwen_image_2.1_vae_bf16.safetensors
printf 'llm' > q4-images/Qwen3-VL-8B-Instruct-UD-Q4_K_XL.gguf
cat > "$scratch/bin/systemctl" <<'MOCK'
#!/usr/bin/env bash
printf 'LoadState=not-found\nActiveState=inactive\n'
MOCK
cat > "$scratch/bin/systemd-run" <<'MOCK'
#!/usr/bin/env bash
exit 0
MOCK
chmod +x "$scratch/bin/"{systemctl,systemd-run}
rm -f native/strata/.work/build/gfx1201/images/ready
run 1 env INFERENIX_KFD_NODES_DIR="$kfd_single" \
  native/strata/run.sh qwen4 'q4-00001-of-00002.gguf' q4-packs \
  --image-model q4-images/qwen-image-2.1-turbo-Q8_0.gguf
says 'Missing executable:'

# Reusing packs does not require staged packing tools (both qwen38 and qwen4).
printf gguf > 'test model.gguf'
mkdir -p packs/pack/tokenizer
for file in dense.bin index.txt native_experts.txt expert-profile.bin tokenizer/vocab.json; do
  printf pack > "packs/pack/$file"
done
run 0 native/strata/prepare-qwen38.sh 'test model.gguf' packs
says 'No packs to prepare'
run 0 native/strata/prepare-qwen4.sh 'q4-00001-of-00002.gguf' q4-packs
says 'No packs to prepare'

echo 'PASS: pinned Git fetch, GPU auto-detection, build preflight, and local pack reuse'
