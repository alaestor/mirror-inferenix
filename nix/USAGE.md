---
include_toc: true
---

# Nix usage & configuration

Detailed configuration, service management, and NixOS deployment reference for
InfereNix's Nix launchers. For a quick walkthrough, see the [root README](../README.md).

## Configuration & precedence

Launchers read **one** versioned TOML config file (never layered):

1. `--config PATH`
2. `INFERENIX_CONFIG`
3. `inferenix.toml` in the current working directory

Name local presets `inferenix-<preset>.toml` and keep them untracked. See the
[copyable example](../inferenix.toml.example) and [configuration reference](../docs/config.md).

Settings resolve in order:

1. CLI flags
2. Family section, such as `[qwen38]`
3. Shared section `[shared]` (or `[images]` for image settings)
4. Runner default

For example, `[shared] ctx = 8192` sets a shared context while
`[qwen38] ctx = 16384` overrides it for Qwen3.8. See the
[schema reference](../docs/config.md) for types and defaults.

### Model paths

`model` in a family section accepts host-local paths or
Nix-store paths. Point directly at the `.gguf` file inside a Nix store output,
not the directory itself.

In NixOS or flake configs, use the module's `settings` or `configFile`—do not
put secrets in Nix store files. InfereNix
never downloads model weights, vision projectors, or draft tensors.

### Advertised model IDs

Set `<family>.model_name` (or pass `--model-name` on the CLI, or
`--alias` on `strata`-fronted runners) to control the model `id` returned by
`/v1/models` and matched in incoming requests.

Treat advertised model IDs as wire identifiers rather than UI display labels:
prefer lowercase ASCII slugs without spaces or colons (for example,
`qwen4-35b-a3b-q6kxl` or `qwen3.8-fn-iq3s`), and include a quantization or
variant suffix when multiple builds of the same family may be served so IDs
remain unambiguous without encoding hostnames.

## Runner defaults

| Launcher | Default ctx | Default KV | Vision (`mmproj`) | Service / memory policy |
| --- | ---: | --- | --- | --- |
| `qwen4` | `180224` | `int8` | CPU `strata-vision` | User service (`48G` cap, 0 swap) |
| `qwen38` | `8192` | `k8v4` (`20480` resident) | CPU `strata-vision` | User service (`48G` cap, 0 swap) |
| `sovomni1mini` | `8192` | `f16` | Required audio mmproj (GPU by default) | Foreground server; NixOS service (`48G` cap, 0 swap) |

## Pack preparation & user services (`qwen4`, `qwen38`)

Both `qwen4` and `qwen38` read multi-shard GGUFs plus a one-time prepared pack
directory and run under a systemd user manager so cgroup memory limits apply.

### Prepare packs

Keep both GGUF shards in the same directory with their original filenames, set
`model` in the family section to shard 1 and `prepared_dir` to
an output directory, then run:

```sh
nix run .#prepare-qwen4
# or:
nix run .#prepare-qwen38
```

- **Optional MTP draft pack:**
  - `qwen38`: Set `qwen38.mtp_source` to a packed Q2_0 MTP GGUF or raw
    draft tensors with their manifest, then run prepare again.
  - `qwen4`: Set `qwen4.mtp_source` to shard 1 itself (when it embeds
    `blk.40`, as in GSQ-RCO GGUFs), a standalone MTP GGUF sidecar, or a
    `.safetensors` MTP checkpoint, then run prepare again. Optionally set
    `qwen4.mtp_experts` (`native`, `iq4_nl`, `q4_0`, or `q8_0`;
    `iq4_nl` shrinks a Q8_0 sidecar from ~923 MiB to ~520 MiB). MTP is off by
    default; enable it at runtime with `qwen4.use_mtp = true` (optional
    tuning: `qwen4.spec_min_p` and `qwen4.spec_cost`).
- **Shard 2 / n-gram override (`qwen4`):** Auto-derived from
  `*-00001-of-00002.gguf` or set explicitly with `qwen4.ple_model`
  (accepts standalone `ngram` BF16 or Q8_0 GGUF tables).

### Manage the user service

Running `nix run .#qwen4` or `nix run .#qwen38` launches in the foreground
inside a user service (`MemoryMax=48G`, `MemorySwapMax=0` by default). To run
detached or inspect it:

```sh
nix run .#qwen38 -- start
nix run .#qwen38 -- status
nix run .#qwen38 -- logs
nix run .#qwen38 -- stop
```

Replace `qwen38` with `qwen4` for Qwen4.

## Image generation (`qwen4`, `qwen38`)

Both `qwen4` and `qwen38` optionally serve Qwen-Image-2.1-Turbo through Strata's
OpenAI-compatible `POST /v1/images/generations` endpoint using [`sd-cli`](../pkgs/stable-diffusion-cpp/).
Requests are serialized with chat on the GPU; `sd-cli` runs per image and exits
so it uses no idle VRAM.

Set `images.model` (or `qwen4.images.model` /
`qwen38.images.model`, or `--image-model`) to your local denoiser GGUF
(`Q4_K_M`, `Q6_K`, or `Q8_0`). If `qwen_image_2.1_vae_bf16.safetensors` and
`Qwen3-VL-8B-Instruct-UD-Q4_K_XL.gguf` sit in the same directory, the launcher
discovers them automatically; otherwise set `images.vae` and
`images.llm` (or `--image-vae` / `--image-llm`). See
[`docs/models.md`](../docs/models.md) for file sources and licensing.

- **`images.gpu_policy`** (`auto` default, or `keep`, `shrink`, `unload`):
  controls how chat yields VRAM during generation. `auto` keeps the LLM loaded
  if enough free VRAM remains; otherwise it falls back to `shrink` on CUDA
  (`--vram-elastic`, NVIDIA only) or `unload` on AMD HIP (saves and restores
  conversation KV state across the image job).
- **`images.reload`** (`lazy` default, or `eager`): after an `unload`,
  reloads the LLM on the next chat request (`lazy`) or immediately after the
  image completes (`eager`).
- **`images.offload`** (`true` default, or `false` / `--no-image-offload`):
  passes `--offload-to-cpu` to `sd-cli` so text encoder, denoiser, and VAE
  stage through RAM one at a time instead of holding all weights in VRAM at
  once (~11 GiB peak vs ~24 GiB on 1024×1024 `Q6_K`).
- **`images.mmap`** (`true` default; `--image-mmap` / `--no-image-mmap`):
  passes `--mmap` to `sd-cli` so GGUF weights stay in reclaimable page cache
  instead of anonymous RAM (~8 GiB RAM savings and faster tensor loading on
  both HIP and CUDA).
- **`images.vae_tiling`** (`false` default on HIP/CUDA, `true` on Vulkan;
  `--image-vae-tiling` / `--no-image-vae-tiling`): passes
  `--vae-tiling --vae-tile-overlap 0.25` (256×256 tiles) to `sd-cli`, cutting
  the 1024×1024 VAE compute buffer from ~7.8 GiB to ~486 MiB. Required for
  1024×1024 on 16 GiB CUDA GPUs (such as Quadro P5000) to avoid `wan_vae` OOM.
- **Standalone server (`qwenimage21`):** To serve Qwen-Image-2.1-Turbo without
  loading a chat LLM, run `nix run .#qwenimage21` (uses `sd-server`, exposing
  `GET /v1/models`, `POST /v1/images/generations`, and `POST /v1/images/edits`).
  It shares the `[images]` settings, including `images.llm_vision` for
  `/v1/images/edits`, plus `qwenimage21.steps`, `qwenimage21.width`, and
  `qwenimage21.height`.
  Pass `--ui` (or set `qwenimage21.ui = true`) to serve the bundled
  zero-dependency web UI (`frontends/qwenimage21/index.html`) at `/`.
- **NixOS modules:** Image support is off by default so chat-only hosts skip
  building `sd-cli`. Set `enableImages = true` on `services.inferenix.qwen4` or
  `services.inferenix.qwen38` (uses the module's `backend` and `gpuArch`), or
  enable `services.inferenix.qwenimage21` for standalone `sd-server`.

## NixOS modules

Available flake modules:

- `inputs.inferenix.nixosModules.qwen4` → `services.inferenix.qwen4`
- `inputs.inferenix.nixosModules.qwen38` (also `nixosModules.default`) → `services.inferenix.qwen38`
- `inputs.inferenix.nixosModules.qwenimage21` → `services.inferenix.qwenimage21`
- `inputs.inferenix.nixosModules.sovomni1mini` → `services.inferenix.sovomni1mini`

Both modules run as on-demand systemd services by default (`autoStart = false`,
`Restart = "no"`, `MemoryMax = "48G"`, `MemorySwapMax = "0"`,
`LimitMEMLOCK = "infinity"`) with either Nix-generated TOML from
`settings` or a custom `configFile`.

### CUDA builds

Override `backend = "cuda"` and `gpuArch` on either module to build for NVIDIA
GPUs instead of AMD HIP. For Pascal (`sm_61`), pair with `cudaPackages_12_8`
and `experimentalSm60 = true`:

```nix
services.inferenix.qwen4 = {
  enable = true;
  backend = "cuda";
  gpuArch = "61";
  cudaPackages = pkgs.cudaPackages_12_8;
  experimentalSm60 = true;
  settings = {
    qwen4.model = "/models/Qwen4-35B-A3B-UD-Q6_K_XL-00001-of-00002.gguf";
    qwen4.prepared_dir = "/packs/qwen4";
  };
};
```


### SOV-Omni-1-Mini service

Import `inputs.inferenix.nixosModules.sovomni1mini` and configure the local
decoder and audio projector:

```nix
services.inferenix.sovomni1mini = {
  enable = true;
  backend = "hip";
  gpuArch = "gfx1100";
  settings.sovomni1mini = {
    model = "/models/SOV-Omni-1-Mini-UD-IQ3_S.gguf";
    mmproj = "/models/mmproj-SOV-Omni-1-Mini-F16.gguf";
  };
};
```

Start with `systemctl start inferenix-sovomni1mini`. For the standalone Nix
app, use `nix run .#sovomni1mini` and stop with Ctrl-C. See the
[model setup](../docs/models.md#sov-omni-1-mini-sovomni1mini)
for memory and audio request guidance. Do not set a Strata-specific
`allowed_hosts` allowlist for this family; the runner rejects it rather than
silently ignoring the restriction.
