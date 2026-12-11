---
include_toc: true
---

# Native Strata usage

Run these commands from the inferenix checkout root, beside `flake.nix`,
as your regular user. For quick start and dependencies, see
[native/strata/README.md](README.md) (or [`native/maya/`](../maya/README.md)
for the default Maya Inkling backend). GPU auto-detection below applies to both
native backends.

## Choose a GPU target

When `--gpu` is omitted, `build.sh` and `run.sh` automatically detect your
primary supported AMD GPU from the Linux KFD topology (falling back to
`rocminfo`, `rocm_agent_enumerator`, or `amdgpu-arch`). On hybrid systems with
an integrated GPU and a discrete Radeon, the discrete GPU is chosen
automatically and selected for the runtime if it is not device `0`.

The scripts also honor `HIP_VISIBLE_DEVICES`, `ROCR_VISIBLE_DEVICES`,
`GPU_DEVICE_ORDINAL`, and `HSA_OVERRIDE_GFX_VERSION`. If no supported AMD GPU
is detected, the scripts stop early with an error instead of silently building
for the wrong target.

To override auto-detection (for example, to cross-build or pick a specific
card), pass `--gpu TARGET` or set `INFERENIX_GPU` (and in `.env` for `run.sh`,
`INFERENIX_GPU_<FAMILY>`). For example, the RX 9070 and 9070 XT use `gfx1201`,
and the RX 7900 XT and 7900 XTX use `gfx1100`. If you're unsure, run
`rocminfo | grep gfx` and look for the entry for your Radeon. See
[AMD's ROCm installation guide](https://rocm.docs.amd.com/en/latest/install/rocm.html)
for setup instructions for your GPU and distro.

## Choose build parallelism

Both models build with four parallel jobs by default. Use `--jobs N` to
change that limit. For example, to build Qwen3.8 Flash-Next with eight jobs
after fetching its sources:

```bash
./native/strata/build.sh qwen38 --jobs 8
```

Try `--jobs 2` if compilation slows down your desktop. This option only
affects compilation, not serving.

## Configure local models

Copy [`.env.template`](../../.env.template) to `.env` if you don't already
have one. Set the entries for the model you want to run, using your actual
filenames. Relative paths in these examples are relative to the checkout
root. Full paths work too, so you don't have to move any downloads.

```bash
# Qwen3.8 Flash-Next
INFERENIX_MODEL_QWEN38="models/Qwen3.8-Flash-Next-00001-of-00002.gguf"
INFERENIX_PREPARED_DIR_QWEN38="$HOME/.local/share/unbiased-strata/qwen38"

# Inkling 2 Mini (compatibility fallback)
INFERENIX_MODEL_INKLING2MINI="models/inkling-2-mini.gguf"
```

Qwen3.8 Flash-Next needs both shards in the same directory with their original
filenames. Point at the first shard; `INFERENIX_PREPARED_DIR_QWEN38` defaults
to `${XDG_DATA_HOME:-$HOME/.local/share}/unbiased-strata/qwen38` and should
point to the directory that contains `pack/`, rather than to `pack/` itself.
Use a different pack directory for each set of weights. Inkling 2 Mini needs
only a single GGUF.

For a separate config, use `--env-file PATH` on prepare or serve, or set
`INFERENIX_ENV_FILE`. The flag wins over the variable, and either replaces
`.env`. Inferenix reads the selected file as Bash, so only use configs you
trust.

## Build and run

The fetch step verifies the pinned Git commits and exports their source
trees. The build uses local sources. Both write under `native/strata/.work/`;
rerun them after updating the checkout.

### Qwen3.8 Flash-Next

```bash
./native/strata/fetch-sources.sh qwen38
./native/strata/build.sh qwen38
```

If you already have a working pack, skip preparation. Otherwise, create
the Python environment and prepare the pack once. This uses additional
disk space and leaves the GGUFs untouched.

```bash
python3 -m venv .venv
.venv/bin/python -m pip install numpy regex pyyaml tqdm
./native/strata/prepare-qwen38.sh
```

For optional speculative decoding, set `INFERENIX_MTP_SOURCE_QWEN38` to a
compatible local Q2_0 draft GGUF or a directory of raw BF16 tensors with its
`mtp-manifest.json`, then run prepare again. Preparation keeps existing
`pack/` and `mtp/` directories. To rebuild a pack, use a fresh output
directory.

```bash
./native/strata/run.sh qwen38
```

To run Qwen in the background instead, pass `start` (`./native/strata/run.sh qwen38 start`).
Use `./native/strata/run.sh qwen38 status`, `logs`, or `stop` to manage it.
Those three commands don't need a GPU or model config.

### Inkling 2 Mini

```bash
./native/strata/fetch-sources.sh inkling2mini
./native/strata/build.sh inkling2mini
```

No pack preparation or systemd user service is needed. Launch with your
configured `.env` or pass `--model` directly:

```bash
./native/strata/run.sh inkling2mini
# or override per run:
./native/strata/run.sh inkling2mini --model /path/to/inkling-2-mini.gguf -- --kv fp8
```

Pass engine flags after `--` (for example, `-- --kv fp8` or `-- --draft off`).
For the default Inkling backend with `163840` context and CPU vision, use
[`native/maya/`](../maya/README.md).

## Check readiness

Leave the foreground server running. From a second terminal, check the
default endpoint:

```bash
curl --fail http://127.0.0.1:8080/health
```

Retry if the model is still loading. Both runners use port 8080 by default.
Press Ctrl+C to stop a foreground server before switching models. If the
server won't start, see [Troubleshooting](TROUBLESHOOT.md).
