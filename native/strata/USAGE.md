---
include_toc: true
---

# Native Strata usage

Advanced options, overrides, and model reference for `native/strata/`. For
step-by-step setup, see [native/strata/README.md](README.md) (or
[`native/maya/`](../maya/README.md) for the default Maya Inkling backend).

## Dependencies

All scripts run from the `inferenix` checkout root and never install system
packages or download model weights.

- **Shared:** x86-64 Linux (glibc, AVX2 CPU, working `amdgpu` driver), Bash,
  Git >= 2.29, GNU coreutils, `grep`, `util-linux`, `jq`, `tar`, `patch`,
  CMake >= 3.24, Ninja, C/C++20 toolchain, and ROCm HIP (`hipcc`,
  `rocm-hip-devel`, `hipblas-devel`, `rocblas-devel`, `hipblaslt-devel`).
- **Qwen3.8 Flash-Next only:** Python 3 (`venv`/`pip`, with `numpy`, `regex`,
  `pyyaml`, `tqdm` for pack preparation) and a systemd user manager.

## Build options & workspace

- **Targets:** Pass `qwen38`, `inkling2mini`, or `all` to `fetch-sources.sh`
  and `build.sh`.
- **GPU override:** Auto-detected by default (`gfx1100`, `gfx1201`); override
  with `--gpu TARGET` or `INFERENIX_GPU` (see [GPU targets](../README.md#gpu-targets)).
- **Parallelism:** Builds default to physical CPU cores minus 1 (minimum 1).
  Override with `--jobs N` (e.g. `./native/strata/build.sh qwen38 --jobs 8`, or
  `--jobs 2` to keep the desktop responsive). Compilation-only; does not affect
  serving.
- **Clean rebuilds:** `fetch-sources.sh` verifies pinned Git commits and
  exports patched trees under `native/strata/.work/sources/`. `build.sh` cleans
  its build directory and compiles offline under `native/strata/.work/build/`.
  Rerun fetch + build after updating the checkout.

## Config files & profiles

Copy [`.env.template`](../../.env.template) to `.env`. Relative paths resolve
from the checkout root; absolute paths work anywhere without moving downloads.

- **Separate profiles:** Pass `--env-file PATH` (to prepare or serve) or set
  `INFERENIX_ENV_FILE`. The flag wins over the variable, and either replaces
  `.env` completely (configs are never layered).
- **Trust note:** Scripts source the selected config as Bash—only use configs
  you trust.

## Qwen3.8 Flash-Next

- **Shards & pack directory:** Keep both GGUF shards in one directory with
  their original filenames and point `INFERENIX_MODEL_QWEN38` at shard 1.
  `INFERENIX_PREPARED_DIR_QWEN38` defaults to
  `${XDG_DATA_HOME:-$HOME/.local/share}/unbiased-strata/qwen38` and must point
  to the parent directory containing `pack/` (not `pack/` itself). Use a fresh
  pack directory per set of weights.
- **Pack preparation:** `./native/strata/prepare-qwen38.sh` requires a Python
  environment with `numpy`, `regex`, `pyyaml`, and `tqdm` (auto-detects
  `.venv/bin/python`), leaves the source GGUFs untouched, and skips already
  existing `pack/` and `mtp/` directories. To rebuild a pack, use a new output
  directory.
- **MTP speculative decoding:** Set `INFERENIX_MTP_SOURCE_QWEN38` to a local
  compatible `Q2_0` draft GGUF or raw BF16 tensor directory containing
  `mtp-manifest.json`, then rerun `./native/strata/prepare-qwen38.sh`.
- **Background service:** Pass `start` to detach (`./native/strata/run.sh qwen38 start`).
  Manage with `status`, `logs`, or `stop`—those three commands do not need a
  GPU or model config. See [Troubleshooting](TROUBLESHOOT.md#qwen-service-or-memory-error)
  for memory cap tuning (`INFERENIX_MEMORY_MAX_QWEN38` and
  `INFERENIX_RAM_CAP_GIB_QWEN38`).

## Inkling 2 Mini

No pack preparation, Python environment, or systemd user service is needed.

| Setting | Default | Notes |
| --- | --- | --- |
| `INFERENIX_MODEL_INKLING2MINI` | *(required)* | Single local GGUF (or `--model PATH`) |
| `INFERENIX_CTX_INKLING2MINI` | `4096` | Context window in tokens |
| `INFERENIX_KV_INKLING2MINI` | `auto` | `auto`, `fp8`, or `fp16` on HIP (`q4_0` unsupported) |
| `INFERENIX_VRAM_RESERVE_MIB_INKLING2MINI` | `4096` | Reserved VRAM headroom in MiB |
| `INFERENIX_DRAFT_INKLING2MINI` | *(unset)* | Optional native Strata drafter |
| `INFERENIX_TEMPERATURE` / `TOP_P` / `TOP_K` / etc. | *(model-card)* | Shared or `_INKLING2MINI` sampling overrides |

Pass extra engine flags after `--`:

```bash
./native/strata/run.sh inkling2mini --model /path/to/inkling-2-mini.gguf -- --kv fp8
# Compare without drafter:
./native/strata/run.sh inkling2mini -- --draft off
```

Vision (`mmproj`) is not supported here—use [`native/maya/`](../maya/README.md)
for CPU vision and `163840` default context.

## Readiness & switching models

Both runners listen on `127.0.0.1:8080` by default (`curl --fail http://127.0.0.1:8080/health`;
retry while loading). Stop a running foreground server with `Ctrl-C` (or
`./native/strata/run.sh qwen38 stop`) before launching another model on the same
port. If a server fails to start, see [Troubleshooting](TROUBLESHOOT.md).
