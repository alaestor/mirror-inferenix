---
include_toc: true
---

# Tested Models

Model sources, companion files, and best validated configurations across
InfereNix's launchers. InfereNix never downloads weights—acquire files directly
from the linked repositories and point `INFERENIX_MODEL_<FAMILY>` at the local
paths (see [`.env.template`](../.env.template) and
[`nix/USAGE.md`](../nix/USAGE.md)).

For full sweep tables, methodology, hardware specs, and verified SHA-256
checksums, see [`docs/benchmarks.md`](benchmarks.md).

## Best Validated Results

| Model | Quant | Launcher | Host / GPU | Best Decode | Best Prefill | Full Results |
| --- | --- | --- | --- | ---: | ---: | --- |
| Swift-Qwen4-35B-A3B | `GSQ-RCO-IQ3_S` | `qwen4` | `apc` (RX 7900 XTX 24 GiB, HIP) | **116.3 tok/s** | **2,538** (6.2K) / **3,075** (16K) | [Swift Qwen4 on `apc`](benchmarks.md#swift-qwen4-35b-a3b-gsq-rco-iq3_s-on-apc-strata-v0229-hip) |
| Swift-Qwen4-35B-A3B | `GSQ-RCO-IQ3_S` | `qwen4` | `armatus` (Quadro P5000 16 GiB, CUDA) | **54.1–55.0 tok/s** | 343 (4.5K) | [Qwen4 on `armatus`](benchmarks.md#qwen4-35b-a3b-on-armatus-quadro-p5000-16-gib-cuda-128) |
| Qwen4-35B-A3B | `UD-IQ4_XS` | `qwen4` | `apc` (RX 7900 XTX 24 GiB, HIP) | **109.0 tok/s** | **2,187** (5.4K) | [Qwen4 on `apc`](benchmarks.md#qwen4-35b-a3b-on-apc-rx-7900-xtx-24-gib-hip) |
| Qwen4-35B-A3B | `UD-IQ4_XS` | `qwen4` | `armatus` (Quadro P5000 16 GiB, CUDA) | **46.2 tok/s** | 324 (5.4K) | [Qwen4 on `armatus`](benchmarks.md#qwen4-35b-a3b-on-armatus-quadro-p5000-16-gib-cuda-128) |
| Qwen4-35B-A3B | `UD-Q6_K_XL` | `qwen4` | `armatus` (Quadro P5000 16 GiB, CUDA) | **32.3–38.2 tok/s** | 405–411 (4.5K) | [Qwen4 on `armatus`](benchmarks.md#qwen4-35b-a3b-on-armatus-quadro-p5000-16-gib-cuda-128) |
| Inkling-2-Mini | `UD-Q4_K_M` / `UD-Q4_K_XL` | `inkling2mini` (`maya-ik2`) | `apc` (RX 7900 XTX 24 GiB, HIP) | **101.1–105.6 tok/s** | **2,445** (`fp8`) / **4,179** (`fp16`) | [Inkling-2-Mini on `apc`](benchmarks.md#inkling-2-mini-on-apc-rx-7900-xtx-24-gib-hip) |
| Swift-1.5 Qwen3.8-Flash-Next | `GSQ-RCO-IQ3_S` | `qwen38` (`strata-flash`) | `apc` (RX 7900 XTX 24 GiB, HIP) | **53.3–54.7 tok/s** | **822** (6.2K) | [Qwen3.8 on `apc`](benchmarks.md#swift-15-qwen38-flash-next-on-apc-rx-7900-xtx-24-gib-hip) |
| Swift-1.5 Qwen3.8-Flash-Next | `GSQ-RCO-IQ3_S` | `qwen38` (`strata-flash`) | `armatus` (Quadro P5000 16 GiB, CUDA) | **20.5–20.8 tok/s** | 233 (6.2K) | [Qwen3.8 on `armatus`](benchmarks.md#swift-15-qwen38-flash-next-on-armatus-quadro-p5000-16-gib-cuda-128) |

## Model Sources & Companion Files

### Qwen4-35B-A3B (`qwen4` / `prepare-qwen4`)

Keep `--kv int8` (`INFERENIX_KV_QWEN4=int8`): independent 256K-context KLD
testing on `GSQ-RCO-IQ3_S` ([ISTA-DASLab#35](https://huggingface.co/ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF/discussions/35))
shows `q8_0/q8_0` retains 99.55% precision vs the BF16 floor while `q4_0/q4_0`
drops to 80.7%.

| Variant | Repository | Tested Quants / Files | Companion Inputs | Notes |
| --- | --- | --- | --- | --- |
| **Swift GSQ-RCO** *(fine-tune)* | [ukisai/Swift-Qwen4-35B-A3B-GSQ-RCO-GGUF](https://huggingface.co/ukisai/Swift-Qwen4-35B-A3B-GSQ-RCO-GGUF) | `Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_S-00001-of-00002.gguf`, `mmproj-Qwen4-35B-A3B-BF16.gguf` | PLE table (`INFERENIX_PLE_MODEL_QWEN4`): `ngram/Qwen4-35B-A3B-ngram-BF16.gguf` (or `-Q8_0.gguf`) from [ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF](https://huggingface.co/ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF) | Shard 1 embeds `blk.40` `Q4_K` MTP: set `INFERENIX_MTP_SOURCE_QWEN4="$INFERENIX_MODEL_QWEN4"` and `INFERENIX_USE_MTP_QWEN4=1`. Best on `apc`: `SPEC=3`, `SPEC_MIN_P=0.5`, `SPEC_COST=1`, `PREFILL=8192`. |
| **Unsloth UD** *(base)* | [unsloth/Qwen4-35B-A3B-GGUF](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF) | `UD-IQ4_XS` (2 shards), `UD-Q6_K_XL` (2 shards), `mmproj-BF16.gguf` | Optional MTP sidecar: `MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf` (same repo) | Keep both shards together for automatic PLE discovery. Pack the `Q8_0` sidecar with `INFERENIX_MTP_EXPERTS_QWEN4=iq4_nl` (`497 MiB` + `draft_vocab.bin`) to boost `UD-IQ4_XS` on both 24 GiB `apc` (**109.0 tok/s**) and 16 GiB `armatus` (**46.2 tok/s**); leave MTP off on `UD-Q6_K_XL`. |

### Inkling-2-Mini (`inkling2mini` / `inkling2mini-strata`)

| Variant | Repository | Tested Quants / Files | Companion Inputs | Notes |
| --- | --- | --- | --- | --- |
| **Unsloth UD** *(default, `maya-ik2`)* | [unsloth/Inkling-2-Mini-GGUF](https://huggingface.co/unsloth/Inkling-2-Mini-GGUF) | `Inkling-2-Mini-UD-Q4_K_M.gguf`, `Inkling-2-Mini-UD-Q4_K_XL.gguf`, `mmproj-BF16.gguf` | Optional BF16 draft: `mtp.safetensors` from [thinkingmachines/Inkling-2-Mini](https://huggingface.co/thinkingmachines/Inkling-2-Mini) | Fastest on `gfx1100` via `inkling2mini` (`maya-ik2`). Use `KV=fp16` for ~4.2K tok/s prefill or `KV=fp8` for ~164K context. Leave DSpark off on RDNA 3. |
| **Swift** *(fallback, `inkling2mini-strata`)* | [ukisai/Swift-Inkling-2-Mini-GGUF](https://huggingface.co/ukisai/Swift-Inkling-2-Mini-GGUF) | `Swift-Inkling-2-Mini-Q4_1.gguf`, `Swift-Inkling-2-Mini-Q4_K_M.gguf` | — | `maya-ik2` does not decode `Q4_1`/`Q4_K`/`Q5_0` experts; run these with `inkling2mini-strata`. |

### Qwen3.8 Flash-Next (`qwen38` / `prepare-qwen38`)

| Variant | Repository | Tested Quants / Files | Companion Inputs | Notes |
| --- | --- | --- | --- | --- |
| **Swift-1.5 GSQ-RCO** | [ukisai/Swift-1.5-Qwen3.8-Flash-Next-GSQ-RCO-GGUF](https://huggingface.co/ukisai/Swift-1.5-Qwen3.8-Flash-Next-GSQ-RCO-GGUF) | `IQ3_XXS` (2 shards), `IQ3_S` (2 shards), `mmproj-Swift-Qwen3.8-Flash-Next-BF16.gguf` | Optional `Q2_0` MTP draft pack from [robertkarl/UnbiasedStrataPacks](https://huggingface.co/robertkarl/UnbiasedStrataPacks) | Keep both shards in the same directory. On 24 GiB (`apc`), `IQ3_S` + `Q2_0` MTP via Strata `flash_next` `v0.2.29` (`k8v4`, `KV_RESIDENT=20480`, `Q6_PACKED=0`, `SPEC_COST=1`, `SPEC=4`, `VRAM_RESERVE_MIB=5120`, CPU vision) hits **53.3–54.7 tok/s** within `21.1 GiB` VRAM. On 16 GiB (`armatus`), the same `IQ3_S` stack with `VRAM_RESERVE_MIB=1024`, `STRATA_DENSE_F32=1`, and `STRATA_ADAPT_MID=0` hits **20.5–20.8 tok/s** exact (0 skipped experts). |

### Qwen3.6-35B-A3B (`qwen36`)

Supported by the `qwen36` launcher (`strata-poly`, direct foreground process)
for single-file GGUFs such as `UD-Q4_K_XL` and optional `mmproj`; no formal
benchmark sweep is recorded in [`docs/benchmarks.md`](benchmarks.md) yet.

### Qwen-Image-2.1-Turbo *(standalone `qwenimage21` or optional on `qwen4` / `qwen38`)*

Enabled via `INFERENIX_IMAGE_MODEL` (plus optional `_QWEN4`, `_QWEN38`, or
`_QWENIMAGE21` overrides):

- **Standalone (`qwenimage21`):** runs [`sd-server`](../pkgs/stable-diffusion-cpp/)
  without a chat LLM, exposing `GET /v1/models`, `POST /v1/images/generations`,
  and `POST /v1/images/edits` (plus an opt-in local web UI via `--ui` /
  `INFERENIX_IMAGE_UI=1`).
- **Alongside chat (`qwen4` / `qwen38`):** invokes `sd-cli` through Strata's
  `POST /v1/images/generations` endpoint.

Place the denoiser, VAE, and text encoder in one directory for automatic
sibling discovery (or set `INFERENIX_IMAGE_VAE` and `INFERENIX_IMAGE_LLM`
explicitly). Image editing (`/v1/images/edits`) also requires a Qwen3-VL-8B
vision `mmproj` via `INFERENIX_IMAGE_LLM_VISION` (or `--image-llm-vision`).

| Role | Repository | Expected filename(s) | Notes |
| --- | --- | --- | --- |
| **Denoiser** (`INFERENIX_IMAGE_MODEL`) | [unsloth/Qwen-Image-2.1-Turbo-GGUF](https://huggingface.co/unsloth/Qwen-Image-2.1-Turbo-GGUF) or [AtomicChat/Qwen-Image-2.1-Turbo-GGUF](https://huggingface.co/AtomicChat/Qwen-Image-2.1-Turbo-GGUF) | `qwen-image-2.1-turbo-Q4_K_M.gguf` (~4.2 GB), `-Q6_K.gguf` (~6.3 GB), `-Q8_0.gguf` (~7.6 GB), or AtomicChat `AD-Q4_K` / `AD-Q6_K` | Distributed under the **Qwen Research License** (non-commercial research; review upstream license terms before use). |
| **VAE** (`INFERENIX_IMAGE_VAE`) | [unsloth/Qwen-Image-2.1-FP8](https://huggingface.co/unsloth/Qwen-Image-2.1-FP8) | `qwen_image_2.1_vae_bf16.safetensors` (~0.7 GB) | Auto-discovered beside the denoiser GGUF. |
| **Text encoder** (`INFERENIX_IMAGE_LLM`) | [unsloth/Qwen3-VL-8B-Instruct-GGUF](https://huggingface.co/unsloth/Qwen3-VL-8B-Instruct-GGUF) or [AtomicChat/Qwen-Image-2.1-Turbo-Uncensored-GGUF](https://huggingface.co/AtomicChat/Qwen-Image-2.1-Turbo-Uncensored-GGUF) | `Qwen3-VL-8B-Instruct-UD-Q4_K_XL.gguf` (~5.1 GB), or AtomicChat `Qwen-Image-2.1-Turbo-Uncensored-AD-Q4_K.gguf` / `-AD-Q6_K.gguf` | Auto-discovered as `Qwen3-VL-8B-Instruct-UD-Q4_K_XL.gguf` beside the denoiser, or set `INFERENIX_IMAGE_LLM` explicitly. |
| **Vision `mmproj`** (`INFERENIX_IMAGE_LLM_VISION`) | Same repo as your text encoder (`unsloth/Qwen3-VL-8B-Instruct-GGUF` or `AtomicChat/Qwen-Image-2.1-Turbo-Uncensored-GGUF`) | `mmproj-BF16.gguf` / `mmproj-Qwen-Image-2.1-Turbo-Uncensored-BF16.gguf` (~1.2 GB) | Optional; required only for standalone `qwenimage21` `/v1/images/edits` (not needed for text-to-image). |
