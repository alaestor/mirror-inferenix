# Native Linux (Strata)

Build and run Inkling 2 Mini (Niko Strata `0.1.67`) or Qwen3.8 Swift
(UnbiasedStrata) on a Radeon without Nix. Keep this backend if you need Qwen3.8
or broader Inkling quant compatibility (such as `Swift-Inkling-2-Mini-Q4_1` or
`Q4_K_M`). For the experimental `maya-ik2` PR #25 backend (faster on Unsloth
`UD-Q4_K_M` / `UD-Q4_K_XL`), see [`native/maya/`](../maya/README.md).

## Dependencies

- x86-64 Linux with glibc, an AVX2 CPU, and a working `amdgpu` driver.
- Bash, Git 2.29 or newer, GNU coreutils, grep, util-linux, jq, tar, and patch.
- CMake 3.24 or newer, Ninja, and a C/C++20 toolchain.
- ROCm HIP development tools and runtime.
- For Qwen: hipBLAS development libraries and their rocBLAS dependencies,
  plus a systemd user manager with cgroup v2 memory control. To make
  packs, you'll also need Python 3 with venv and pip.

## TL;DR: Build both models

From the checkout root, run these commands with
[your GPU's gfx target](USAGE.md#choose-a-gpu-target). These examples use
`gfx1201` for an RX 9070 or 9070 XT; pass the target explicitly to each
build and run command.

```bash
./native/strata/fetch-sources.sh all
./native/strata/build.sh inkling2mini --gpu gfx1201
./native/strata/build.sh qwen38 --gpu gfx1201
```

To build just one, replace `all` with `inkling2mini` or `qwen38` and run
only the matching build command. These steps don't need `.env` or model weights.

Both builds default to four parallel jobs. Append `--jobs 8` for more
parallelism or `--jobs 2` if the build slows down your desktop.

## Run a model

Copy [`.env.template`](../../.env.template) to `.env` if you don't have one.
For Inkling, set `INFERENIX_MODEL_INKLING2MINI` to the path of your local GGUF:

```bash
./native/strata/run.sh inkling2mini --gpu gfx1201
```

The server listens on `127.0.0.1:8080` by default. The scripts don't install
dependencies or download model weights.

- [Usage](USAGE.md): See [`.env` examples](USAGE.md#configure-local-models)
  and learn how to [prepare and run Qwen](USAGE.md#build-and-run-qwen38-swift).
- [Troubleshooting](TROUBLESHOOT.md): Fix build, GPU access, or service errors.
