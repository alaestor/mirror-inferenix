---
include_toc: true
---

# Native Maya usage

Advanced configuration, compatibility limits, and tuning reference for
`native/maya/`. For step-by-step setup, see [native/maya/README.md](README.md).

## Dependencies

All scripts run from the `inferenix` checkout root and never install system
packages or download model weights.

- **System:** x86-64 Linux (glibc, AVX2 CPU, working `amdgpu` driver), Bash,
  Git >= 2.29, GNU coreutils, `grep`, `util-linux`, `jq`, `tar`, `patch`,
  CMake >= 3.24, Ninja, C/C++20 toolchain, and ROCm HIP (`hipcc`,
  `rocm-hip-devel`, `hipblas-devel`, `rocblas-devel`).
- **Python 3:** `jinja2` and `regex` required (`psutil` and `pillow` optional);
  `run.sh` auto-detects `.venv/bin/python`.

## Quant & drafter compatibility

`maya-ik2` PR #25 is stricter about tensor layouts than Niko Strata `0.1.67`:

- **Supported expert quants:** `NVFP4`, `Q8_0`, `Q5_K`, `Q6_K`, `IQ3_XXS`,
  `IQ4_XS` (validated on Unsloth `Inkling-2-Mini-UD-Q4_K_M.gguf` and
  `Inkling-2-Mini-UD-Q4_K_XL.gguf`).
- **Unsupported quants:** `Q4_1`, `Q4_K`, `Q5_0` (such as `Swift-Inkling-2-Mini-Q4_1`
  and `Q4_K_M`). Use [`native/strata/`](../strata/README.md) for those files.
- **Drafter:** Optional `INFERENIX_DRAFT_INKLING2MINI` accepts Thinking Machines'
  BF16 `mtp.safetensors` only (not Unsloth's `dflash` GGUF).

## Build & GPU overrides

- **GPU override:** Auto-detected by default (`gfx1100`, `gfx1201`); override
  with `--gpu TARGET` or `INFERENIX_GPU` / `INFERENIX_GPU_INKLING2MINI` (see
  [GPU targets](../README.md#gpu-targets)).
- **Parallelism:** Pass `--jobs N` to change build parallelism (default: physical
  CPU cores minus 1, minimum 1).
- **Offline builds & pins:** `fetch-sources.sh` verifies pinned commits from
  [`pkgs/maya/sources.json`](../../pkgs/maya/sources.json) and applies the
  ordered patch series in [`pkgs/maya/patches/`](../../pkgs/maya/patches/).
  `build.sh` cleans its build directory and compiles offline under
  `native/maya/.work/`. Rerun fetch + build after updating the checkout.

## Runtime options & defaults

Copy [`.env.template`](../../.env.template) to `.env` (or pass `--env-file PATH`
/ set `INFERENIX_ENV_FILE`). Launchers source the selected file as Bash.

| Setting | Default | Notes |
| --- | --- | --- |
| `INFERENIX_HOST_INKLING2MINI` / `PORT` | `127.0.0.1` / `8080` | Bind address and port |
| `INFERENIX_API_KEY_INKLING2MINI` | *(unset)* | Optional bearer token for HTTP requests |
| `INFERENIX_CTX_INKLING2MINI` | `163840` | Context window in tokens |
| `INFERENIX_KV_INKLING2MINI` | `fp8` | `fp8` or `fp16` KV cache |
| `INFERENIX_MMPROJ_INKLING2MINI` | *(unset)* | Path to Unsloth `mmproj-BF16.gguf` (or `--mmproj PATH`); runs CPU `maya-vision` (0 VRAM) |
| `INFERENIX_VISION_THREADS_INKLING2MINI` | `4` | CPU thread count for `maya-vision` |
| `INFERENIX_DRAFT_INKLING2MINI` | *(unset)* | Optional BF16 `mtp.safetensors` drafter |
| `INFERENIX_REASONING_EFFORT_INKLING2MINI` | `auto` | Default thinking effort: `auto`, `none`, `minimal`, `low`, `medium`, `high`, `xhigh`, `max`, or `0..0.99` |
| `INFERENIX_REASONING_EFFORT_MAX_INKLING2MINI` | *(unset)* | Ceiling that clamps higher client-requested reasoning effort |
| `INFERENIX_CACHE_DIR_INKLING2MINI` | `${XDG_CACHE_HOME:-$HOME/.cache}/inferenix/inkling2mini-maya` | One-time extracted tokenizer cache |

- **Sampling:** Shared `INFERENIX_TEMPERATURE` / `INFERENIX_TOP_*` env vars are
  ignored; Maya uses request and model-card sampling.
- **Update checks:** `MAYA_UPDATE_CHECK=0` is always set to disable GitHub
  update checks in Maya's HTTP server.

## `gfx1100` engine tuning

On `gfx1100`, `run.sh` applies these validated defaults unless overridden in
your environment or `.env`:

- `IK2_FUSE_MASK=0xf14f`
- `IK2_GRAPH=1`
- `IK2_HBPF=183` — WMMA prefill kernels (`gfx11` / RDNA 3 & 3.5 only; automatically kept off on non-`gfx11` targets)
- `IK2_MEMTRIM=0x13` — VMM lazy KV memory trim
- `IK2_DSC=7` — enabled automatically when `INFERENIX_DRAFT_INKLING2MINI` is set
