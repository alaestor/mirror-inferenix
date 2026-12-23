---
include_toc: true
---

# Native runner usage

Advanced options, overrides, and model reference for `native/strata/`. For
step-by-step setup, see [native/strata/README.md](README.md).

## Dependencies

All scripts run from the `inferenix` checkout root and never install system
packages or download model weights.

- **Shared:** x86-64 Linux (glibc, AVX2 CPU, working `amdgpu` driver), Bash,
  Git >= 2.29, GNU coreutils, `grep`, `util-linux`, `jq`, `tar`, `patch`,
  CMake >= 3.24, Ninja, C/C++20 toolchain, and ROCm HIP (`hipcc`,
  `rocm-hip-devel`, `hipblas-devel`, `rocblas-devel`, `hipblaslt-devel`).
- **All runners:** Python 3.11+ for TOML parsing.
- **Qwen4 / Qwen3.8 Flash-Next / Muse-Glimmer:** Python (`venv`/`pip`, with `numpy`,
  `jinja2`, `regex`, `pyyaml`, `tqdm`, `requests`, `pillow`, `psutil`, and
  `zstandard` for Strata's HTTP server and pack preparation).
- **Qwen4 / Qwen3.8 Flash-Next:** A systemd user manager.
- **NemoChonk Nano:** A systemd user manager.
- **Muse-Glimmer:** ROCm Clang (normally under `ROCM_PATH` or `/opt/rocm`).

## Build options & workspace

- **Targets:** Pass `qwen4`, `qwen38`, `images`, `muse15glimmer`,
  `nemochonknano`, `sovomni1mini`, or `all` to `fetch-sources.sh` and `build.sh`.
  Launch the image server as `qwenimage21`; other launch names match their build targets.
- **GPU override:** Auto-detected by default (`gfx1100`, `gfx1201`); override
  with `--gpu TARGET` or `INFERENIX_GPU` (see [GPU targets](../README.md#gpu-targets)).
- **Parallelism:** Builds default to physical CPU cores minus 1 (minimum 1).
  Override with `--jobs N` (e.g. `./native/strata/build.sh qwen4 --jobs 8`, or
  `--jobs 2` to keep the desktop responsive). Compilation-only; does not affect
  serving.
- **Clean rebuilds:** `fetch-sources.sh` verifies pinned Git commits and
  exports patched trees under `native/strata/.work/sources/`. `build.sh` cleans
  its build directory and compiles offline under `native/strata/.work/build/`.
  Rerun fetch + build after updating the checkout.

## Config files & profiles

Copy [`inferenix.toml.example`](../../inferenix.toml.example) to `inferenix.toml`. Relative paths resolve
from the checkout root; absolute paths work anywhere without moving downloads.

- **Separate profiles:** Pass `--config PATH` (to prepare or serve) or set
  `INFERENIX_CONFIG`. The flag wins over the variable, and either replaces
  `inferenix.toml` completely (configs are never layered).

## Qwen4 & Qwen3.8 Flash-Next

- **Shards & pack directory:** Keep both GGUF shards in one directory with
  their original filenames and point `<family>.model` at shard 1.
  `qwen4.prepared_dir` defaults to
  `${XDG_DATA_HOME:-$HOME/.local/share}/inferenix/qwen4` (and `qwen38` defaults
  to `.../unbiased-strata/qwen38`); point to the parent directory containing
  the prepared pack, using a fresh directory per set of weights. For `qwen4`
  with standalone n-gram tables, set `qwen4.ple_model`.
- **Pack preparation:** `./native/strata/prepare-qwen4.sh` and
  `./native/strata/prepare-qwen38.sh` auto-detect `.venv/bin/python`, leave
  source GGUFs untouched, and skip already prepared outputs.
- **MTP speculative decoding:** Set `qwen4.mtp_source` (shard 1 for
  embedded `blk.40`, a standalone MTP GGUF, or `.safetensors`; enable at
  runtime with `qwen4.use_mtp = true`) or `qwen38.mtp_source`
  (packed `Q2_0` GGUF or raw BF16 tensor directory with `mtp-manifest.json`),
  then rerun prepare.
- **CPU vision:** Set `qwen4.mmproj` or `qwen38.mmproj` to
  use the built CPU `strata-vision` helper (0 VRAM).
- **Background service:** Pass `start` to detach (`./native/strata/run.sh qwen4 start`).
  Manage with `status`, `logs`, or `stop`—those three commands do not need a
  GPU or model config. See [Troubleshooting](TROUBLESHOOT.md#qwen-service-or-memory-error)
  for memory cap tuning (`<family>.memory_max` and
  `<family>.ram_cap_gib`).

## Image generation (`qwen4`, `qwen38`, `qwenimage21`)

Build the `images` target (`fetch-sources.sh images && build.sh images`) to
compile `sd-cli` and `sd-server` for the same GPU target, then set `images.model` (or
`qwen4.images.model` / `qwen38.images.model`, or `--image-model`) to a local Qwen-Image-2.1-Turbo GGUF.
To serve Qwen-Image-2.1-Turbo standalone without a chat LLM (exposing `/v1/models`,
`/v1/images/generations`, and `/v1/images/edits`), run `native/strata/run.sh qwenimage21`
(set `images.llm_vision` for `/v1/images/edits` with a separate Qwen3-VL
`mmproj` GGUF, and pass `--ui` or set `qwenimage21.ui = true` to also serve the
bundled local web UI from `frontends/qwenimage21/index.html` at `/`).
Place `qwen_image_2.1_vae_bf16.safetensors` and
`Qwen3-VL-8B-Instruct-UD-Q4_K_XL.gguf` in the same directory for automatic
discovery, or set `images.vae` and `images.llm` explicitly
(see [`docs/models.md`](../../docs/models.md)).

Requests hit `POST /v1/images/generations` and are serialized with chat on the
GPU. `images.gpu_policy` defaults to `auto` (resolves to `keep` if
enough VRAM is free, else `unload` on AMD HIP with conversation KV state saved
and restored; `shrink` is NVIDIA CUDA only). `images.reload` defaults
to `lazy` (`eager` reloads immediately after generation). `images.offload`
defaults to `true` (`--offload-to-cpu`, staging one model onto the GPU at a time
to preserve VRAM headroom; set `false` to keep all weights resident).
`images.mmap` defaults to `true` (`--mmap`, memory-mapping GGUF weights
from page cache to cut tensor load time and avoid ~8 GiB anonymous RAM spikes;
set `false` or `--no-image-mmap` to disable).
`images.vae_tiling` defaults to `false` on HIP/CUDA (`true` on Vulkan); set
`true` (or `--image-vae-tiling`) to pass `--vae-tiling --vae-tile-overlap 0.25`
and keep `wan_vae` decode under 500 MiB VRAM (needed for 1024×1024 on 16 GiB
CUDA).


## Readiness & switching models

The HTTP runners listen on `127.0.0.1:8080` by default (`curl --fail http://127.0.0.1:8080/health`;
retry while loading). Stop a running foreground server with `Ctrl-C` (or
`./native/strata/run.sh qwen38 stop`) before launching another model on the same
port. If a server fails to start, see [Troubleshooting](TROUBLESHOOT.md).
