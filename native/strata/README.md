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

From the checkout root, fetch the pinned sources and build. `build.sh` and
`run.sh` automatically detect your primary supported AMD GPU (use `--gpu TARGET`
or `INFERENIX_GPU` to override; see [GPU targets](USAGE.md#choose-a-gpu-target)):

```bash
./native/strata/fetch-sources.sh all
./native/strata/build.sh all
```

To build just one, replace `all` with `inkling2mini` or `qwen38`. These steps
don't need `.env` or model weights.

Both builds default to four parallel jobs. Append `--jobs 8` for more
parallelism or `--jobs 2` if the build slows down your desktop.

## Run a model

Pass your local GGUF directly with `--model`, or copy
[`.env.template`](../../.env.template) to `.env` and set
`INFERENIX_MODEL_INKLING2MINI`:

```bash
./native/strata/run.sh inkling2mini --model /path/to/inkling-2-mini.gguf
```

With `.env` configured, omit `--model`:

```bash
./native/strata/run.sh inkling2mini
```

For Qwen3.8, set `INFERENIX_MODEL_QWEN38` and `INFERENIX_PREPARED_DIR_QWEN38` in
`.env`, prepare the pack once, then serve:

```bash
./native/strata/prepare-qwen38.sh
./native/strata/run.sh qwen38
```

The server listens on `127.0.0.1:8080` by default. The scripts don't install
dependencies or download model weights.

- [Usage](USAGE.md): See [`.env` examples](USAGE.md#configure-local-models)
  and learn how to [prepare and run Qwen](USAGE.md#build-and-run-qwen38-swift).
- [Troubleshooting](TROUBLESHOOT.md): Fix build, GPU access, or service errors.
