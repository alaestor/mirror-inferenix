"""Single source of truth for inferenix.toml configuration schema.

Every runner setting is declared here once. This schema drives:
  - Runtime TOML loading, type checking, and CLI/section resolution
  - Generated inferenix.toml.example template
  - Generated docs/config.md reference documentation
"""

from __future__ import annotations

from dataclasses import dataclass
from typing import Any


@dataclass(frozen=True)
class FieldSpec:
    name: str
    kind: str  # "str", "path", "int", "float", "bool", "str_list", "int_or_str", "effort"
    doc: str
    default: Any = None
    example: Any = None
    choices: tuple[str | int, ...] = ()
    cli: str = ""
    min_value: int | float | None = None
    max_value: int | float | None = None
    notes: str = ""
    # For template rendering: whether to emit uncommented by default
    uncommented: bool = False


@dataclass(frozen=True)
class SectionSpec:
    name: str
    title: str
    doc: str
    fields: tuple[FieldSpec, ...]
    inherits: tuple[str, ...] = ()
    allow_images_override: bool = False


SHARED_FIELDS: tuple[FieldSpec, ...] = (
    FieldSpec(
        name="host",
        kind="str",
        default="127.0.0.1",
        uncommented=True,
        cli="--host",
        doc="Bind address for the HTTP server (loopback by default).",
    ),
    FieldSpec(
        name="port",
        kind="int",
        default=8080,
        min_value=1,
        max_value=65535,
        uncommented=True,
        cli="--port",
        doc="TCP port for the HTTP server.",
    ),
    FieldSpec(
        name="gpu",
        kind="str",
        example="gfx1100",
        cli="--gpu",
        doc="Native scripts only: override auto-detected AMD GPU target (e.g. `gfx1100`, `gfx1201`).",
    ),
    FieldSpec(
        name="ctx",
        kind="int",
        example=8192,
        min_value=1,
        cli="--ctx",
        doc="Context window in tokens (family sections supply validated defaults).",
    ),
    FieldSpec(
        name="kv",
        kind="str",
        example="int8",
        doc="KV cache format (family-specific, e.g. `int8`, `k8v4`, `q8_0`, `fp8`).",
    ),
    FieldSpec(
        name="threads",
        kind="int",
        example=4,
        min_value=1,
        doc="CPU worker thread count for server/pool workers.",
    ),
    FieldSpec(
        name="model_name",
        kind="str",
        example="qwen4-35b-a3b-iq4xs",
        cli="--model-name",
        doc="Model ID advertised via `/v1/models` (lowercase ASCII slug without spaces or colons).",
    ),
    FieldSpec(
        name="allowed_hosts",
        kind="str_list",
        default=(),
        example=["host1.example.com", "host2.example.com"],
        cli="--allowed-hosts",
        doc="Optional HTTP `Host` header allowlist for Strata's HTTP server.",
    ),
    FieldSpec(
        name="temperature",
        kind="float",
        example=0.8,
        min_value=0.0,
        doc="Default sampling temperature (Qwen).",
    ),
    FieldSpec(
        name="top_p",
        kind="float",
        example=0.95,
        min_value=0.0,
        max_value=1.0,
        doc="Default nucleus sampling `top_p`.",
    ),
    FieldSpec(
        name="top_k",
        kind="int",
        example=40,
        min_value=0,
        doc="Default `top_k` sampling cutoff.",
    ),
    FieldSpec(
        name="min_p",
        kind="float",
        example=0.05,
        min_value=0.0,
        max_value=1.0,
        doc="Default `min_p` sampling threshold.",
    ),
)

IMAGES_FIELDS: tuple[FieldSpec, ...] = (
    FieldSpec(
        name="enabled",
        kind="bool",
        default=True,
        doc="Set to `false` inside `[qwen4.images]` or `[qwen38.images]` to disable shared `[images]` for that family.",
    ),
    FieldSpec(
        name="model",
        kind="path",
        example="~/Downloads/qwen-image/qwen-image-2.1-turbo-Q4_K_M.gguf",
        cli="--image-model",
        doc="Path to local Qwen-Image-2.1-Turbo denoiser GGUF.",
    ),
    FieldSpec(
        name="vae",
        kind="path",
        example="~/Downloads/qwen-image/qwen_image_2.1_vae_bf16.safetensors",
        cli="--image-vae",
        doc="Path to `qwen_image_2.1_vae_bf16.safetensors` (auto-discovered beside `model` if omitted).",
    ),
    FieldSpec(
        name="llm",
        kind="path",
        example="~/Downloads/qwen-image/Qwen3-VL-8B-Instruct-UD-Q4_K_XL.gguf",
        cli="--image-llm",
        doc="Path to Qwen3-VL-8B text encoder GGUF (auto-discovered beside `model` if omitted).",
    ),
    FieldSpec(
        name="llm_vision",
        kind="path",
        example="~/Downloads/qwen-image/mmproj-BF16.gguf",
        cli="--image-llm-vision",
        doc="Optional Qwen3-VL-8B vision mmproj GGUF (used by standalone `qwenimage21` for `/v1/images/edits`).",
    ),
    FieldSpec(
        name="model_name",
        kind="str",
        default="qwen-image-2.1-turbo",
        cli="--image-model-name",
        doc="Image model ID reported by `/v1/models` and accepted by `/v1/images/generations`.",
    ),
    FieldSpec(
        name="gpu_policy",
        kind="str",
        default="auto",
        choices=("auto", "keep", "shrink", "unload"),
        cli="--image-gpu-policy",
        doc="GPU handoff policy when sharing a GPU with `qwen4`/`qwen38` (`shrink` is NVIDIA CUDA only).",
    ),
    FieldSpec(
        name="reload",
        kind="str",
        default="lazy",
        choices=("lazy", "eager"),
        cli="--image-reload",
        doc="When to reload the chat LLM after `unload` image generation (`qwen4`/`qwen38`).",
    ),
    FieldSpec(
        name="offload",
        kind="bool",
        default=True,
        cli="--image-offload / --no-image-offload",
        doc="Pass `--offload-to-cpu` to stage weights via RAM (disable to keep all weights in VRAM on 24 GiB+ GPUs).",
    ),
    FieldSpec(
        name="mmap",
        kind="bool",
        default=True,
        cli="--image-mmap / --no-image-mmap",
        doc="Pass `--mmap` to memory-map GGUF weights from page cache (saves ~8 GiB anonymous RAM).",
    ),
    FieldSpec(
        name="vae_tiling",
        kind="bool",
        default=None,
        example=False,
        cli="--image-vae-tiling / --no-image-vae-tiling",
        doc="Pass `--vae-tiling --vae-tile-overlap 0.25` (defaults to `true` on Vulkan, `false` on HIP/CUDA; needed for 1024x1024 on 16 GiB CUDA).",
    ),
    FieldSpec(
        name="max_side",
        kind="int",
        default=2048,
        min_value=256,
        max_value=2048,
        doc="Longest-side limit for Strata generation (`qwen4`/`qwen38`). Requests with sides from 256 to 2048 are proportionally reduced to fit, then rounded to multiples of 32. The limit is rounded down; aspect ratios requiring a side below 256 are rejected. Not used by standalone `qwenimage21`.",
    ),
    FieldSpec(
        name="out_dir",
        kind="path",
        example="~/Pictures/inferenix",
        doc="Optional directory to retain generated PNGs (`qwen4`/`qwen38`).",
    ),
)

QWEN4_FIELDS: tuple[FieldSpec, ...] = (
    FieldSpec(
        name="model",
        kind="path",
        example="~/Downloads/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf",
        doc="Path to Qwen4 shard 1 GGUF (keep both shards together in the same directory).",
    ),
    FieldSpec(
        name="ple_model",
        kind="path",
        example="~/Downloads/Qwen4-35B-A3B-ngram-BF16.gguf",
        doc="Standalone n-gram PLE GGUF (auto-derived from `*-00001-of-00002.gguf` if omitted).",
    ),
    FieldSpec(
        name="prepared_dir",
        kind="path",
        default="~/.local/share/inferenix/qwen4",
        doc="Directory containing prepared `trunk40.gguf`, `pack/`, and optional `mtp/` or `dflash2/`.",
    ),
    FieldSpec(
        name="model_name",
        kind="str",
        default="qwen4-35b-a3b",
        cli="--model-name",
        doc="Served API model ID.",
    ),
    FieldSpec(
        name="ctx",
        kind="int",
        default=180224,
        min_value=1,
        doc="Context window in tokens.",
    ),
    FieldSpec(
        name="kv",
        kind="str",
        default="int8",
        doc="KV cache format.",
    ),
    FieldSpec(
        name="prefill",
        kind="int_or_str",
        default=2048,
        doc="Prefill batch size (integer tokens, e.g. `2048`, `4096`, `8192`, or `auto`).",
    ),
    FieldSpec(
        name="ple_io",
        kind="str",
        default="direct",
        choices=("direct", "mmap"),
        doc="I/O mode for n-gram PLE table reads.",
    ),
    FieldSpec(
        name="spec",
        kind="int",
        default=None,
        example=5,
        min_value=1,
        doc="Speculative decoding draft window (defaults to `5` when DFlash2 is active, `4` otherwise).",
    ),
    FieldSpec(
        name="mtp_source",
        kind="path",
        example="~/Downloads/Qwen4-35B-A3B-MTP.gguf",
        doc="Optional MTP source for `prepare-qwen4` (shard 1 for embedded `blk.40`, standalone GGUF, or `.safetensors`).",
    ),
    FieldSpec(
        name="mtp_experts",
        kind="str",
        default=None,
        example="iq4_nl",
        choices=("native", "iq4_nl", "q4_0", "q8_0"),
        doc="Expert quantization for `prepare-qwen4` MTP conversion (defaults to `native` for GGUF, `q8_0` for safetensors).",
    ),
    FieldSpec(
        name="use_mtp",
        kind="bool",
        default=False,
        doc="Enable MTP speculative decoding from `prepared_dir/mtp/` (ignored if DFlash2 is active).",
    ),
    FieldSpec(
        name="spec_min_p",
        kind="float",
        example=0.5,
        min_value=0.0,
        max_value=1.0,
        doc="Optional `--spec-min-p` threshold when `use_mtp = true`.",
    ),
    FieldSpec(
        name="dflash2_source",
        kind="path",
        example="~/Downloads/Qwen4-35B-A3B-Dflash2",
        doc="Optional DFlash2 source for `prepare-qwen4` (HF directory with `model.safetensors` + `config.json`, or a `.pack` file).",
    ),
    FieldSpec(
        name="dflash2_model",
        kind="path",
        example="~/.local/share/inferenix/qwen4/dflash2/dflash2.pack",
        doc="Explicit DFlash2 `.pack` path (enables DFlash2 unless `use_dflash2 = false`).",
    ),
    FieldSpec(
        name="use_dflash2",
        kind="bool",
        default=None,
        example=True,
        doc="Enable DFlash2 block drafter (replaces MTP when active).",
    ),
    FieldSpec(
        name="draft_conf",
        kind="float",
        default=0.5,
        min_value=0.0,
        max_value=1.0,
        doc="Confidence threshold (`--draft-conf`) for DFlash2.",
    ),
    FieldSpec(
        name="spec_cost",
        kind="bool",
        default=False,
        doc="Set `STRATA_SPEC_COST=1` for cost-aware speculative tree gating.",
    ),
    FieldSpec(
        name="rdna23",
        kind="bool",
        default=True,
        doc="Enable `STRATA_RDNA23=1` on AMD HIP (RX 7900 XT/XTX & RX 6700 XT); ignored on CUDA.",
    ),
    FieldSpec(
        name="rdna23_exact",
        kind="bool",
        default=False,
        doc="Set `STRATA_RDNA23_EXACT=1` when `rdna23 = true` (skips chunked-GDN prefill fastpath for closer switch-off numerics).",
    ),
    FieldSpec(
        name="memory_max",
        kind="str",
        default="48G",
        doc="Systemd user-service cgroup `MemoryMax` cap (e.g. `48G`, `60G`, or `infinity`/`none`/`off` to disable).",
    ),
    FieldSpec(
        name="ram_cap_gib",
        kind="int",
        default=None,
        example=40,
        min_value=0,
        doc="Strata `--resident-budget-gib` limit (`0` or omitted leaves auto-sized; keep below `memory_max`).",
    ),
    FieldSpec(
        name="ram_headroom_gib",
        kind="float",
        default=None,
        example=4.0,
        min_value=0.0,
        doc="Strata `STRATA_RESIDENT_HEADROOM_GIB` kept free from available RAM (defaults to Strata's `4.0` GiB; `0` disables headroom).",
    ),
    FieldSpec(
        name="vram_reserve_mib",
        kind="int",
        default=1024,
        min_value=0,
        doc="VRAM headroom reserved by `--vram-reserve-mib`.",
    ),
    FieldSpec(
        name="conversation_cache_mib",
        kind="int",
        default=None,
        example=2048,
        min_value=0,
        doc="Optional `--conversation-cache-mib` size (`0` leaves engine default).",
    ),
    FieldSpec(
        name="mmproj",
        kind="path",
        example="~/Downloads/Qwen4-35B-A3B-mmproj-BF16.gguf",
        doc="Optional vision projector GGUF for CPU `strata-vision` (0 VRAM).",
    ),
    FieldSpec(
        name="vision_tokens",
        kind="int",
        default=300,
        min_value=1,
        doc="Maximum vision tokens per image.",
    ),
    FieldSpec(
        name="vision_threads",
        kind="int",
        default=None,
        example=4,
        min_value=1,
        doc="CPU thread count for `strata-vision` (defaults to `threads` or `4`).",
    ),
)

QWEN38_FIELDS: tuple[FieldSpec, ...] = (
    FieldSpec(
        name="model",
        kind="path",
        example="~/Downloads/Qwen3.8-Flash-Next-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf",
        doc="Path to Qwen3.8 Flash-Next shard 1 GGUF (keep both shards together).",
    ),
    FieldSpec(
        name="prepared_dir",
        kind="path",
        default="~/.local/share/unbiased-strata/qwen38",
        doc="Directory containing prepared `pack/` and optional `mtp/`.",
    ),
    FieldSpec(
        name="model_name",
        kind="str",
        default="qwen3.8-flash-next",
        cli="--model-name",
        doc="Served API model ID.",
    ),
    FieldSpec(
        name="ctx",
        kind="int",
        default=8192,
        min_value=1,
        doc="Context window in tokens.",
    ),
    FieldSpec(
        name="kv",
        kind="str",
        default="k8v4",
        doc="KV cache format.",
    ),
    FieldSpec(
        name="kv_resident",
        kind="int",
        default=20480,
        min_value=0,
        doc="KV cells kept resident in VRAM (`0` keeps full context in VRAM).",
    ),
    FieldSpec(
        name="prefill",
        kind="int_or_str",
        default="auto",
        doc="Prefill batch size (`auto` or integer tokens).",
    ),
    FieldSpec(
        name="ple_io",
        kind="str",
        default="direct",
        choices=("direct", "mmap"),
        doc="I/O mode for PLE reads.",
    ),
    FieldSpec(
        name="spec",
        kind="int",
        default=4,
        min_value=1,
        doc="Speculative decoding draft window.",
    ),
    FieldSpec(
        name="mtp_source",
        kind="path",
        example="/path/to/draft-tensors",
        doc="Optional MTP source for `prepare-qwen38` (packed `Q2_0` GGUF or BF16 tensor directory with `mtp-manifest.json`).",
    ),
    FieldSpec(
        name="use_mtp",
        kind="bool",
        default=True,
        doc="Enable MTP speculative decoding from `prepared_dir/mtp/` when present.",
    ),
    FieldSpec(
        name="spec_min_p",
        kind="float",
        example=0.5,
        min_value=0.0,
        max_value=1.0,
        doc="Optional `--spec-min-p` threshold when `use_mtp = true`.",
    ),
    FieldSpec(
        name="spec_cost",
        kind="bool",
        default=True,
        doc="Set `STRATA_SPEC_COST=1` for cost-aware MTP windowing.",
    ),
    FieldSpec(
        name="q6_packed",
        kind="bool",
        default=False,
        doc="Set `STRATA_Q6_PACKED` (`false` saves ~710 MiB VRAM for hot experts).",
    ),
    FieldSpec(
        name="memory_max",
        kind="str",
        default="48G",
        doc="Systemd user-service cgroup `MemoryMax` cap (e.g. `48G`, `60G`, or `infinity`/`none`/`off` to disable).",
    ),
    FieldSpec(
        name="ram_cap_gib",
        kind="int",
        default=40,
        min_value=0,
        doc="Strata `--resident-budget-gib` limit (`0` disables cap; keep below `memory_max`).",
    ),
    FieldSpec(
        name="ram_headroom_gib",
        kind="float",
        default=None,
        example=4.0,
        min_value=0.0,
        doc="Strata `STRATA_RESIDENT_HEADROOM_GIB` kept free from available RAM (defaults to Strata's `4.0` GiB; `0` disables headroom).",
    ),
    FieldSpec(
        name="vram_reserve_mib",
        kind="int",
        default=5120,
        min_value=0,
        doc="VRAM headroom reserved by `--vram-reserve-mib`.",
    ),
    FieldSpec(
        name="conversation_cache_mib",
        kind="int",
        default=512,
        min_value=0,
        doc="Conversation KV cache size in MiB (`0` leaves engine default).",
    ),
    FieldSpec(
        name="mmproj",
        kind="path",
        example="~/Downloads/Qwen3.8-Flash-Next-vision-mmproj-BF16.gguf",
        doc="Optional vision projector GGUF for CPU `strata-vision` (0 VRAM).",
    ),
    FieldSpec(
        name="vision_tokens",
        kind="int",
        default=1024,
        min_value=1,
        doc="Maximum vision tokens per image.",
    ),
    FieldSpec(
        name="vision_threads",
        kind="int",
        default=None,
        example=4,
        min_value=1,
        doc="CPU thread count for `strata-vision` (defaults to `threads` or `4`).",
    ),
)

QWENIMAGE21_FIELDS: tuple[FieldSpec, ...] = (
    FieldSpec(
        name="steps",
        kind="int",
        default=8,
        min_value=1,
        cli="--steps",
        doc="Default sampling steps (8 uses Qwen-Image-2.1-Turbo sigmas).",
    ),
    FieldSpec(
        name="width",
        kind="int",
        default=1024,
        min_value=1,
        cli="--width",
        doc="Default output image width in pixels.",
    ),
    FieldSpec(
        name="height",
        kind="int",
        default=1024,
        min_value=1,
        cli="--height",
        doc="Default output image height in pixels.",
    ),
    FieldSpec(
        name="ui",
        kind="bool",
        default=False,
        cli="--ui / --no-ui",
        doc="Serve the bundled local web UI (`frontends/qwenimage21/index.html`) at `/`.",
    ),
)

MUSE15GLIMMER_FIELDS: tuple[FieldSpec, ...] = (
    FieldSpec(name="model_name", kind="str", default="muse-glimmer-1.5-30b", cli="--model-name",
              doc="Served API model ID."),
    FieldSpec(
        name="model", kind="path", cli="--model",
        example="~/ai-models/muse-glimmer/AtomicChat/Muse-Glimmer-1.5-30B-Uncensored-IQ4_XS.gguf",
        doc="Local Muse-Glimmer 1.5 30B GGUF (required).",
    ),
    FieldSpec(
        name="draft", kind="path", cli="--draft",
        example="~/ai-models/muse-glimmer/AtomicChat/dflash-Muse-Glimmer-1.5-30B-Q8_0.gguf",
        doc="Optional DFlash draft GGUF for speculative decoding (`Q8_0` recommended on 24 GiB GPUs).",
    ),
    FieldSpec(
        name="mmproj", kind="path", cli="--mmproj",
        example="~/ai-models/muse-glimmer/AtomicChat/mmproj-Muse-Glimmer-1.5-30B-Uncensored-BF16.gguf",
        doc="Optional vision projector GGUF.",
    ),
    FieldSpec(
        name="ctx", kind="int", default=131072, min_value=1, cli="--ctx",
        doc="Context window in tokens (`--ctx`).",
    ),
    FieldSpec(
        name="kv", kind="str", default="q8_0",
        choices=("auto", "fp16", "q8_0", "q5_0", "q4_0", "q4_1", "nvfp4", "int8"),
        cli="--kv",
        doc="Global KV cache format (`int8` is an alias for `q8_0`).",
    ),
    FieldSpec(
        name="kv_swa", kind="str", default="auto",
        choices=("auto", "fp16", "q8_0", "int8"),
        cli="--kv-swa",
        doc="Sliding-window KV cache format (`int8` is an alias for `q8_0`).",
    ),
    FieldSpec(
        name="draft_k", kind="int", default=15, choices=(4, 7, 8, 15), cli="--draft-k",
        doc="Speculative draft block size when `draft` is set.",
    ),
    FieldSpec(
        name="parallel", kind="int", default=1, min_value=1, cli="--parallel",
        doc="Maximum concurrent sequences (`--parallel`).",
    ),
    FieldSpec(
        name="prefill_chunk", kind="int", default=1024, min_value=1, cli="--prefill-chunk",
        doc="Prefill chunk size in tokens.",
    ),
    FieldSpec(
        name="host_selector", kind="str", default="auto", choices=("auto", "0", "1"), cli="--host-selector",
        doc="Keep DFlash selector tables on host RAM (`1`), device (`0`), or auto.",
    ),
    FieldSpec(
        name="suffix", kind="str", default="0", choices=("auto", "0", "1"), cli="--suffix",
        doc="Suffix speculative decoding mode.",
    ),
    FieldSpec(
        name="prefill_fp8", kind="str", default="auto", choices=("auto", "0", "1"), cli="--prefill-fp8",
        doc="FP8 prefill mode.",
    ),
    FieldSpec(
        name="vision_mode", kind="str", default="auto", choices=("auto", "cpu", "gpu"), cli="--vision-mode",
        doc="Vision encoder execution mode when `mmproj` is set.",
    ),
    FieldSpec(
        name="mmproj_ram", kind="bool", default=False, cli="--mmproj-ram / --no-mmproj-ram",
        doc="Keep vision projector weights in host RAM.",
    ),
)

SOVOMNI1MINI_FIELDS: tuple[FieldSpec, ...] = (
    FieldSpec(
        name="model", kind="path", cli="--model",
        example="~/Downloads/SOV-Omni-1-Mini/SOV-Omni-1-Mini-UD-IQ3_S.gguf",
        doc="Local SOV-Omni-1-Mini decoder GGUF (required).",
    ),
    FieldSpec(
        name="mmproj", kind="path", cli="--mmproj",
        example="~/Downloads/SOV-Omni-1-Mini/mmproj-SOV-Omni-1-Mini-F16.gguf",
        doc="Required audio encoder/projector GGUF; defaults to the F16 mmproj beside the decoder.",
    ),
    FieldSpec(
        name="model_name", kind="str", default="sov-omni-1-mini",
        cli="--model-name", doc="Served API model ID.",
    ),
    FieldSpec(
        name="ctx", kind="int", default=8192, min_value=1, cli="--ctx",
        doc="Context window in tokens for the single server slot.",
    ),
    FieldSpec(
        name="kv", kind="str", default="f16", choices=("f16", "q8_0", "q4_0", "int8"),
        cli="--kv", doc="Key and value cache format (int8 is an alias for q8_0).",
    ),
    FieldSpec(
        name="gpu_layers", kind="int", example=32, min_value=0, cli="--gpu-layers",
        doc="Number of decoder layers to offload (omitted offloads all; 0 keeps them on CPU).",
    ),
    FieldSpec(
        name="mmproj_offload", kind="bool", default=True,
        cli="--mmproj-offload / --no-mmproj-offload",
        doc="Offload the audio encoder/projector to GPU; disable to save VRAM.",
    ),
    FieldSpec(
        name="temperature", kind="float", default=0.0, min_value=0.0, cli="--temperature",
        doc="Default sampling temperature (greedy for voice-agent use).",
    ),
)


NEMOCHONKNANO_FIELDS: tuple[FieldSpec, ...] = (
    FieldSpec(
        name="model", kind="path", cli="--model",
        example="~/ai-models/nemochonknano/unsloth/NemoChonk-Nano-95B-A7B-Preview-UD-Q4_K_XL-00001-of-00002.gguf",
        doc="Local NemoChonk Nano GGUF (required; specify a shard for split GGUFs).",
    ),
    FieldSpec(name="mmproj", kind="path", cli="--mmproj",
              example="~/ai-models/nemochonknano/unsloth/mmproj-BF16.gguf",
              doc="Optional local Pixtral vision projector GGUF."),
    FieldSpec(name="mtp", kind="path", cli="--mtp",
              example="~/ai-models/nemochonknano/unsloth/mtp-NemoChonk-Nano-95B-A7B-Preview-Q8_0.gguf",
              doc="Optional local MTP GGUF; setting it enables speculative decoding."),
    FieldSpec(name="mtp_depth", kind="int", default=3, min_value=1, max_value=5, cli="--mtp-depth",
              doc="Maximum MTP draft depth; the backend adapts it by default."),
    FieldSpec(name="model_name", kind="str", default="nemochonknano-q4", cli="--model-name",
              doc="Served API model ID."),
    FieldSpec(name="ctx", kind="int", default=131072, min_value=1, cli="--ctx",
              doc="Context window in tokens. The short-code preview did not fill this window."),
    FieldSpec(name="kv", kind="str", default="q8_0", choices=("bf16", "q8_0", "q4_0", "int8"),
              cli="--kv", doc="DSA KV format (int8 aliases q8_0)."),
    FieldSpec(name="vram_experts_gib", kind="float", default=6.0, min_value=-1.0,
              cli="--vram-experts-gib", doc="GPU expert cache target in GiB; -1 fills automatically."),
    FieldSpec(name="vram_reserve_gib", kind="float", default=8.5, min_value=0.0,
              cli="--vram-reserve-gib", doc="Backend VRAM reserve in GiB."),
    FieldSpec(name="temperature", kind="float", default=1.0, min_value=0.0, cli="--temperature",
              doc="Default sampling temperature."),
    FieldSpec(name="top_p", kind="float", default=1.0, min_value=0.0, max_value=1.0,
              cli="--top-p", doc="Default nucleus sampling cutoff."),
    FieldSpec(name="min_p", kind="float", default=0.005, min_value=0.0, max_value=1.0,
              cli="--min-p", doc="Default min-p sampling threshold."),
    FieldSpec(name="memory_max", kind="str", default="48G", cli="--memory-max",
              doc="Systemd user service memory limit; swap is disabled."),
)

SECTIONS: tuple[SectionSpec, ...] = (
    SectionSpec(
        name="shared",
        title="Shared defaults (`[shared]`)",
        doc="Base settings inherited by all model families unless overridden in the family section or on the CLI.",
        fields=SHARED_FIELDS,
    ),
    SectionSpec(
        name="images",
        title="Qwen-Image-2.1-Turbo (`[images]`)",
        doc=(
            "Shared image generation settings used by `qwen4`, `qwen38`, and standalone `qwenimage21`. "
            "Override per family in `[qwen4.images]`, `[qwen38.images]`, or `[qwenimage21]`."
        ),
        fields=IMAGES_FIELDS,
    ),
    SectionSpec(
        name="qwen4",
        title="Qwen4 35B-A3B (`[qwen4]`)",
        doc="Settings for `qwen4` and `prepare-qwen4` (Strata `q4_lite`). Inherits `[shared]` and `[images]` (override via `[qwen4.images]`).",
        fields=QWEN4_FIELDS,
        inherits=("shared",),
        allow_images_override=True,
    ),
    SectionSpec(
        name="qwen38",
        title="Qwen3.8 Flash-Next (`[qwen38]`)",
        doc="Settings for `qwen38` and `prepare-qwen38` (Strata `flash`). Inherits `[shared]` and `[images]` (override via `[qwen38.images]`).",
        fields=QWEN38_FIELDS,
        inherits=("shared",),
        allow_images_override=True,
    ),
    SectionSpec(
        name="qwenimage21",
        title="Standalone Qwen-Image-2.1-Turbo (`[qwenimage21]`)",
        doc="Settings for standalone `qwenimage21` (`sd-server`). Inherits `[shared]` and `[images]`.",
        fields=QWENIMAGE21_FIELDS,
        inherits=("shared", "images"),
    ),
    SectionSpec(
        name="nemochonknano",
        title="NemoChonk Nano 95B-A7B (`[nemochonknano]`)",
        doc="Standalone Strata HIP native GGUF text server. Inherits `[shared]`; Host allowlists are unsupported. MTP and expert profiles are disabled.",
        fields=NEMOCHONKNANO_FIELDS,
        inherits=("shared",),
    ),
    SectionSpec(
        name="muse15glimmer",
        title="Muse-Glimmer 1.5 30B (`[muse15glimmer]`)",
        doc="Serve local Muse-Glimmer 1.5 30B GGUFs via Strata's HTTP frontend and `strata-glimmer` (`Niko1221/Strata@v0.2.46`). Inherits `[shared]`.",
        fields=MUSE15GLIMMER_FIELDS,
        inherits=("shared",),
    ),
    SectionSpec(
        name="sovomni1mini",
        title="SOV-Omni-1-Mini (`[sovomni1mini]`)",
        doc="Audio and text input, text and tool-call output via patched llama.cpp. Inherits `[shared]`; Strata's Host allowlist is not supported.",
        fields=SOVOMNI1MINI_FIELDS,
        inherits=("shared",),
    ),
)

SECTIONS_BY_NAME: dict[str, SectionSpec] = {s.name: s for s in SECTIONS}


def effective_fields(section_name: str) -> dict[str, FieldSpec]:
    """Return all valid fields for a section, including inherited ones (family overrides parent)."""
    spec = SECTIONS_BY_NAME[section_name]
    fields: dict[str, FieldSpec] = {}
    for parent in spec.inherits:
        for f in SECTIONS_BY_NAME[parent].fields:
            fields[f.name] = f
    for f in spec.fields:
        fields[f.name] = f
    return fields
