"""Serve local NemoChonk Nano GGUFs using the standalone Strata HTTP server."""

from __future__ import annotations

import argparse
import math
import os
from pathlib import Path

from ..config import expand_path, has_help_flag, normalize_memory_max, parse_config_args, resolve_family_config
from ..systemd import run_in_systemd
from . import RunnerError, is_readable_nonempty_file


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="inferenix-nemochonknano", description=__doc__,
        argument_default=argparse.SUPPRESS, allow_abbrev=False,
    )
    parser.add_argument("--config", help="Read this TOML instead of INFERENIX_CONFIG or inferenix.toml")
    for flag in ("model", "mmproj", "mtp"):
        parser.add_argument(f"--{flag}", type=expand_path)
    for flag in ("host", "model-name", "kv", "memory-max"):
        parser.add_argument(f"--{flag}")
    for flag in ("port", "ctx", "threads", "top-k", "mtp-depth"):
        parser.add_argument(f"--{flag}", type=int)
    for flag in ("temperature", "top-p", "min-p", "vram-experts-gib", "vram-reserve-gib"):
        parser.add_argument(f"--{flag}", type=float)
    return parser


def build_command(argv: list[str], binary: str) -> tuple[list[str], str]:
    cli_config, rest = parse_config_args(argv)
    cfg, _, _ = resolve_family_config("nemochonknano", cli_config)
    cfg.update(vars(_parser().parse_args(rest)))
    for name, minimum, maximum in (
        ("port", 1, 65535), ("ctx", 1, None), ("threads", 1, None),
        ("top_k", 0, None), ("temperature", 0, None), ("top_p", 0, 1),
        ("min_p", 0, 1), ("vram_experts_gib", -1, None), ("vram_reserve_gib", 0, None),
        ("mtp_depth", 1, 5),
    ):
        value = cfg.get(name)
        if value is not None and not (
            math.isfinite(value) and minimum <= value and (maximum is None or value <= maximum)
        ):
            raise RunnerError(f"nemochonknano: Invalid {name}: {value}")
    if -1 < cfg["vram_experts_gib"] < 0:
        raise RunnerError("nemochonknano: vram_experts_gib must be -1 or nonnegative.")
    kv = {"int8": "q8_0"}.get(cfg["kv"], cfg["kv"])
    if kv not in ("bf16", "q8_0", "q4_0"):
        raise RunnerError("nemochonknano: kv must be bf16, q8_0, int8, or q4_0.")
    if cfg.get("allowed_hosts"):
        raise RunnerError("nemochonknano: Host allowlists are unsupported; set nemochonknano.allowed_hosts = [].")
    model = cfg.get("model")
    if not is_readable_nonempty_file(model):
        raise RunnerError(f"nemochonknano: Set model to a readable local GGUF (got {model or '<unset>'}).")
    for name in ("mmproj", "mtp"):
        path = cfg.get(name)
        if path and not is_readable_nonempty_file(path):
            raise RunnerError(f"nemochonknano: {name} GGUF is missing, unreadable, or empty: {path}.")
    if not binary or not os.access(binary, os.X_OK):
        raise RunnerError("nemochonknano: strata-nemochonk binary is missing or not executable.")
    cmd = [
        binary, "--model", str(Path(model).absolute()),
        "--host", cfg["host"], "--port", str(cfg["port"]),
        "--served-model-name", cfg["model_name"], "--ctx", str(cfg["ctx"]),
        "--kv", kv, "--vram-experts-gb", str(cfg["vram_experts_gib"]),
        "--vram-reserve-gb", str(cfg["vram_reserve_gib"]),
        "--expert-profile", "off", "--mtp", "1" if cfg.get("mtp") else "0",
        "--temp", str(cfg["temperature"]), "--top-p", str(cfg["top_p"]),
        "--min-p", str(cfg["min_p"]),
    ]
    if cfg.get("mtp"):
        cmd.extend(["--mtp-gguf", cfg["mtp"], "--mtp-depth", str(cfg["mtp_depth"])])
    if cfg.get("mmproj"):
        cmd.extend(["--mmproj", cfg["mmproj"]])
    for name, flag in (("threads", "--cpu-threads"), ("top_k", "--top-k")):
        if cfg.get(name) is not None:
            cmd.extend([flag, str(cfg[name])])
    return cmd, normalize_memory_max(cfg["memory_max"])


def serve(argv: list[str], binary: str) -> int:
    if has_help_flag(argv):
        _parser().print_help()
        return 0
    cmd, memory_max = build_command(argv, binary)
    return run_in_systemd(
        unit="inferenix-nemochonknano", mode="local", service_mode="foreground",
        properties=[f"MemoryMax={memory_max}", "MemorySwapMax=0"], cmd=cmd,
    )
