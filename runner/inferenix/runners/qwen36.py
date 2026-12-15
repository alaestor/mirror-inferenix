"""Qwen3.6 runner (UnbiasedStrata strata-poly)."""

from __future__ import annotations

import os
from dataclasses import dataclass
from typing import Any

from ..config import has_help_flag, parse_config_args, resolve_family_config
from ..systemd import run_in_systemd
from . import RunnerError

SAMPLING_FLAGS: tuple[tuple[str, str], ...] = (
    ("temperature", "--temp"),
    ("top_p", "--top-p"),
    ("top_k", "--top-k"),
    ("min_p", "--min-p"),
    ("presence_penalty", "--presence-penalty"),
    ("repeat_penalty", "--repeat-penalty"),
)


@dataclass(frozen=True)
class Qwen36Runtime:
    unbiased_strata: str
    service_mode: str = "foreground"
    systemd_mode: str = "nix"
    usage_cmd: str = "strata-qwen36"


def _format_usage(rt: Qwen36Runtime) -> str:
    return f"""Usage: {rt.usage_cmd} [--config PATH] [MODEL.gguf] [SERVER_FLAGS...] [-- ENGINE_FLAGS...]

Serve Qwen3.6 from a local GGUF via UnbiasedStrata (strata-poly).

Runner options:
  --config PATH          Read PATH instead of inferenix.toml (overrides INFERENIX_CONFIG)
  --ctx N                Context window in tokens (default: 32768)
  --mmproj PATH          Optional vision projector GGUF
  --image-max-tokens N   Maximum vision tokens per image (default: 1024)
  --model-name NAME      Served API model name
  -h, --help             Show this help and exit

Config: reads --config, INFERENIX_CONFIG, or inferenix.toml (see inferenix.toml.example and docs/config.md).
"""


def build_command(argv: list[str], rt: Qwen36Runtime) -> list[str]:
    cli_config, rest = parse_config_args(argv)
    cfg, _, _ = resolve_family_config("qwen36", cli_config)

    if rest and not rest[0].startswith("-"):
        cfg["model"] = os.path.expanduser(rest.pop(0))

    model = cfg.get("model") or ""
    if not model:
        raise RunnerError("qwen36: Set `[qwen36].model` in inferenix.toml or pass MODEL.gguf.")

    server_args: list[str] = ["--host", str(cfg["host"]), "--port", str(cfg["port"])]
    for key, flag in SAMPLING_FLAGS:
        if cfg.get(key) is not None:
            server_args.extend([flag, str(cfg[key])])

    engine_args: list[str] = ["--max-context", str(cfg["ctx"]), "--kv", str(cfg["kv"])]
    mmproj = cfg.get("mmproj") or ""
    if mmproj:
        server_args.extend(["--mmproj", mmproj, "--image-max-tokens", str(cfg["vision_tokens"])])
    if cfg.get("threads") is not None:
        server_args.extend(["--threads", str(cfg["threads"])])
        engine_args.extend(["--threads", str(cfg["threads"])])

    cli_server_args: list[str] = []
    has_cli_alias = False
    i = 0
    while i < len(rest):
        arg = rest[i]
        if arg == "--":
            engine_args.extend(rest[i + 1 :])
            break
        if arg == "--engine" or arg.startswith("--engine="):
            raise RunnerError("qwen36: --engine is managed by this runner. Pass engine flags after '--'.")
        if arg == "--ctx":
            if i + 1 >= len(rest):
                raise RunnerError("qwen36: --ctx requires a value.")
            engine_args.extend(["--max-context", rest[i + 1]])
            i += 2
        elif arg.startswith("--ctx="):
            engine_args.extend(["--max-context", arg.split("=", 1)[1]])
            i += 1
        elif arg == "--mmproj":
            if i + 1 >= len(rest):
                raise RunnerError("qwen36: --mmproj requires a value.")
            cli_server_args.extend(["--mmproj", rest[i + 1]])
            i += 2
        elif arg.startswith("--mmproj="):
            cli_server_args.append(arg)
            i += 1
        elif arg == "--image-max-tokens":
            if i + 1 >= len(rest):
                raise RunnerError("qwen36: --image-max-tokens requires a value.")
            cli_server_args.extend(["--image-max-tokens", rest[i + 1]])
            i += 2
        elif arg in ("--alias", "-a", "--model-name"):
            if i + 1 >= len(rest) or not rest[i + 1]:
                raise RunnerError(f"qwen36: {arg} requires a value.")
            has_cli_alias = True
            cli_server_args.extend(["--alias", rest[i + 1]])
            i += 2
        elif arg.startswith(("--alias=", "--model-name=")):
            has_cli_alias = True
            val = arg.split("=", 1)[1]
            if val:
                cli_server_args.extend(["--alias", val])
            i += 1
        else:
            cli_server_args.append(arg)
            i += 1

    if not has_cli_alias and cfg.get("model_name"):
        server_args.extend(["--alias", str(cfg["model_name"])])
    server_args.extend(cli_server_args)

    return [
        rt.unbiased_strata,
        "--engine",
        "strata-poly",
        "--model",
        model,
        *server_args,
        "--",
        "--model",
        model,
        *engine_args,
    ]


def serve(argv: list[str], rt: Qwen36Runtime) -> int:
    if has_help_flag(argv):
        print(_format_usage(rt), end="")
        return 0
    cmd = build_command(argv, rt)
    if rt.service_mode == "start":
        return run_in_systemd(
            unit="strata-qwen36.service",
            mode=rt.systemd_mode,
            service_mode="start",
            properties=[],
            cmd=cmd,
        )
    os.execvp(cmd[0], cmd)
    return 0
