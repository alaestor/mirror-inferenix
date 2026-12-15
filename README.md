# InfereNix

[![License MIT](https://img.shields.io/badge/LICENSE-MIT-GREEN)](LICENSE)
![Hallucinated Slop](https://img.shields.io/badge/%E2%80%94_Hallucinated%20Slop_%E2%80%94-red)

A portmanteau of *Inference* and *Nix*, InfereNix is a flake for model-specific
inference stacks packaged for Linux and Nix, focused on hardware for my
personal usecases (and those of a few friends).
Some packages include custom patches or downstream from unmerged PRs.

Nix defaults target AMD `gfx1100` on x86-64 Linux 
(`amdgpu`, `/dev/kfd`, and render node access);
NixOS modules also support CUDA builds.
Native scripts auto-detect AMD GPUs.

## Launchers

| Launcher | Backend | Local inputs |
| --- | --- | --- |
| `qwen4` | [Strata `q4_lite`](pkgs/strata/) + CPU `strata-vision` | Qwen4-35B-A3B GGUF shards, prepared pack, optional `mmproj` / Qwen-Image |
| `qwen38` | [Strata `flash_next`](pkgs/strata/) + CPU `strata-vision` | Qwen3.8 Flash-Next GGUF shards, prepared pack, optional MTP / `mmproj` / Qwen-Image |
| `qwen36` | [UnbiasedStrata](pkgs/strata-unbiased/) (`strata-poly`) | Qwen3.6-35B-A3B GGUF, optional `mmproj` |
| `inkling2mini`, `inkling2mini-maya` | [Maya `maya-ik2` PR #25](pkgs/maya/) + CPU `maya-vision` *(default)* | Unsloth Inkling 2 Mini GGUF (`UD-Q4_K_M`, `UD-Q4_K_XL`), optional `mmproj` |
| `inkling2mini-strata` | [Niko Strata `0.1.67`](pkgs/strata/) + UnbiasedStrata frontend *(fallback)* | Inkling 2 Mini GGUF (Unsloth `UD-*` and `Swift` quants) |
| `qwenimage21` | [stable-diffusion.cpp `sd-server`](pkgs/stable-diffusion-cpp/) + optional local [web UI](frontends/qwenimage21/index.html) | Qwen-Image-2.1-Turbo denoiser GGUF, VAE, Qwen3-VL-8B text encoder GGUF, optional vision `mmproj` (for edits) |

## Quick start (Nix)

1. **Create a local config** and set your model path(s):

   ```sh
   test -e inferenix.toml || cp inferenix.toml.example inferenix.toml
   # Set [qwen4].model and [qwen4].prepared_dir (or the relevant family).
   ```

2. **Prepare packs once** *(only needed for `qwen4` and `qwen38`)*:

   ```sh
   nix run .#prepare-qwen4    # or: nix run .#prepare-qwen38
   ```

3. **Launch a model** and check readiness on `127.0.0.1:8080`:

   ```sh
   nix run .#inkling2mini     # or: .#qwen4, .#qwen38, .#qwen36, .#qwenimage21
   curl --fail http://127.0.0.1:8080/health
   ```

Stop a foreground server with `Ctrl-C`. For `qwen4` and `qwen38`, pass `-- start`
to run in the background (managed with `-- status`, `-- logs`, `-- stop`).

## Guides & reference

- **Without Nix?** Start with the [native Linux guide](native/README.md)
  ([Maya](native/maya/README.md) for Inkling 2 Mini, [Strata](native/strata/README.md)
  for Qwen4, Qwen3.8 Flash-Next, optional Qwen-Image, and Inkling fallback).
- **Nix usage, presets & NixOS modules:** [nix/USAGE.md](nix/USAGE.md)
- **Configuration reference:** [docs/config.md](docs/config.md)
- **Layout & security model:** [nix/README.md](nix/README.md)
- **Tested models & sources:** [docs/models.md](docs/models.md)
- **Benchmarks:** [docs/benchmarks.md](docs/benchmarks.md)
