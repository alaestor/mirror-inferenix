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
    choices: tuple[str, ...] = ()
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
        doc="Default sampling temperature (Qwen and `inkling2mini-strata`).",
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
    FieldSpec(
        name="presence_penalty",
        kind="float",
        example=0.0,
        doc="Default presence penalty (`qwen36` and `inkling2mini-strata`).",
    ),
    FieldSpec(
        name="repeat_penalty",
        kind="float",
        example=1.0,
        doc="Default repeat penalty (`qwen36` and `inkling2mini-strata`).",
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

QWEN36_FIELDS: tuple[FieldSpec, ...] = (
    FieldSpec(
        name="model",
        kind="path",
        example="~/Downloads/Qwen3.6-35B-A3B-UD-Q4_K_XL.gguf",
        doc="Path to local Qwen3.6 GGUF.",
    ),
    FieldSpec(
        name="ctx",
        kind="int",
        default=32768,
        min_value=1,
        cli="--ctx",
        doc="Context window in tokens.",
    ),
    FieldSpec(
        name="kv",
        kind="str",
        default="q8_0",
        doc="KV cache format.",
    ),
    FieldSpec(
        name="mmproj",
        kind="path",
        example="~/Downloads/Qwen3.6-35B-A3B-vision-mmproj-BF16.gguf",
        cli="--mmproj",
        doc="Optional vision projector GGUF.",
    ),
    FieldSpec(
        name="vision_tokens",
        kind="int",
        default=1024,
        min_value=1,
        cli="--image-max-tokens",
        doc="Maximum vision tokens per image.",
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

INKLING2MINI_FIELDS: tuple[FieldSpec, ...] = (
    FieldSpec(
        name="model",
        kind="path",
        example="~/Downloads/Inkling-2-Mini-UD-Q4_K_M.gguf",
        cli="--model / -m",
        doc="Path to local Inkling 2 Mini GGUF.",
    ),
    FieldSpec(
        name="model_name",
        kind="str",
        default="inkling-2-mini",
        cli="--model-name",
        doc="Served API model ID.",
    ),
    FieldSpec(
        name="ctx",
        kind="int",
        default=None,
        example=163840,
        min_value=1,
        doc="Context window in tokens (defaults to `163840` on Maya, `4096` on Strata).",
    ),
    FieldSpec(
        name="kv",
        kind="str",
        default=None,
        example="fp8",
        doc="KV cache format (`auto`, `fp8`, or `fp16`; Maya defaults to `fp8`).",
    ),
    FieldSpec(
        name="draft",
        kind="path",
        example="~/Downloads/Inkling-2-Mini-mtp.safetensors",
        doc="Optional drafter (`mtp.safetensors` for Maya; native Strata drafter for `inkling2mini-strata`).",
    ),
    FieldSpec(
        name="mmproj",
        kind="path",
        example="~/Downloads/mmproj-Inkling-2-Mini-UD-BF16.gguf",
        cli="--mmproj",
        doc="Maya only: optional vision projector GGUF for CPU `maya-vision` (0 VRAM).",
    ),
    FieldSpec(
        name="vision_threads",
        kind="int",
        default=None,
        example=4,
        min_value=1,
        doc="Maya only: CPU thread count for `maya-vision`.",
    ),
    FieldSpec(
        name="reasoning_effort",
        kind="effort",
        default=None,
        example=0.3,
        doc="Maya only: default reasoning effort (`auto`, `none`, `minimal`, `low`, `medium`, `high`, `xhigh`, `max`, or `0.0..0.99`).",
    ),
    FieldSpec(
        name="reasoning_effort_max",
        kind="effort",
        default=None,
        example=0.3,
        doc="Maya only: reasoning effort ceiling (`none`..`max`, or `0.0..0.99`; `auto` not allowed).",
    ),
    FieldSpec(
        name="cache_dir",
        kind="path",
        default="~/.cache/inferenix/inkling2mini-maya",
        doc="Maya only: cache directory for extracted tokenizer and generated runtime config.",
    ),
    FieldSpec(
        name="api_key",
        kind="str",
        default=None,
        doc="Maya only: optional API bearer token passed via `--api-key`.",
    ),
    FieldSpec(
        name="vram_reserve_mib",
        kind="int",
        default=4096,
        min_value=0,
        doc="Strata only: VRAM headroom reserved by `--vram-reserve-mib`.",
    ),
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
        name="qwen36",
        title="Qwen3.6 (`[qwen36]`)",
        doc="Settings for `qwen36` (UnbiasedStrata `strata-poly`). Inherits `[shared]`.",
        fields=QWEN36_FIELDS,
        inherits=("shared",),
    ),
    SectionSpec(
        name="qwenimage21",
        title="Standalone Qwen-Image-2.1-Turbo (`[qwenimage21]`)",
        doc="Settings for standalone `qwenimage21` (`sd-server`). Inherits `[shared]` and `[images]`.",
        fields=QWENIMAGE21_FIELDS,
        inherits=("shared", "images"),
    ),
    SectionSpec(
        name="inkling2mini",
        title="Inkling 2 Mini (`[inkling2mini]`)",
        doc="Settings for `inkling2mini` / `inkling2mini-maya` (default) and `inkling2mini-strata`. Inherits `[shared]`.",
        fields=INKLING2MINI_FIELDS,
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
