"""Serve local Muse-Glimmer 1.5 30B GGUFs via standalone strata-glimmer."""

from __future__ import annotations

import argparse
import json
import os
import tempfile
from pathlib import Path

from ..config import expand_path, has_help_flag, parse_config_args, resolve_family_config
from ..schema import effective_fields
from . import RunnerError, is_readable_nonempty_file

VALID_KV = ("auto", "fp16", "q8_0", "q5_0", "q4_0", "q4_1", "nvfp4")
VALID_KV_SWA = ("auto", "fp16", "q8_0")
VALID_DRAFT_K = effective_fields("muse15glimmer")["draft_k"].choices
VALID_TRI = ("auto", "0", "1")
VALID_VISION_MODE = ("auto", "cpu", "gpu")


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="inferenix-muse15glimmer",
        description="Serve local Muse-Glimmer 1.5 30B GGUFs via standalone strata-glimmer.",
        argument_default=argparse.SUPPRESS,
        allow_abbrev=False,
    )
    parser.add_argument("--config", help="Read this TOML instead of INFERENIX_CONFIG or inferenix.toml")
    for flag in ("model", "draft", "mmproj"):
        parser.add_argument(f"--{flag}", type=expand_path)
    for flag in ("host", "model-name", "kv", "kv-swa", "host-selector", "suffix", "prefill-fp8", "vision-mode"):
        parser.add_argument(f"--{flag}")
    for flag in ("port", "ctx", "parallel", "prefill-chunk", "draft-k"):
        parser.add_argument(f"--{flag}", type=int)
    parser.add_argument("--allowed-hosts", type=lambda raw: [h.strip() for h in raw.split(",") if h.strip()],
                        help="Comma-separated HTTP Host header allowlist")
    parser.add_argument("--mmproj-ram", action=argparse.BooleanOptionalAction)
    return parser


def build_profile(argv: list[str], binary: str, directory: Path) -> dict:
    cli_config, rest = parse_config_args(argv)
    cfg, _, _ = resolve_family_config("muse15glimmer", cli_config)
    cfg.update(vars(_parser().parse_args(rest)))

    if not cfg["host"] or not cfg["model_name"]:
        raise RunnerError("muse15glimmer: host and model_name must not be empty.")
    if not 1 <= cfg["port"] <= 65535:
        raise RunnerError("muse15glimmer: Invalid port.")

    for name, minimum in (("ctx", 1), ("parallel", 1), ("prefill_chunk", 1)):
        value = cfg.get(name)
        if value is not None and value < minimum:
            raise RunnerError(f"muse15glimmer: Invalid {name}: {value}")

    kv = {"int8": "q8_0"}.get(cfg["kv"], cfg["kv"])
    if kv not in VALID_KV:
        raise RunnerError(f"muse15glimmer: kv must be one of {', '.join(VALID_KV)} (or int8).")

    kv_swa = {"int8": "q8_0"}.get(cfg["kv_swa"], cfg["kv_swa"])
    if kv_swa not in VALID_KV_SWA:
        raise RunnerError(f"muse15glimmer: kv_swa must be one of {', '.join(VALID_KV_SWA)} (or int8).")

    draft_k = cfg["draft_k"]
    if draft_k not in VALID_DRAFT_K:
        raise RunnerError(f"muse15glimmer: draft_k must be one of {', '.join(map(str, VALID_DRAFT_K))}.")

    for name in ("host_selector", "suffix", "prefill_fp8"):
        if cfg[name] not in VALID_TRI:
            raise RunnerError(f"muse15glimmer: {name} must be one of {', '.join(VALID_TRI)}.")

    if cfg["vision_mode"] not in VALID_VISION_MODE:
        raise RunnerError(f"muse15glimmer: vision_mode must be one of {', '.join(VALID_VISION_MODE)}.")

    model = cfg.get("model")
    if not is_readable_nonempty_file(model):
        raise RunnerError(f"muse15glimmer: Set model to a readable local GGUF (got {model or '<unset>'}).")

    draft = cfg.get("draft")
    if draft and not is_readable_nonempty_file(draft):
        raise RunnerError(f"muse15glimmer: Draft GGUF is missing, unreadable, or empty: {draft}.")

    mmproj = cfg.get("mmproj")
    if mmproj and not is_readable_nonempty_file(mmproj):
        raise RunnerError(f"muse15glimmer: mmproj GGUF is missing, unreadable, or empty: {mmproj}.")

    if not binary or not os.access(binary, os.X_OK):
        raise RunnerError("muse15glimmer: strata-glimmer binary is missing or not executable.")

    args = [
        "--model", str(Path(model).absolute()),
        "--ctx", str(cfg["ctx"]),
        "--kv", kv,
        "--kv-swa", kv_swa,
        "--parallel", str(cfg["parallel"]),
        "--prefill-chunk", str(cfg["prefill_chunk"]),
        "--host-selector", cfg["host_selector"],
        "--suffix", cfg["suffix"],
        "--prefill-fp8", cfg["prefill_fp8"],
        "--vision-mode", cfg["vision_mode"],
        "--mmproj-ram", "1" if cfg["mmproj_ram"] else "0",
    ]
    if draft:
        args.extend(["--draft", str(Path(draft).absolute()), "--draft-k", str(draft_k)])
    if mmproj:
        args.extend(["--mmproj", str(Path(mmproj).absolute())])
    args.append("--serve")
    return {
        "arch": "muse-glimmer",
        "exe": str(Path(binary).absolute()),
        "args": args,
        "cwd": str(directory),
        "tokenizer": str(directory / "tokenizer"),
        "host": cfg["host"],
        "port": cfg["port"],
        "model_name": cfg["model_name"],
        "allowed_hosts": list(cfg["allowed_hosts"]),
    }


def serve(argv: list[str], binary: str) -> int:
    if has_help_flag(argv):
        _parser().print_help()
        return 0
    # The native engine accepts token IDs on stdin; the pinned Strata frontend
    # handles tokenization, templates, HTTP and the engine lifecycle.
    with tempfile.TemporaryDirectory(prefix="inferenix-glimmer-") as tmp:
        directory = Path(tmp)
        profile = build_profile(argv, binary, directory)
        path = directory / "run.json"
        path.write_text(json.dumps(profile), encoding="utf-8")
        from serve.server import main as serve_http

        return serve_http(["--engine", "strata", "--config", str(path),
                           "--host", profile["host"], "--port", str(profile["port"]),
                           "--offline"])
