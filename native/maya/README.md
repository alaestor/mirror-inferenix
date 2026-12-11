---
include_toc: true
---

# Native Linux (Maya `maya-ik2`)

Build and run **Inkling 2 Mini** on AMD HIP with the default Inkling backend
([`alesha-pro/maya-inkling-mini` PR #25](https://github.com/alesha-pro/maya-inkling-mini/pull/25))
without Nix.

> **Quant & drafter limits:** `maya-ik2` PR #25 only decodes `NVFP4`, `Q8_0`,
> `Q5_K`, `Q6_K`, `IQ3_XXS`, and `IQ4_XS` experts (validated on Unsloth
> `Inkling-2-Mini-UD-Q4_K_M.gguf` and `UD-Q4_K_XL.gguf`) and accepts only
> Thinking Machines' BF16 `mtp.safetensors` drafter. For
> `Swift-Inkling-2-Mini-Q4_1` / `Q4_K_M` or Qwen3.8, use
> [`native/strata/`](../strata/README.md).

All commands run from the `inferenix` checkout root (beside `flake.nix`).
The scripts never install system packages or download model weights.

---

## 1. Install dependencies

You need x86-64 Linux (glibc, AVX2 CPU, working `amdgpu` driver), Bash,
Git >= 2.29, GNU coreutils, `grep`, `util-linux`, `jq`, `tar`, `patch`,
CMake >= 3.24, Ninja, a C/C++20 toolchain, ROCm HIP + hipBLAS + rocBLAS
development packages, and Python 3 with `jinja2` and `regex` (`psutil` and
`pillow` optional).

On openSUSE:

```bash
sudo zypper refresh
sudo zypper install \
  git cmake ninja gcc-c++ jq patch \
  hipcc rocm-hip-devel hipblas-devel rocblas-devel \
  python3 python3-pip
```

Create a local Python virtual environment at the checkout root if your system
Python does not provide `jinja2` and `regex`:

```bash
python3 -m venv .venv
.venv/bin/python -m pip install jinja2 regex psutil pillow
```

## 2. Fetch and build

`build.sh` and `run.sh` automatically detect your primary supported AMD GPU
(preferring a discrete Radeon over an integrated GPU and honoring
`HIP_VISIBLE_DEVICES`, `ROCR_VISIBLE_DEVICES`, and `HSA_OVERRIDE_GFX_VERSION`)
and clean the build directory before rebuilding. Pass `--gpu TARGET` or set
`INFERENIX_GPU` only to override, and `--jobs N` to adjust parallelism
(default `4`):

```bash
./native/maya/fetch-sources.sh
./native/maya/build.sh
```

`fetch-sources.sh` verifies the pinned commits from
[`pkgs/maya/sources.json`](../../pkgs/maya/sources.json) and applies the
ordered patch series from [`pkgs/maya/patches/`](../../pkgs/maya/patches/).
`build.sh` compiles offline into `native/maya/.work/`.

Note: `maya-ik2` PR #25's WMMA prefill kernels (`IK2_HBPF=183`) are `gfx11`-only
(RDNA 3 / 3.5, validated on `gfx1100`). Non-`gfx11` targets automatically keep
`IK2_HBPF` off at runtime.

## 3. Run Inkling 2 Mini

Pass a compatible Unsloth GGUF directly:

```bash
./native/maya/run.sh --model /path/to/Inkling-2-Mini-UD-Q4_K_M.gguf
```

Or copy [`.env.template`](../../.env.template) to `.env`, set
`INFERENIX_MODEL_INKLING2MINI`, and run `./native/maya/run.sh`.

## 4. Check readiness

```bash
curl --fail http://127.0.0.1:8080/health
```

---

## Defaults and options

- **Server:** `127.0.0.1:8080` (`INFERENIX_HOST_INKLING2MINI`,
  `INFERENIX_PORT_INKLING2MINI`), optional `INFERENIX_API_KEY_INKLING2MINI`.
- **Context & KV:** `163840` tokens (`INFERENIX_CTX_INKLING2MINI`), `fp8` KV
  cache (`INFERENIX_KV_INKLING2MINI=fp8` or `fp16`).
- **Vision (CPU, 0 VRAM):** `INFERENIX_MMPROJ_INKLING2MINI` (or `--mmproj PATH`)
  with Unsloth's `mmproj-BF16.gguf`; `INFERENIX_VISION_THREADS_INKLING2MINI`
  overrides the CPU thread count.
- **Drafter & reasoning:** optional `INFERENIX_DRAFT_INKLING2MINI` (BF16
  `mtp.safetensors` only), `INFERENIX_REASONING_EFFORT_INKLING2MINI`
  (`auto`, named level, or `0..0.99`), and
  `INFERENIX_REASONING_EFFORT_MAX_INKLING2MINI` (ceiling). Shared sampling env
  vars (`INFERENIX_TEMPERATURE`, etc.) are ignored; Maya uses request/model
  sampling.
- **Cache & tuning:** extracts tokenizer files once into
  `${XDG_CACHE_HOME:-$HOME/.cache}/inferenix/inkling2mini-maya`
  (`INFERENIX_CACHE_DIR_INKLING2MINI`). Sets `MAYA_UPDATE_CHECK=0` and
  `gfx1100` defaults (`IK2_FUSE_MASK=0xf14f`, `IK2_GRAPH=1`, `IK2_HBPF=183`,
  `IK2_MEMTRIM=0x13`), all overridable via environment variables.

See [`.env.template`](../../.env.template) for all variables and
[Troubleshooting](../strata/TROUBLESHOOT.md) for ROCm paths and `/dev/kfd`
permissions.
