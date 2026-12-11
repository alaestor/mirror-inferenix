---
include_toc: true
---

# Native Linux (Strata)

Build and run **Qwen3.8 Flash-Next** (UnbiasedStrata) or **Inkling 2 Mini**
(Niko Strata `0.1.67`, compatibility fallback) on AMD ROCm without Nix.
For the default, faster Inkling 2 Mini backend (`maya-ik2` + CPU vision), see
[`native/maya/`](../maya/README.md).

## Clone and install dependencies

Example on openSUSE (see [Usage](USAGE.md#dependencies) for the full package list):

```bash
git clone https://git.0x04.cc/alaestor/inferenix.git
cd inferenix

sudo zypper refresh
sudo zypper install \
  git cmake ninja gcc-c++ jq patch \
  hipcc rocm-hip-devel hipblas-devel rocblas-devel hipblaslt-devel \
  python3 python3-pip
```

## Qwen3.8 Flash-Next

### 1. Place both GGUF shards

```bash
mkdir -p models
```

Put both shards in `models/` (or any local folder) keeping their original filenames.

### 2. Create `.env` in the repo root

Alongside `flake.nix` (or copy [`.env.template`](../../.env.template)):

```bash
INFERENIX_MODEL_QWEN38="models/Qwen3.8-Flash-Next-00001-of-00002.gguf"
INFERENIX_PREPARED_DIR_QWEN38="packs/qwen38"
# Optional MTP drafter (packed Q2_0 GGUF or raw BF16 tensor dir with mtp-manifest.json):
# INFERENIX_MTP_SOURCE_QWEN38="/path/to/draft-tensors"

INFERENIX_CTX_QWEN38=8192
INFERENIX_RAM_CAP_GIB_QWEN38=40
INFERENIX_MEMORY_MAX_QWEN38=48G
INFERENIX_VRAM_RESERVE_MIB_QWEN38=4096
```

Point `INFERENIX_MODEL_QWEN38` at shard 1; `INFERENIX_PREPARED_DIR_QWEN38` is
the parent directory that holds `pack/` (and optional `mtp/`). RAM cap is in
GiB; VRAM reserve is in MiB.

### 3. Fetch, build, and prepare

`build.sh` auto-detects your GPU and always builds fresh. Use `--gpu TARGET` to
override and `--jobs N` to change parallelism (default: physical cores minus 1):

```bash
./native/strata/fetch-sources.sh qwen38
./native/strata/build.sh qwen38

python3 -m venv .venv
.venv/bin/python -m pip install numpy regex pyyaml tqdm
./native/strata/prepare-qwen38.sh
```

### 4. Launch and check readiness

`run.sh` checks GPU initialization with `strata-device` automatically:

```bash
./native/strata/run.sh qwen38
```

Check readiness from another terminal:

```bash
curl --fail http://127.0.0.1:8080/health
```

Stop with `Ctrl-C`, or run detached (`./native/strata/run.sh qwen38 start`) and manage via:

```bash
./native/strata/run.sh qwen38 status
./native/strata/run.sh qwen38 logs
./native/strata/run.sh qwen38 stop
```

## Inkling 2 Mini (compatibility fallback)

No pack preparation, Python venv, or systemd user manager required.

### 1. Fetch and build

```bash
./native/strata/fetch-sources.sh inkling2mini
./native/strata/build.sh inkling2mini
```

### 2. Launch and check readiness

Pass your local GGUF directly (or set `INFERENIX_MODEL_INKLING2MINI` in `.env`
and omit `--model`):

```bash
./native/strata/run.sh inkling2mini --model /path/to/inkling-2-mini.gguf
```

Check readiness from another terminal:

```bash
curl --fail http://127.0.0.1:8080/health
```

---

- [Usage](USAGE.md): full dependencies, GPU overrides, `--env-file` profiles, MTP drafting, and Inkling options.
- [Troubleshooting](TROUBLESHOOT.md): ROCm paths, `/dev/kfd` permissions, and systemd/cgroup memory limits.
