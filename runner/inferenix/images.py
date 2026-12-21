"""Shared Qwen-Image-2.1-Turbo sidecar JSON builder for Strata runners (qwen4 / qwen38)."""

from __future__ import annotations

import os
import sys
from pathlib import Path
from typing import Any


class ImageConfigError(Exception):
    """Raised when image sidecar configuration is invalid."""


def _check_readable_file(path_str: str, label: str, hint: str = "") -> str:
    p = Path(path_str)
    if not (p.is_file() and os.access(p, os.R_OK) and p.stat().st_size > 0):
        suffix = f" {hint}" if hint else ""
        raise ImageConfigError(f"{label} is missing, unreadable, or empty: {path_str}.{suffix}")
    return str(p)


def detect_quant(model_path: str) -> str:
    base = Path(model_path).name.upper()
    for tag in ("Q4_K_M", "Q4_K_S", "Q4_K", "Q6_K", "Q8_0"):
        if tag in base:
            return tag
    return ""


def build_strata_images_json(
    images_cfg: dict[str, Any],
    *,
    sd_cli: str,
    sd_backend: str = "hip",
    missing_hint: str = "",
) -> tuple[dict[str, Any] | None, bool]:
    """Build Strata's optional `images` JSON object.

    Returns (images_dict_or_none, need_vram_elastic).
    """
    if not images_cfg.get("enabled", True):
        return None, False

    model = images_cfg.get("model") or ""
    vae = images_cfg.get("vae") or ""
    llm = images_cfg.get("llm") or ""

    if not model and not vae and not llm:
        return None, False

    if not model:
        raise ImageConfigError(
            "Image generation requires `images.model` (or `--image-model`) when `vae` or `llm` is set."
        )
    _check_readable_file(model, "Image denoiser model")

    model_dir = Path(model).parent
    if not vae:
        vae = str(model_dir / "qwen_image_2.1_vae_bf16.safetensors")
    _check_readable_file(
        vae,
        "Image VAE",
        f"Set `images.vae` (or `--image-vae`) or place qwen_image_2.1_vae_bf16.safetensors beside {model}.",
    )

    if not llm:
        llm = str(model_dir / "Qwen3-VL-8B-Instruct-UD-Q4_K_XL.gguf")
    _check_readable_file(
        llm,
        "Image text encoder",
        f"Set `images.llm` (or `--image-llm`) or place Qwen3-VL-8B-Instruct-UD-Q4_K_XL.gguf beside {model}.",
    )

    policy = images_cfg.get("gpu_policy") or "auto"
    if policy not in ("auto", "keep", "shrink", "unload"):
        raise ImageConfigError(
            f"Invalid image GPU policy: {policy!r}. Choose auto, keep, shrink, or unload."
        )

    reload_policy = images_cfg.get("reload") or "lazy"
    if reload_policy not in ("lazy", "eager"):
        raise ImageConfigError(
            f"Invalid image reload policy: {reload_policy!r}. Choose lazy or eager."
        )

    if not sd_cli:
        hint = f" {missing_hint}" if missing_hint else ""
        raise ImageConfigError(f"Image generation requested, but no sd-cli binary is available.{hint}")

    need_elastic = False
    if policy == "shrink":
        if sd_backend == "cuda":
            need_elastic = True
        else:
            print(
                f"warning: images.gpu_policy='shrink' requires --vram-elastic (NVIDIA CUDA only); "
                f"Strata ignores it on {sd_backend}. Use 'unload' or 'auto'.",
                file=sys.stderr,
            )

    sd_args = ["--diffusion-fa"]
    if images_cfg.get("offload", True):
        sd_args.append("--offload-to-cpu")
    if images_cfg.get("mmap", True):
        sd_args.append("--mmap")

    vae_tiling = images_cfg.get("vae_tiling")
    if vae_tiling is None:
        vae_tiling = sd_backend == "vulkan"
    if vae_tiling:
        sd_args.extend(["--vae-tiling", "--vae-tile-overlap", "0.25"])

    obj: dict[str, Any] = {
        "model_name": images_cfg.get("model_name") or "qwen-image-2.1-turbo",
        "exe": sd_cli,
        "backend": sd_backend,
        "diffusion_model": model,
        "vae": vae,
        "llm": llm,
        "args": sd_args,
        "gpu_policy": policy,
        "reload": reload_policy,
        "max_side": images_cfg.get("max_side", 2048),
        "uma": False,
    }
    quant = detect_quant(model)
    if quant:
        obj["quant"] = quant
    out_dir = images_cfg.get("out_dir") or ""
    if out_dir:
        obj["out_dir"] = out_dir

    return obj, need_elastic
