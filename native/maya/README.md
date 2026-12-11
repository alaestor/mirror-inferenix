# Native Linux (Experimental Maya `maya-ik2`)

Build and run Inkling 2 Mini on AMD HIP with the experimental
[`alesha-pro/maya-inkling-mini` PR #25](https://github.com/alesha-pro/maya-inkling-mini/pull/25)
backend without Nix.

> **Experimental & picky about quants:** `maya-ik2` PR #25 only decodes
> `NVFP4`, `Q8_0`, `Q5_K`, `Q6_K`, `IQ3_XXS`, and `IQ4_XS` experts (validated
> on Unsloth `Inkling-2-Mini-UD-Q4_K_M.gguf` and `UD-Q4_K_XL.gguf`) and
> accepts only Thinking Machines' BF16 `mtp.safetensors` drafter. For
> `Swift-Inkling-2-Mini-Q4_1` / `Q4_K_M` or Qwen3.8 Swift, use
> [`native/strata/`](../strata/README.md).

## Dependencies

- x86-64 Linux with glibc, an AVX2 CPU, and a working `amdgpu` driver.
- Bash, Git 2.29 or newer, GNU coreutils, grep, util-linux, jq, tar, and patch.
- CMake 3.24 or newer, Ninja, and a C/C++20 toolchain.
- ROCm HIP, hipBLAS, and rocBLAS development packages and runtime.
- Python 3 with `jinja2` and `regex` (`psutil` optional for telemetry,
  `pillow` optional for non-JPEG/PNG/BMP/GIF images such as WebP).

Create a local Python virtual environment at the checkout root if your system
Python does not provide `jinja2` and `regex`:

```bash
python3 -m venv .venv
.venv/bin/python -m pip install jinja2 regex psutil pillow
```

## Fetch and build

From the checkout root, fetch the pinned sources and build. `build.sh` and
`run.sh` automatically detect your primary supported AMD GPU (preferring a
discrete Radeon over an integrated GPU and honoring `HIP_VISIBLE_DEVICES`,
`ROCR_VISIBLE_DEVICES`, and `HSA_OVERRIDE_GFX_VERSION`). Pass `--gpu TARGET`
or set `INFERENIX_GPU` only if you want to override auto-detection:

```bash
./native/maya/fetch-sources.sh
./native/maya/build.sh
```

`fetch-sources.sh` verifies the pinned commits from
[`pkgs/maya/sources.json`](../../pkgs/maya/sources.json) and applies the
ordered patch series from [`pkgs/maya/patches/`](../../pkgs/maya/patches/).
`build.sh` compiles offline into `native/maya/.work/`. Pass `--jobs 8` (or
`--jobs 2`) to adjust compilation parallelism.

Note: `maya-ik2` PR #25's WMMA prefill kernels (`IK2_HBPF=183`) are `gfx11`-only
(RDNA 3 / 3.5, validated on `gfx1100`). Non-`gfx11` targets automatically keep
`IK2_HBPF` off at runtime.

## Run Inkling 2 Mini

Pass a compatible Unsloth GGUF directly with `--model`, or copy
[`.env.template`](../../.env.template) to `.env` and set
`INFERENIX_MODEL_INKLING2MINI`:

```bash
./native/maya/run.sh --model /path/to/Inkling-2-Mini-UD-Q4_K_M.gguf
# or with .env configured:
./native/maya/run.sh
```

- Listens on `127.0.0.1:8080` by default (`INFERENIX_HOST_INKLING2MINI`,
  `INFERENIX_PORT_INKLING2MINI`).
- Context defaults to `163840` tokens (`INFERENIX_CTX_INKLING2MINI`) and KV
  cache defaults to `fp8` (`INFERENIX_KV_INKLING2MINI=fp8` or `fp16`).
- Optional `INFERENIX_MMPROJ_INKLING2MINI` (or `--mmproj PATH`) enables CPU
  image encoding through `maya-vision` with Unsloth's `mmproj-BF16.gguf` (no
  VRAM used); `INFERENIX_VISION_THREADS_INKLING2MINI` overrides the CPU thread
  count.
- Extracts the tokenizer once into
  `${XDG_CACHE_HOME:-$HOME/.cache}/inferenix/inkling2mini-maya`.
- Sets `MAYA_UPDATE_CHECK=0` and validated `gfx1100` defaults
  (`IK2_FUSE_MASK=0xf14f`, `IK2_GRAPH=1`, `IK2_HBPF=183`, `IK2_MEMTRIM=0x13`),
  all overridable via environment variables.
