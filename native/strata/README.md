---
include_toc: true
---

# Native Linux setup

Build and run **Qwen4-35B-A3B**, **Qwen3.8 Flash-Next** (Strata `v0.2.33` + CPU
`strata-vision`, with optional **Qwen-Image-2.1-Turbo** via `sd-cli`),
standalone **Qwen-Image-2.1-Turbo** (`sd-server` with optional local web UI),
**Muse-Glimmer 1.5**, **NemoChonk Nano**, and **SOV-Omni-1-Mini** (patched llama.cpp).
The scripts remain under `native/strata/` for all backends.

`run.sh` and `prepare-*.sh` require Python 3.11+ for TOML configuration parsing.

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

### 1. Place GGUF shards and create `inferenix.toml`

Put both GGUF shards in a local folder keeping their original filenames, then
copy [`inferenix.toml.example`](../../inferenix.toml.example) to `inferenix.toml` in the repo root and set
`qwen4.model` + `qwen4.prepared_dir` (or the corresponding `qwen38` keys).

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
`[images].model` in `inferenix.toml` (plus `[images].llm_vision` for edits):

```bash
./native/strata/fetch-sources.sh images
./native/strata/build.sh images

# Standalone (no chat LLM or extra Python packages required):
./native/strata/run.sh qwenimage21 --ui
```

### 4. Launch and check readiness

```bash
./native/strata/run.sh qwen4        # or: qwen38
curl --fail http://127.0.0.1:8080/health
```

Stop with `Ctrl-C`, or run detached (`./native/strata/run.sh qwen4 start`) and
manage with `status`, `logs`, and `stop`.


## Muse-Glimmer, NemoChonk Nano, and SOV-Omni-1-Mini

These runners load local GGUFs directly without pack preparation. Muse-Glimmer
uses the same Python dependencies as the Qwen HTTP servers.

| Target | Required config |
| --- | --- |
| `muse15glimmer` | `[muse15glimmer].model` (optional `draft`, `mmproj`) |
| `nemochonknano` | `[nemochonknano].model` (GGUF shard; retain all shards together) |
| `sovomni1mini` | `[sovomni1mini].model` and audio `mmproj` |

For example, after configuring NemoChonk Nano:

```bash
./native/strata/fetch-sources.sh nemochonknano
./native/strata/build.sh nemochonknano --jobs 3
./native/strata/run.sh nemochonknano
```

Substitute another target from the table for the same fetch/build/run workflow.
NemoChonk Nano requires a systemd user manager and defaults to a 48 GiB memory cap
with swap disabled. It uses the comfortable short-code preview profile.
All three expose HTTP APIs. Muse-Glimmer uses Strata's pinned HTTP frontend
and honors the shared Host allowlist. For NemoChonk Nano and SOV-Omni, clear
any inherited `[shared].allowed_hosts` with `allowed_hosts = []` in the family
section; those backends do not implement it. Keep HTTP servers bound to loopback unless
you arrange appropriate access controls.

See the [configuration reference](../../docs/config.md) for tuning and
required model paths.

---

- [Troubleshooting](TROUBLESHOOT.md): ROCm paths, `/dev/kfd` permissions, and systemd/cgroup memory limits.
