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
| `sovomni1mini` | [Patched llama.cpp](pkgs/llama-cpp/) | SOV-Omni-1-Mini decoder GGUF and required audio `mmproj` (see [setup](docs/models.md#sov-omni-1-mini-sovomni1mini)) |
| `muse15glimmer` | [Strata Glimmer](pkgs/strata/glimmer.nix) | Muse-Glimmer 1.5 30B GGUF, optional draft and vision projector |
| `nemochonk` | [Strata HIP](pkgs/strata/nemochonk.nix) | NemoChonk Nano 95B-A7B GGUF; [short-code preview](benchmarks/v002/results/apc-preview.md) |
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
   nix run .#qwen4     # or: .#qwen38, .#qwenimage21, .#sovomni1mini, .#nemochonk
   curl --fail http://127.0.0.1:8080/health
   ```

Stop a foreground server with `Ctrl-C`. For `qwen4` and `qwen38`, pass `-- start`
to run in the background (managed with `-- status`, `-- logs`, `-- stop`).

## Guides & reference

- **Without Nix?** Start with the [native Linux guide](native/README.md)
  ([setup](native/strata/README.md) for every runner).
- **Nix usage, presets & NixOS modules:** [nix/USAGE.md](nix/USAGE.md)
- **Configuration reference:** [docs/config.md](docs/config.md)
- **Layout & security model:** [nix/README.md](nix/README.md)
- **Tested models & sources:** [docs/models.md](docs/models.md)
- **Benchmarks:** [methodology](docs/benchmark-methodology.md) and [results](docs/benchmarks.md)
