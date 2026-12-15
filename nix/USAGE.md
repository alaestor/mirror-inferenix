---
include_toc: true
---

# Nix usage & configuration

Detailed configuration, service management, and NixOS deployment reference for
InfereNix's Nix launchers. For a quick walkthrough, see the [root README](../README.md).

## Configuration & precedence

Launchers source **one** Bash config file (never layered):

1. `--env-file PATH` (pass after Nix's `--`, e.g. `nix run .#inkling2mini -- --env-file .env-inkling2mini`)
2. `INFERENIX_ENV_FILE`
3. `.env` in the current working directory

Name local presets `.env-<preset>` (ignored by Git). Because launchers source
the file as Bash, only use configs you trust. See [`.env.template`](../.env.template)
for all available variables.

Settings resolve in order:

1. CLI flags
2. Family override: `INFERENIX_<SETTING>_<FAMILY>` (`QWEN4`, `QWEN38`, `QWEN36`, `INKLING2MINI`)
3. Shared variable: `INFERENIX_<SETTING>`
4. Runner default

For example, `INFERENIX_CTX=8192` sets a shared context while
`INFERENIX_CTX_QWEN38=16384` overrides it for Qwen3.8. Setting an empty family
variable clears its shared value.

### Model paths

`INFERENIX_MODEL` and `INFERENIX_MODEL_<FAMILY>` accept host-local paths or
Nix-store paths. Point directly at the `.gguf` file inside a Nix store output,
not the directory itself.

In NixOS or flake configs, you can generate an env file with `pkgs.writeText`
and pass it via `--env-file`—do not put secrets in Nix store files. InfereNix
never downloads model weights, vision projectors, or draft tensors.

### Advertised model IDs

Set `INFERENIX_MODEL_NAME_<FAMILY>` (or pass `--model-name` on the CLI, or
`--alias` on `strata`-fronted runners) to control the model `id` returned by
`/v1/models` and matched in incoming requests. `qwen4` defaults to
`qwen4-35b-a3b`, `qwen38` defaults to `qwen3.8-flash-next`, `inkling2mini`
defaults to `inkling-2-mini`, and `qwen36` falls back to the GGUF file stem when
unset.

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
| `qwen36` | `32768` | `q8_0` | Built-in | Direct foreground process |
| `inkling2mini` (`-maya`) | `163840` | `fp8` | CPU `maya-vision` | Direct foreground process |
| `inkling2mini-strata` | `4096` | `auto` | Unsupported | Direct foreground process |

## Pack preparation & user services (`qwen4`, `qwen38`)

Both `qwen4` and `qwen38` read multi-shard GGUFs plus a one-time prepared pack
directory and run under a systemd user manager so cgroup memory limits apply.

### Prepare packs

Keep both GGUF shards in the same directory with their original filenames, set
`INFERENIX_MODEL_<FAMILY>` to shard 1 and `INFERENIX_PREPARED_DIR_<FAMILY>` to
an output directory, then run:

```sh
nix run .#prepare-qwen4
# or:
nix run .#prepare-qwen38
```

- **Optional MTP draft pack:**
  - `qwen38`: Set `INFERENIX_MTP_SOURCE_QWEN38` to a packed Q2_0 MTP GGUF or raw
    draft tensors with their manifest, then run prepare again.
  - `qwen4`: Set `INFERENIX_MTP_SOURCE_QWEN4` to shard 1 itself (when it embeds
    `blk.40`, as in GSQ-RCO GGUFs), a standalone MTP GGUF sidecar, or a
    `.safetensors` MTP checkpoint, then run prepare again. Optionally set
    `INFERENIX_MTP_EXPERTS_QWEN4` (`native`, `iq4_nl`, `q4_0`, or `q8_0`;
    `iq4_nl` shrinks a Q8_0 sidecar from ~923 MiB to ~520 MiB). MTP is off by
    default; enable it at runtime with `INFERENIX_USE_MTP_QWEN4=1` (optional
    tuning: `INFERENIX_SPEC_MIN_P_QWEN4` and `INFERENIX_SPEC_COST_QWEN4`).
- **Shard 2 / n-gram override (`qwen4`):** Auto-derived from
  `*-00001-of-00002.gguf` or set explicitly with `INFERENIX_PLE_MODEL_QWEN4`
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

Set `INFERENIX_IMAGE_MODEL` (or `INFERENIX_IMAGE_MODEL_QWEN4` /
`INFERENIX_IMAGE_MODEL_QWEN38`, or `--image-model`) to your local denoiser GGUF
(`Q4_K_M`, `Q6_K`, or `Q8_0`). If `qwen_image_2.1_vae_bf16.safetensors` and
`Qwen3-VL-8B-Instruct-UD-Q4_K_XL.gguf` sit in the same directory, the launcher
discovers them automatically; otherwise set `INFERENIX_IMAGE_VAE` and
`INFERENIX_IMAGE_LLM` (or `--image-vae` / `--image-llm`). See
[`docs/models.md`](../docs/models.md) for file sources and licensing.

- **`INFERENIX_IMAGE_GPU_POLICY`** (`auto` default, or `keep`, `shrink`, `unload`):
  controls how chat yields VRAM during generation. `auto` keeps the LLM loaded
  if enough free VRAM remains; otherwise it falls back to `shrink` on CUDA
  (`--vram-elastic`, NVIDIA only) or `unload` on AMD HIP (saves and restores
  conversation KV state across the image job).
- **`INFERENIX_IMAGE_RELOAD`** (`lazy` default, or `eager`): after an `unload`,
  reloads the LLM on the next chat request (`lazy`) or immediately after the
  image completes (`eager`).
- **`INFERENIX_IMAGE_OFFLOAD`** (`1` default, or `0` / `--no-image-offload`):
  passes `--offload-to-cpu` to `sd-cli` so text encoder, denoiser, and VAE
  stage through RAM one at a time instead of holding all weights in VRAM at
  once (~11 GiB peak vs ~24 GiB on 1024×1024 `Q6_K`).
- **`INFERENIX_IMAGE_MMAP`** (`1` default; `--image-mmap` / `--no-image-mmap`):
  passes `--mmap` to `sd-cli` so GGUF weights stay in reclaimable page cache
  instead of anonymous RAM (~8 GiB RAM savings and faster tensor loading on
  both HIP and CUDA).
- **`INFERENIX_IMAGE_VAE_TILING`** (`0` default on HIP/CUDA, `1` on Vulkan;
  `--image-vae-tiling` / `--no-image-vae-tiling`): passes
  `--vae-tiling --vae-tile-overlap 0.25` (256×256 tiles) to `sd-cli`, cutting
  the 1024×1024 VAE compute buffer from ~7.8 GiB to ~486 MiB. Required for
  1024×1024 on 16 GiB CUDA GPUs (such as Quadro P5000) to avoid `wan_vae` OOM.
- **Standalone server (`qwenimage21`):** To serve Qwen-Image-2.1-Turbo without
  loading a chat LLM, run `nix run .#qwenimage21` (uses `sd-server`, exposing
  `GET /v1/models`, `POST /v1/images/generations`, and `POST /v1/images/edits`).
  It shares the same `INFERENIX_IMAGE_*` settings (with `_QWENIMAGE21`
  overrides, plus `INFERENIX_IMAGE_LLM_VISION` for `/v1/images/edits`,
  `INFERENIX_IMAGE_STEPS`, `INFERENIX_IMAGE_WIDTH`, `INFERENIX_IMAGE_HEIGHT`).
  Pass `--ui` (or set `INFERENIX_IMAGE_UI=1`) to serve the bundled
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

Both modules run as on-demand systemd services by default (`autoStart = false`,
`Restart = "no"`, `MemoryMax = "48G"`, `MemorySwapMax = "0"`,
`LimitMEMLOCK = "infinity"`) with either a Nix-generated `--env-file` from
`settings` or a custom `envFile`.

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
    INFERENIX_MODEL_QWEN4 = "/models/Qwen4-35B-A3B-UD-Q6_K_XL-00001-of-00002.gguf";
    INFERENIX_PREPARED_DIR_QWEN4 = "/packs/qwen4";
  };
};
```
