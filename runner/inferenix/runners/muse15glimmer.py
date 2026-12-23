"""Serve local Muse-Glimmer 1.5 30B GGUFs via standalone strata-glimmer."""

from __future__ import annotations

import argparse
import os

from ..config import expand_path, has_help_flag, parse_config_args, resolve_family_config
from . import RunnerError, is_readable_nonempty_file

VALID_KV = ("auto", "fp16", "q8_0", "q5_0", "q4_0", "q4_1", "nvfp4")
VALID_KV_SWA = ("auto", "fp16", "q8_0")
VALID_DRAFT_K = (4, 8, 15)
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
    for flag in ("kv", "kv-swa", "host-selector", "suffix", "prefill-fp8", "vision-mode"):
        parser.add_argument(f"--{flag}")
    for flag in ("ctx", "parallel", "prefill-chunk", "draft-k"):
        parser.add_argument(f"--{flag}", type=int)
    parser.add_argument("--mmproj-ram", action=argparse.BooleanOptionalAction)
    return parser


def build_command(argv: list[str], binary: str) -> list[str]:
    cli_config, rest = parse_config_args(argv)
    cfg, _, _ = resolve_family_config("muse15glimmer", cli_config)
    cfg.update(vars(_parser().parse_args(rest)))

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

    if cfg.get("allowed_hosts"):
        raise RunnerError(
            "muse15glimmer: Strata's allowed_hosts setting is unsupported; set muse15glimmer.allowed_hosts = []."
        )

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

    cmd = [
        binary,
        "--model", model,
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
        cmd.extend(["--draft", draft, "--draft-k", str(draft_k)])
    if mmproj:
        cmd.extend(["--mmproj", mmproj])
    cmd.append("--serve")
    return cmd


def serve(argv: list[str], binary: str) -> int:
    if has_help_flag(argv):
        _parser().print_help()
        return 0
    cmd = build_command(argv, binary)
    os.execvp(cmd[0], cmd)
    return 0
