---
include_toc: true
---

# Native Linux (Strata)

Build and run **Qwen4-35B-A3B**, **Qwen3.8 Flash-Next** (Strata `v0.2.29` + CPU
`strata-vision`, with optional **Qwen-Image-2.1-Turbo** via `sd-cli`),
standalone **Qwen-Image-2.1-Turbo** (`sd-server` with optional local web UI), or
**Inkling 2 Mini** (Niko Strata `0.1.67`, compatibility fallback) on AMD ROCm
without Nix. For the default, faster Inkling 2 Mini backend (`maya-ik2` + CPU
vision), see [`native/maya/`](../maya/README.md).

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

## Qwen4 / Qwen3.8 Flash-Next

### 1. Place GGUF shards and create `.env`

Put both GGUF shards in a local folder keeping their original filenames, then
copy [`.env.template`](../../.env.template) to `.env` in the repo root and set
`INFERENIX_MODEL_QWEN4` + `INFERENIX_PREPARED_DIR_QWEN4` (or `*_QWEN38`).

### 2. Fetch, build, and prepare

`build.sh` auto-detects your GPU and builds fresh (override with `--gpu TARGET`
or `--jobs N`). Substitute `qwen38` for `qwen4` as needed:

```bash
./native/strata/fetch-sources.sh qwen4
./native/strata/build.sh qwen4

python3 -m venv .venv
.venv/bin/python -m pip install numpy jinja2 regex pyyaml tqdm requests pillow psutil zstandard
./native/strata/prepare-qwen4.sh
```

### 3. Optional: Qwen-Image-2.1-Turbo

To enable `POST /v1/images/generations` alongside `qwen4` or `qwen38` (dynamically
sharing VRAM with chat) or run Qwen-Image-2.1-Turbo standalone (`qwenimage21`,
exposing `/v1/models`, `/v1/images/generations`, `/v1/images/edits`, and an
opt-in local web UI via `--ui`), build `sd-cli` + `sd-server` and set
`INFERENIX_IMAGE_MODEL` in `.env` (plus `INFERENIX_IMAGE_LLM_VISION` for edits):

```bash
./native/strata/fetch-sources.sh images
./native/strata/build.sh images

# Standalone (no chat LLM or Python venv required):
./native/strata/run.sh qwenimage21 --ui
```

### 4. Launch and check readiness

```bash
./native/strata/run.sh qwen4        # or: qwen38
curl --fail http://127.0.0.1:8080/health
```

Stop with `Ctrl-C`, or run detached (`./native/strata/run.sh qwen4 start`) and
manage with `status`, `logs`, and `stop`.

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
