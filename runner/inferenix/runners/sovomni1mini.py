"""Serve local SOV-Omni-1-Mini GGUFs with the patched llama.cpp server."""

from __future__ import annotations

import argparse
import os
from pathlib import Path

from ..config import expand_path, has_help_flag, parse_config_args, resolve_family_config
from . import RunnerError, is_readable_nonempty_file

MMPROJ_FILENAME = "mmproj-SOV-Omni-1-Mini-F16.gguf"


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="inferenix-sovomni1mini",
        description="Serve local SOV-Omni-1-Mini decoder and audio projector GGUFs.",
        argument_default=argparse.SUPPRESS,
        allow_abbrev=False,
    )
    parser.add_argument("--config", help="Read this TOML instead of INFERENIX_CONFIG or inferenix.toml")
    for flag in ("model", "mmproj"):
        parser.add_argument(f"--{flag}", type=expand_path)
    for flag in ("host", "model-name", "kv"):
        parser.add_argument(f"--{flag}")
    for flag in ("port", "ctx", "threads", "gpu-layers", "top-k"):
        parser.add_argument(f"--{flag}", type=int)
    for flag in ("temperature", "top-p", "min-p"):
        parser.add_argument(f"--{flag}", type=float)
    parser.add_argument("--mmproj-offload", action=argparse.BooleanOptionalAction)
    return parser


def build_command(argv: list[str], server: str) -> list[str]:
    cli_config, rest = parse_config_args(argv)
    cfg, _, _ = resolve_family_config("sovomni1mini", cli_config)
    cfg.update(vars(_parser().parse_args(rest)))

    for name, minimum, maximum in (
        ("port", 1, 65535), ("ctx", 1, None), ("threads", 1, None),
        ("gpu_layers", 0, None), ("temperature", 0, None),
        ("top_k", 0, None), ("top_p", 0, 1), ("min_p", 0, 1),
    ):
        value = cfg.get(name)
        if value is not None and not (minimum <= value and (maximum is None or value <= maximum)):
            raise RunnerError(f"sovomni1mini: Invalid {name}: {value}")
    kv = {"int8": "q8_0"}.get(cfg["kv"], cfg["kv"])
    if kv not in ("f16", "q8_0", "q4_0"):
        raise RunnerError("sovomni1mini: kv must be f16, q8_0, int8, or q4_0.")
    if cfg.get("allowed_hosts"):
        raise RunnerError("sovomni1mini: Strata's allowed_hosts setting is unsupported; set sovomni1mini.allowed_hosts = [].")

    model = cfg.get("model")
    if not is_readable_nonempty_file(model):
        raise RunnerError(f"sovomni1mini: Set model to a readable local decoder GGUF (got {model or '<unset>'}).")
    mmproj = cfg.get("mmproj") or str(Path(model).parent / MMPROJ_FILENAME)
    if not is_readable_nonempty_file(mmproj):
        raise RunnerError(f"sovomni1mini: Required audio mmproj is missing, unreadable, or empty: {mmproj}. Set mmproj explicitly if stored elsewhere.")
    if Path(model).samefile(mmproj):
        raise RunnerError("sovomni1mini: Decoder and mmproj must be separate files.")
    if not server or not os.access(server, os.X_OK):
        raise RunnerError("sovomni1mini: Patched llama-server binary is missing or not executable.")

    layers = cfg.get("gpu_layers")
    cmd = [
        server, "--model", model, "--mmproj", mmproj,
        "--host", cfg["host"], "--port", str(cfg["port"]),
        "--alias", cfg["model_name"],
        "--ctx-size", str(cfg["ctx"]), "--parallel", "1",
        "--gpu-layers", "all" if layers is None else str(layers),
        "--cache-type-k", kv, "--cache-type-v", kv,
        "--jinja", "--flash-attn", "on", "--offline", "--no-ui",
    ]
    cmd.append("--mmproj-offload" if cfg["mmproj_offload"] else "--no-mmproj-offload")
    for name, flag in (
        ("threads", "--threads"), ("temperature", "--temp"),
        ("top_k", "--top-k"), ("top_p", "--top-p"), ("min_p", "--min-p"),
    ):
        if cfg.get(name) is not None:
            cmd.extend([flag, str(cfg[name])])
    return cmd


def serve(argv: list[str], server: str) -> int:
    if has_help_flag(argv):
        _parser().print_help()
        return 0
    cmd = build_command(argv, server)
    os.execvp(cmd[0], cmd)
    return 0
