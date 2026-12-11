---
include_toc: true
---

# Native Linux (Strata)

Build and run **Qwen3.8 Flash-Next** (UnbiasedStrata) or **Inkling 2 Mini**
(Niko Strata `0.1.67` + UnbiasedStrata frontend) on an AMD Radeon without Nix.

Use this backend for **Qwen3.8 Flash-Next**, or as a compatibility fallback for
Inkling 2 Mini (broader quant support including `Swift-Inkling-2-Mini-Q4_1` and
`Q4_K_M`, plus Unsloth `UD-*`). For the default, faster Inkling 2 Mini backend
(`maya-ik2` PR #25, Unsloth `UD-Q4_K_M`/`UD-Q4_K_XL` + CPU vision), see
[`native/maya/`](../maya/README.md).

All commands run from the `inferenix` checkout root (beside `flake.nix`).
The scripts never install system packages or download model weights.

---

## 1. Install dependencies

You need x86-64 Linux (glibc, AVX2 CPU, working `amdgpu` driver), Bash,
Git >= 2.29, GNU coreutils, `grep`, `util-linux`, `jq`, `tar`, `patch`,
CMake >= 3.24, Ninja, a C/C++20 toolchain, and ROCm HIP (`hipblas`/`rocblas`).
Qwen3.8 Flash-Next additionally requires Python 3 (`venv`/`pip`) for pack
preparation and a systemd user manager.

On openSUSE:

```bash
sudo zypper refresh
sudo zypper install \
  git cmake ninja gcc-c++ jq patch \
  hipcc rocm-hip-devel hipblas-devel rocblas-devel hipblaslt-devel \
  python3 python3-pip
```

## 2. Fetch and build

`build.sh` and `run.sh` automatically detect your primary supported AMD GPU
(and clean the build directory before rebuilding). Pass `--gpu TARGET` only to
override, or `--jobs N` to change build parallelism (default `4`). Pass `all`
instead of a single model name to fetch and build both.

```bash
# Qwen3.8 Flash-Next
./native/strata/fetch-sources.sh qwen38
./native/strata/build.sh qwen38

# Inkling 2 Mini (compatibility fallback)
./native/strata/fetch-sources.sh inkling2mini
./native/strata/build.sh inkling2mini
```

## 3. Configure and run

### Qwen3.8 Flash-Next

Put both Qwen3.8 GGUF shards in the same directory with their original
filenames, then create `.env` in the repository root (or copy
[`.env.template`](../../.env.template)):

```bash
INFERENIX_MODEL_QWEN38="models/Qwen3.8-Flash-Next-00001-of-00002.gguf"
INFERENIX_PREPARED_DIR_QWEN38="$HOME/.local/share/unbiased-strata/qwen38"
# Optional: INFERENIX_MTP_SOURCE_QWEN38="/path/to/draft-tensors"

INFERENIX_CTX_QWEN38=8192
INFERENIX_RAM_CAP_GIB_QWEN38=40
INFERENIX_MEMORY_MAX_QWEN38=48G
INFERENIX_VRAM_RESERVE_MIB_QWEN38=4096
```

Create the Python environment and prepare the pack once:

```bash
python3 -m venv .venv
.venv/bin/python -m pip install numpy regex pyyaml tqdm
./native/strata/prepare-qwen38.sh
```

Launch the server (foreground, or append `start` to detach):

```bash
./native/strata/run.sh qwen38
```

Stop with Ctrl-C, or manage a background run with:

```bash
./native/strata/run.sh qwen38 status
./native/strata/run.sh qwen38 logs
./native/strata/run.sh qwen38 stop
```

### Inkling 2 Mini

No pack preparation, Python environment, or systemd user manager is required.
Pass your local GGUF directly:

```bash
./native/strata/run.sh inkling2mini --model /path/to/inkling-2-mini.gguf
```

Or copy [`.env.template`](../../.env.template) to `.env`, set
`INFERENIX_MODEL_INKLING2MINI`, and run `./native/strata/run.sh inkling2mini`.

- **Defaults & options:** `4096` ctx (`INFERENIX_CTX_INKLING2MINI`),
  `4096 MiB` VRAM reserve (`INFERENIX_VRAM_RESERVE_MIB_INKLING2MINI`), `auto`
  KV (`INFERENIX_KV_INKLING2MINI=auto|fp8|fp16`), optional native drafter
  (`INFERENIX_DRAFT_INKLING2MINI`), and shared sampling vars
  (`INFERENIX_TEMPERATURE`, etc.). Vision (`mmproj`) is only supported in
  [`native/maya/`](../maya/README.md).

## 4. Check readiness

Both servers listen on `127.0.0.1:8080` by default:

```bash
curl --fail http://127.0.0.1:8080/health
```

---

- [Usage](USAGE.md): GPU override details, `--env-file` profiles, MTP drafting, and pack options.
- [Troubleshooting](TROUBLESHOOT.md): ROCm paths, `/dev/kfd` permissions, and systemd/cgroup memory limits.
