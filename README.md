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
| `nemochonknano` | [Strata HIP](pkgs/strata/nemochonk.nix) | NemoChonk Nano 95B-A7B GGUF; [short-code preview](benchmarks/v002/results/apc-preview.md) |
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
   nix run .#qwen4     # or: .#qwen38, .#qwenimage21, .#sovomni1mini, .#muse15glimmer, .#nemochonknano
   curl --fail http://127.0.0.1:8080/health
   ```

Stop a foreground server with `Ctrl-C`. For `qwen4` and `qwen38`, pass `-- start`
to run in the background (managed with `-- status`, `-- logs`, `-- stop`).

### NemoChonk APC settings

The following settings reproduce the **configuration**, not guaranteed speeds,
of the NemoChonk Q4 short-code tests on APC's RX 7900 XTX. Set the paths to
your local Unsloth UD-Q4_K_XL first shard and Q8_0 MTP file. The MTP-on runs
were exploratory single-start tests; the [recorded sweep](benchmarks/v002/results/short-code-sweep.md)
used MTP off. Omit `mtp` to use that sweep's speculation policy.

```toml
config_version = "4.0.0"

[nemochonknano]
model = "/path/to/NemoChonk-Nano-95B-A7B-Preview-UD-Q4_K_XL-00001-of-00002.gguf"
mtp = "/path/to/mtp-NemoChonk-Nano-95B-A7B-Preview-Q8_0.gguf"
mtp_depth = 3
ctx = 131072
kv = "q8_0"
vram_experts_gib = 6.0
vram_reserve_gib = 8.5
memory_max = "48G"
temperature = 1.0
top_p = 1.0
min_p = 0.005
```

For the maximum profile, replace `vram_experts_gib` with `-1.0` and
`vram_reserve_gib` with `1.5`. The maximum tests left little GPU headroom;
the 48 GiB service limit was reached and host memory was under pressure. The
comfortable target is at most 18.5 GiB **total** GPU use, not an engine reserve;
measure it on your desktop and workload. Neither profile was tested at a filled
context window. The tests used a sampled short-code request with `top_k = 0`,
seed 42, high reasoning and a 16,384-token output cap; clients supply those
request settings. See the [v002 methodology](benchmarks/v002/methodology.md).

Optionally set `mmproj = "/path/to/mmproj-BF16.gguf"` in `[nemochonknano]` for
vision. The text-only tests did not load a projector, and image inference has
not been validated in this runner.

## Guides & reference

- **Without Nix?** Start with the [native Linux guide](native/README.md)
  ([setup](native/strata/README.md) for every runner).
- **Nix usage, presets & NixOS modules:** [nix/USAGE.md](nix/USAGE.md)
- **Configuration reference:** [docs/config.md](docs/config.md)
- **Layout & security model:** [nix/README.md](nix/README.md)
- **Tested models & sources:** [docs/models.md](docs/models.md)
- **Benchmarks:** [methodology](docs/benchmark-methodology.md) and [results](docs/benchmarks.md)
