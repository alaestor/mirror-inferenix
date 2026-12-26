---
include_toc: true
---

# Tested Models

Model sources, companion files, and best validated configurations across
InfereNix's launchers. InfereNix never downloads weights—acquire files directly
from the linked repositories and point `<family>.model` at the local
paths (see [`inferenix.toml.example`](../inferenix.toml.example) and
[`nix/USAGE.md`](../nix/USAGE.md)).

For the controlled Qwen4 and Qwen3.8 baseline, see [benchmark methodology](benchmark-methodology.md)
and [results](benchmarks.md#controlled-baseline-qwen4-v1-2026-12-15). The older
best-case tuning highlights below used different protocols and cannot be
ranked against the new baseline. For full sweep tables, hardware specs, and
verified SHA-256 checksums, see [`docs/benchmarks.md`](benchmarks.md).

## Historical tuning highlights

| Model | Quant | Launcher | Host / GPU | Best Decode | Best Prefill | Full Results |
| --- | --- | --- | --- | ---: | ---: | --- |
| Swift-Qwen4-35B-A3B | `GSQ-RCO-IQ3_S` | `qwen4` | `apc` (RX 7900 XTX 24 GiB, HIP) | **116.3 tok/s** | **2,538** (6.2K) / **3,075** (16K) | [Swift Qwen4 on `apc`](benchmarks.md#swift-qwen4-35b-a3b-gsq-rco-iq3_s-on-apc-strata-v0229-hip) |
| Swift-Qwen4-35B-A3B | `GSQ-RCO-IQ3_S` | `qwen4` | `armatus` (Quadro P5000 16 GiB, CUDA) | **54.1–55.0 tok/s** | 343 (4.5K) | [Qwen4 on `armatus`](benchmarks.md#qwen4-35b-a3b-on-armatus-quadro-p5000-16-gib-cuda-128) |
| Qwen4-35B-A3B | `UD-IQ4_XS` | `qwen4` | `apc` (RX 7900 XTX 24 GiB, HIP) | **109.0 tok/s** | **2,187** (5.4K) | [Qwen4 on `apc`](benchmarks.md#qwen4-35b-a3b-on-apc-rx-7900-xtx-24-gib-hip) |
| Qwen4-35B-A3B | `UD-IQ4_XS` | `qwen4` | `armatus` (Quadro P5000 16 GiB, CUDA) | **46.2 tok/s** | 324 (5.4K) | [Qwen4 on `armatus`](benchmarks.md#qwen4-35b-a3b-on-armatus-quadro-p5000-16-gib-cuda-128) |
| Qwen4-35B-A3B | `UD-Q6_K_XL` | `qwen4` | `armatus` (Quadro P5000 16 GiB, CUDA) | **32.3–38.2 tok/s** | 405–411 (4.5K) | [Qwen4 on `armatus`](benchmarks.md#qwen4-35b-a3b-on-armatus-quadro-p5000-16-gib-cuda-128) |
| Swift-1.5 Qwen3.8-Flash-Next | `GSQ-RCO-IQ3_S` | `qwen38` (`strata-flash`) | `apc` (RX 7900 XTX 24 GiB, HIP) | **53.3–54.7 tok/s** | **822** (6.2K) | [Qwen3.8 on `apc`](benchmarks.md#swift-15-qwen38-flash-next-on-apc-rx-7900-xtx-24-gib-hip) |
| Swift-1.5 Qwen3.8-Flash-Next | `GSQ-RCO-IQ3_S` | `qwen38` (`strata-flash`) | `armatus` (Quadro P5000 16 GiB, CUDA) | **20.5–20.8 tok/s** | 233 (6.2K) | [Qwen3.8 on `armatus`](benchmarks.md#swift-15-qwen38-flash-next-on-armatus-quadro-p5000-16-gib-cuda-128) |

## Model Sources & Companion Files

### Qwen4-35B-A3B (`qwen4` / `prepare-qwen4`)

Keep `--kv int8` (`qwen4.kv = "int8"`): independent 256K-context KLD
testing on `GSQ-RCO-IQ3_S` ([ISTA-DASLab#35](https://huggingface.co/ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF/discussions/35))
shows `q8_0/q8_0` retains 99.55% precision vs the BF16 floor while `q4_0/q4_0`
drops to 80.7%.

| Variant | Repository | Tested Quants / Files | Companion Inputs | Notes |
| --- | --- | --- | --- | --- |
| **Swift GSQ-RCO** *(fine-tune)* | [ukisai/Swift-Qwen4-35B-A3B-GSQ-RCO-GGUF](https://huggingface.co/ukisai/Swift-Qwen4-35B-A3B-GSQ-RCO-GGUF) | `Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_S-00001-of-00002.gguf`, `mmproj-Qwen4-35B-A3B-BF16.gguf` | PLE table (`qwen4.ple_model`): `ngram/Qwen4-35B-A3B-ngram-BF16.gguf` (or `-Q8_0.gguf`) from [ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF](https://huggingface.co/ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF) | Shard 1 embeds `blk.40` `Q4_K` MTP: set `qwen4.mtp_source` to the same path as `qwen4.model` and `qwen4.use_mtp = true`. Best on `apc`: `SPEC=3`, `SPEC_MIN_P=0.5`, `SPEC_COST=1`, `PREFILL=8192`. |
| **Unsloth UD** *(base)* | [unsloth/Qwen4-35B-A3B-GGUF](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF) | `UD-IQ4_XS` (2 shards), `UD-Q6_K_XL` (2 shards), `mmproj-BF16.gguf` | Optional MTP sidecar: `MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf` (same repo) | Keep both shards together for automatic PLE discovery. Pack the `Q8_0` sidecar with `qwen4.mtp_experts = "iq4_nl"` (`497 MiB` + `draft_vocab.bin`) to boost `UD-IQ4_XS` on both 24 GiB `apc` (**109.0 tok/s**) and 16 GiB `armatus` (**46.2 tok/s**); leave MTP off on `UD-Q6_K_XL`. |

### Qwen3.8 Flash-Next (`qwen38` / `prepare-qwen38`)

| Variant | Repository | Tested Quants / Files | Companion Inputs | Notes |
| --- | --- | --- | --- | --- |
| **Swift-1.5 GSQ-RCO** | [ukisai/Swift-1.5-Qwen3.8-Flash-Next-GSQ-RCO-GGUF](https://huggingface.co/ukisai/Swift-1.5-Qwen3.8-Flash-Next-GSQ-RCO-GGUF) | `IQ3_XXS` (2 shards), `IQ3_S` (2 shards), `mmproj-Swift-Qwen3.8-Flash-Next-BF16.gguf` | Optional `Q2_0` MTP draft pack from [robertkarl/UnbiasedStrataPacks](https://huggingface.co/robertkarl/UnbiasedStrataPacks) | Keep both shards in the same directory. On 24 GiB (`apc`), `IQ3_S` + `Q2_0` MTP via Strata `flash_next` `v0.2.29` (`k8v4`, `KV_RESIDENT=20480`, `Q6_PACKED=0`, `SPEC_COST=1`, `SPEC=4`, `VRAM_RESERVE_MIB=5120`, CPU vision) hits **53.3–54.7 tok/s** within `21.1 GiB` VRAM. On 16 GiB (`armatus`), the same `IQ3_S` stack with `VRAM_RESERVE_MIB=1024`, `STRATA_DENSE_F32=1`, and `STRATA_ADAPT_MID=0` hits **20.5–20.8 tok/s** exact (0 skipped experts). |

### Muse-Glimmer 1.5 30B (`muse15glimmer`)

[Abiray's uncensored GSQ-RCO IQ3_S GGUF](https://huggingface.co/Abiray/Muse-Glimmer-1.5-30B-GSQ-RCO-Uncensored-abliterated-GGUF)
loaded and generated tokens on APC with the Strata Glimmer backend, both without
a draft and with the Muse-Glimmer 1.5 Q8_0 DFlash draft. This was a short text
test through the backend's stdio interface; output quality, vision, sampled
HTTP serving, and long-context behavior were not validated.

### SOV-Omni-1-Mini (`sovomni1mini`)

[GGUF source](https://huggingface.co/lavendercomputing/SOV-Omni-1-Mini-GGUF):
start with the following two files (sizes in decimal GB).

| Role | Repository path | Size |
| --- | --- | ---: |
| Decoder | [`UD-IQ3_S/SOV-Omni-1-Mini-UD-IQ3_S.gguf`](https://huggingface.co/lavendercomputing/SOV-Omni-1-Mini-GGUF/blob/06cc9f53125ca98f21c28a899680888a2ce0044b/UD-IQ3_S/SOV-Omni-1-Mini-UD-IQ3_S.gguf) | 13.76 GB |
| Audio encoder/projector | [`mmproj-SOV-Omni-1-Mini-F16.gguf`](https://huggingface.co/lavendercomputing/SOV-Omni-1-Mini-GGUF/blob/06cc9f53125ca98f21c28a899680888a2ce0044b/mmproj-SOV-Omni-1-Mini-F16.gguf) | 1.38 GB |

Keep both files together or give the projector path explicitly:

```toml
[sovomni1mini]
model = "~/Downloads/SOV-Omni-1-Mini/UD-IQ3_S/SOV-Omni-1-Mini-UD-IQ3_S.gguf"
mmproj = "~/Downloads/SOV-Omni-1-Mini/mmproj-SOV-Omni-1-Mini-F16.gguf"
```

The smaller Q8_0 projector is an opt-in alternative; set `mmproj` to its
local path. The F16 projector is the publisher's recommendation. The two
recommended files total about 14.1 GiB before KV cache, compute buffers, and
driver overhead. On APC's 24 GiB RX 7900 XTX, the default configuration
peaked at 19.91 GiB of total GPU memory during the
[text and audio pilot](benchmarks.md#sov-omni-1-mini-pilot-apc-2026-12-21).
On a smaller GPU, reduce `ctx`, set `mmproj_offload = false`, or limit
`gpu_layers`.

```sh
nix run .#sovomni1mini
curl --fail http://127.0.0.1:8080/health
```

No preparation step is needed. The runner defaults to HIP (gfx1100), an 8192
token context, F16 KV, a single slot and greedy decoding. The publisher's audio
patch is required for its GGUF projector; plain Gemma 4 support only establishes
decoder compatibility. [Salesforce's original checkpoint](https://huggingface.co/salesforce-sovereign-intelligence/SOV-Omni-1-Mini)
also supports vLLM and Transformers, but its BF16 weights need much more memory
and those are not established alternatives for this GGUF pair. For vLLM,
[IteraCompute's MXFP4 checkpoint](https://huggingface.co/IteraCompute/SOV-Omni-1-Mini-MXFP4)
is a different 18.4 GiB weight format advertised for NVIDIA and AMD Instinct;
its compatibility and performance on RDNA3 remain unverified. The IQ3_S
quant's output quality has not been evaluated.

Send 16 kHz mono WAV as a base64 `input_audio` part in
`POST /v1/chat/completions`. For direct answers, send
`"chat_template_kwargs": {"enable_thinking": false}` in the request body.
The model accepts English speech and text, returning text or tool calls,
not synthesized audio.

### Qwen-Image-2.1-Turbo *(standalone `qwenimage21` or optional on `qwen4` / `qwen38`)*

Enabled via `images.model` (or a `qwen4.images.model` / `qwen38.images.model` override):

- **Standalone (`qwenimage21`):** runs [`sd-server`](../pkgs/stable-diffusion-cpp/)
  without a chat LLM, exposing `GET /v1/models`, `POST /v1/images/generations`,
  and `POST /v1/images/edits` (plus an opt-in local web UI via `--ui` /
  `qwenimage21.ui = true`).
- **Alongside chat (`qwen4` / `qwen38`):** invokes `sd-cli` through Strata's
  `POST /v1/images/generations` endpoint.

Place the denoiser, VAE, and text encoder in one directory for automatic
sibling discovery (or set `images.vae` and `images.llm`
explicitly). Image editing (`/v1/images/edits`) also requires a Qwen3-VL-8B
vision `mmproj` via `images.llm_vision` (or `--image-llm-vision`).

| Role | Repository | Expected filename(s) | Notes |
| --- | --- | --- | --- |
| **Denoiser** (`images.model`) | [unsloth/Qwen-Image-2.1-Turbo-GGUF](https://huggingface.co/unsloth/Qwen-Image-2.1-Turbo-GGUF) or [AtomicChat/Qwen-Image-2.1-Turbo-GGUF](https://huggingface.co/AtomicChat/Qwen-Image-2.1-Turbo-GGUF) | `qwen-image-2.1-turbo-Q4_K_M.gguf` (~4.2 GB), `-Q6_K.gguf` (~6.3 GB), `-Q8_0.gguf` (~7.6 GB), or AtomicChat `AD-Q4_K` / `AD-Q6_K` | Distributed under the **Qwen Research License** (non-commercial research; review upstream license terms before use). |
| **VAE** (`images.vae`) | [unsloth/Qwen-Image-2.1-FP8](https://huggingface.co/unsloth/Qwen-Image-2.1-FP8) | `qwen_image_2.1_vae_bf16.safetensors` (~0.7 GB) | Auto-discovered beside the denoiser GGUF. |
| **Text encoder** (`images.llm`) | [unsloth/Qwen3-VL-8B-Instruct-GGUF](https://huggingface.co/unsloth/Qwen3-VL-8B-Instruct-GGUF) or [AtomicChat/Qwen-Image-2.1-Turbo-Uncensored-GGUF](https://huggingface.co/AtomicChat/Qwen-Image-2.1-Turbo-Uncensored-GGUF) | `Qwen3-VL-8B-Instruct-UD-Q4_K_XL.gguf` (~5.1 GB), or AtomicChat `Qwen-Image-2.1-Turbo-Uncensored-AD-Q4_K.gguf` / `-AD-Q6_K.gguf` | Auto-discovered as `Qwen3-VL-8B-Instruct-UD-Q4_K_XL.gguf` beside the denoiser, or set `images.llm` explicitly. |
| **Vision `mmproj`** (`images.llm_vision`) | Same repo as your text encoder (`unsloth/Qwen3-VL-8B-Instruct-GGUF` or `AtomicChat/Qwen-Image-2.1-Turbo-Uncensored-GGUF`) | `mmproj-BF16.gguf` / `mmproj-Qwen-Image-2.1-Turbo-Uncensored-BF16.gguf` (~1.2 GB) | Optional; required only for standalone `qwenimage21` `/v1/images/edits` (not needed for text-to-image). |
