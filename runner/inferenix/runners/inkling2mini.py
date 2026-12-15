"""Inkling 2 Mini runners: Maya (default) and Niko Strata (HIP)."""

from __future__ import annotations

import hashlib
import json
import os
import shutil
import subprocess
import tempfile
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from ..config import has_help_flag, parse_config_args, resolve_family_config
from . import RunnerError, is_readable_nonempty_file, write_private_json

STRATA_SAMPLING_FLAGS: tuple[tuple[str, str], ...] = (
    ("temperature", "--temp"),
    ("top_p", "--top-p"),
    ("top_k", "--top-k"),
    ("min_p", "--min-p"),
    ("presence_penalty", "--presence-penalty"),
    ("repeat_penalty", "--repeat-penalty"),
)


@dataclass(frozen=True)
class MayaRuntime:
    engine: str
    vision: str
    python: str
    server_py: str
    tokenizer_tool: str
    chat_template: str
    usage_cmd: str = "inkling2mini-maya"
    has_gpu_flag: bool = False


@dataclass(frozen=True)
class StrataInklingRuntime:
    frontend: str
    engine: str
    usage_cmd: str = "inkling2mini-strata"
    has_gpu_flag: bool = False


def _maya_usage(rt: MayaRuntime) -> str:
    gpu_syn = " [--gpu TARGET]" if rt.has_gpu_flag else ""
    gpu_opt = (
        "  --gpu TARGET           AMD GPU target, e.g. gfx1100 (default: auto-detect)\n"
        if rt.has_gpu_flag
        else ""
    )
    return f"""Usage: {rt.usage_cmd}{gpu_syn} [--config PATH] [--model PATH] [--mmproj PATH] [--model-name NAME] [SERVER_FLAGS...] [-- ENGINE_FLAGS...]

Serve Inkling 2 Mini on Maya (maya-ik2 + optional CPU maya-vision).

Runner options:
{gpu_opt}  --config PATH          Read PATH instead of inferenix.toml (overrides INFERENIX_CONFIG)
  --model, -m PATH       Local Inkling 2 Mini GGUF (overrides [inkling2mini].model)
  --mmproj PATH          Optional vision projector GGUF for CPU maya-vision (empty disables)
  --model-name NAME      Served API model name (default: inkling-2-mini)
  -h, --help             Show this help and exit

Pass-through flags:
  SERVER_FLAGS           Extra flags forwarded to Maya's HTTP server (serve/server.py)
  -- ENGINE_FLAGS        Literal '--' separator followed by flags forwarded to maya-ik2

Config: reads --config, INFERENIX_CONFIG, or inferenix.toml (see inferenix.toml.example and docs/config.md).
"""


def _strata_usage(rt: StrataInklingRuntime) -> str:
    gpu_syn = " [--gpu TARGET]" if rt.has_gpu_flag else ""
    gpu_opt = (
        "  --gpu TARGET                    AMD GPU target, e.g. gfx1100 (default: auto-detect)\n"
        if rt.has_gpu_flag
        else ""
    )
    return f"""Usage: {rt.usage_cmd}{gpu_syn} [--config PATH] [--model PATH] [--model-name NAME] [SERVER_FLAGS...] [-- ENGINE_FLAGS...]

Serve Inkling 2 Mini on Niko Strata (HIP) behind the unbiased-strata HTTP server.

Runner options:
{gpu_opt}  --config PATH                   Read PATH instead of inferenix.toml (overrides INFERENIX_CONFIG)
  --model, -m PATH                Local Inkling 2 Mini GGUF (overrides [inkling2mini].model)
  --model-name, --alias, -a NAME  Served API model name (default: inkling-2-mini)
  -h, --help                      Show this help and exit

Pass-through flags:
  SERVER_FLAGS                    Extra flags forwarded to unbiased-strata
  -- ENGINE_FLAGS                 Literal '--' separator followed by flags forwarded to strata-inkling

Config: reads --config, INFERENIX_CONFIG, or inferenix.toml (see inferenix.toml.example and docs/config.md).
"""


def build_maya_plan(
    argv: list[str],
    rt: MayaRuntime,
) -> tuple[dict[str, Any], list[str], dict[str, str], Path]:
    """Validate inputs, prepare tokenizer cache if needed, and return (config_json, cmd, env_updates, cfg_path)."""
    cli_config, rest = parse_config_args(argv)
    cfg, _, _ = resolve_family_config("inkling2mini", cli_config)

    front_args: list[str] = []
    engine_extra: list[str] = []
    i = 0
    while i < len(rest):
        arg = rest[i]
        if arg == "--":
            engine_extra.extend(rest[i + 1 :])
            break
        if arg == "--engine" or arg.startswith("--engine="):
            raise RunnerError(f"inkling2mini-maya: --engine is managed by this runner. Pass engine flags after '--'.")
        if arg in ("--model", "-m"):
            if i + 1 >= len(rest):
                raise RunnerError(f"inkling2mini-maya: {arg} requires a path.")
            cfg["model"] = os.path.expanduser(rest[i + 1])
            i += 2
        elif arg.startswith("--model="):
            cfg["model"] = os.path.expanduser(arg.split("=", 1)[1])
            i += 1
        elif arg == "--mmproj":
            if i + 1 >= len(rest):
                raise RunnerError("inkling2mini-maya: --mmproj requires a path.")
            cfg["mmproj"] = os.path.expanduser(rest[i + 1])
            i += 2
        elif arg.startswith("--mmproj="):
            cfg["mmproj"] = os.path.expanduser(arg.split("=", 1)[1])
            i += 1
        elif arg == "--model-name":
            if i + 1 >= len(rest) or not rest[i + 1]:
                raise RunnerError("inkling2mini-maya: --model-name requires a value.")
            cfg["model_name"] = rest[i + 1]
            i += 2
        elif arg.startswith("--model-name="):
            val = arg.split("=", 1)[1]
            if not val:
                raise RunnerError("inkling2mini-maya: --model-name requires a value.")
            cfg["model_name"] = val
            i += 1
        else:
            front_args.append(arg)
            i += 1

    model = cfg.get("model") or ""
    if not model.endswith(".gguf") or not is_readable_nonempty_file(model):
        raise RunnerError(
            "inkling2mini-maya: Set `[inkling2mini].model` or pass --model PATH with a readable Inkling 2 Mini GGUF.",
            exit_code=1,
        )

    if not (
        os.access(rt.engine, os.X_OK)
        and Path(rt.server_py).is_file()
        and Path(rt.tokenizer_tool).is_file()
        and Path(rt.chat_template).is_file()
    ):
        raise RunnerError("inkling2mini-maya: Missing Maya Inkling engine or runtime assets.", exit_code=1)

    kv = cfg.get("kv") or "fp8"
    if kv in ("auto", "fp8", "e4m3", "fp8_e4m3"):
        kv_env = "fp8"
    elif kv in ("fp16", "f16"):
        kv_env = "fp16"
    else:
        raise RunnerError(
            f"inkling2mini-maya: Unsupported Maya Inkling KV format {kv!r}. Set `[inkling2mini].kv` to auto, fp8, or fp16."
        )

    draft = cfg.get("draft") or ""
    if draft:
        if not is_readable_nonempty_file(draft):
            raise RunnerError(
                "inkling2mini-maya: `[inkling2mini].draft` must point to a readable Thinking Machines mtp.safetensors drafter.",
                exit_code=1,
            )
        if draft.endswith(".gguf"):
            raise RunnerError(
                "inkling2mini-maya: maya-ik2 PR #25 does not load GGUF dflash drafters; set `draft` to mtp.safetensors or leave unset."
            )

    mmproj = cfg.get("mmproj") or ""
    mmproj_real = ""
    if mmproj:
        if not mmproj.endswith(".gguf") or not is_readable_nonempty_file(mmproj):
            raise RunnerError(
                "inkling2mini-maya: `[inkling2mini].mmproj` must point to a readable, nonempty vision projector GGUF.",
                exit_code=1,
            )
        if not rt.vision or not os.access(rt.vision, os.X_OK):
            raise RunnerError("inkling2mini-maya: Missing Maya vision encoder (maya-vision).", exit_code=1)
        mmproj_real = os.path.realpath(mmproj)

    cache_dir = Path(cfg.get("cache_dir") or os.path.expanduser("~/.cache/inferenix/inkling2mini-maya"))
    cache_dir.mkdir(parents=True, exist_ok=True)

    model_real = os.path.realpath(model)
    st = os.stat(model_real)
    tpl_hash = hashlib.sha256(Path(rt.chat_template).read_bytes()).hexdigest()
    tok_key = hashlib.sha256(f"{model_real}\n{st.st_size}:{int(st.st_mtime)}\n{tpl_hash}\n".encode()).hexdigest()
    tok_root = cache_dir / f"tok-{tok_key}"
    tok_dir = tok_root / "tokenizer"

    if not ((tok_dir / "tokenizer.json").is_file() and (tok_dir / "chat_template.jinja").is_file()):
        tok_tmp = Path(tempfile.mkdtemp(prefix=".tok.", dir=cache_dir))
        try:
            subprocess.run(
                [
                    rt.python,
                    rt.tokenizer_tool,
                    "--gguf",
                    model_real,
                    "--out",
                    str(tok_tmp),
                    "--chat-template",
                    rt.chat_template,
                ],
                check=True,
            )
            if not tok_root.exists():
                try:
                    os.rename(tok_tmp, tok_root)
                except OSError:
                    shutil.rmtree(tok_tmp, ignore_errors=True)
            else:
                shutil.rmtree(tok_tmp, ignore_errors=True)
        except Exception:
            shutil.rmtree(tok_tmp, ignore_errors=True)
            raise

    ctx = cfg.get("ctx") or 163840
    engine_cfg_args = ["--model", model_real, "--max-context", str(ctx)]
    if draft:
        engine_cfg_args.extend(["--draft", os.path.realpath(draft)])
    engine_cfg_args.extend(engine_extra)

    maya_cfg: dict[str, Any] = {
        "exe": rt.engine,
        "args": engine_cfg_args,
        "tokenizer": str(tok_dir),
        "model_name": cfg["model_name"] or "inkling-2-mini",
    }
    if cfg.get("reasoning_effort") is not None:
        maya_cfg["reasoning_effort"] = cfg["reasoning_effort"]
    if cfg.get("reasoning_effort_max") is not None:
        maya_cfg["reasoning_effort_max"] = cfg["reasoning_effort_max"]
    if mmproj_real:
        vision_obj: dict[str, Any] = {
            "exe": rt.vision,
            "mmproj": mmproj_real,
            "model": model_real,
            "gpu": False,
            "resident": True,
        }
        if cfg.get("vision_threads") is not None:
            vision_obj["threads"] = int(cfg["vision_threads"])
        maya_cfg["vision"] = vision_obj

    cfg_path = cache_dir / "config.json"

    cmd = [
        rt.python,
        rt.server_py,
        "--engine",
        "maya",
        "--config",
        str(cfg_path),
        "--host",
        str(cfg["host"]),
        "--port",
        str(cfg["port"]),
    ]
    if cfg.get("api_key"):
        cmd.extend(["--api-key", str(cfg["api_key"])])
    cmd.extend(front_args)

    env_updates: dict[str, str] = {
        "MAYA_UPDATE_CHECK": "0",
        "IK2_KV": kv_env,
        "IK2_FUSE_MASK": os.environ.get("IK2_FUSE_MASK", "0xf14f"),
        "IK2_GRAPH": os.environ.get("IK2_GRAPH", "1"),
        "IK2_HBPF": os.environ.get("IK2_HBPF", "183"),
        "IK2_MEMTRIM": os.environ.get("IK2_MEMTRIM", "0x13"),
    }
    if draft:
        env_updates["IK2_DSC"] = os.environ.get("IK2_DSC", "7")

    return maya_cfg, cmd, env_updates, cfg_path


def serve_maya(argv: list[str], rt: MayaRuntime) -> int:
    if has_help_flag(argv):
        print(_maya_usage(rt), end="")
        return 0
    maya_cfg, cmd, env_updates, cfg_path = build_maya_plan(argv, rt)
    write_private_json(cfg_path, json.dumps(maya_cfg, indent=2))
    os.environ.update(env_updates)
    os.execvp(cmd[0], cmd)
    return 0


def build_strata_command(argv: list[str], rt: StrataInklingRuntime) -> list[str]:
    cli_config, rest = parse_config_args(argv)
    cfg, _, _ = resolve_family_config("inkling2mini", cli_config)

    front_args: list[str] = []
    engine_extra: list[str] = []
    i = 0
    while i < len(rest):
        arg = rest[i]
        if arg == "--":
            engine_extra.extend(rest[i + 1 :])
            break
        if arg == "--engine" or arg.startswith("--engine="):
            raise RunnerError("inkling2mini-strata: --engine is managed by this runner. Pass engine flags after '--'.")
        if arg in ("--model", "-m"):
            if i + 1 >= len(rest):
                raise RunnerError(f"inkling2mini-strata: {arg} requires a path.")
            cfg["model"] = os.path.expanduser(rest[i + 1])
            i += 2
        elif arg.startswith("--model="):
            cfg["model"] = os.path.expanduser(arg.split("=", 1)[1])
            i += 1
        elif arg in ("--alias", "-a", "--model-name"):
            if i + 1 >= len(rest) or not rest[i + 1]:
                raise RunnerError(f"inkling2mini-strata: {arg} requires a value.")
            cfg["model_name"] = rest[i + 1]
            i += 2
        elif arg.startswith(("--alias=", "--model-name=")):
            val = arg.split("=", 1)[1]
            if not val:
                raise RunnerError("inkling2mini-strata: --model-name requires a value.")
            cfg["model_name"] = val
            i += 1
        else:
            front_args.append(arg)
            i += 1

    model = cfg.get("model") or ""
    if not model.endswith(".gguf") or not is_readable_nonempty_file(model):
        raise RunnerError(
            "inkling2mini-strata: Set `[inkling2mini].model` or pass --model PATH with a readable Inkling 2 Mini GGUF.",
            exit_code=1,
        )

    if not (os.access(rt.frontend, os.X_OK) and os.access(rt.engine, os.X_OK)):
        raise RunnerError("inkling2mini-strata: Missing Inkling engine or frontend.", exit_code=1)

    kv = cfg.get("kv") or ""
    if any(a in ("--kv", "--kv-dtype") for a in engine_extra):
        kv = ""
    kv_args: list[str] = []
    if kv:
        if kv in ("auto", "fp16", "f16", "fp8", "fp8_e4m3"):
            kv_args = ["--kv", kv]
        else:
            raise RunnerError(
                f"inkling2mini-strata: Unsupported Inkling HIP KV format {kv!r}. Set `[inkling2mini].kv` to auto, fp16, or fp8."
            )

    draft_args: list[str] = []
    draft = cfg.get("draft") or ""
    if draft:
        if not is_readable_nonempty_file(draft):
            raise RunnerError(
                "inkling2mini-strata: `[inkling2mini].draft` must point to a readable native Strata drafter.",
                exit_code=1,
            )
        draft_args = ["--dspark", draft]

    sampling_args: list[str] = []
    for key, flag in STRATA_SAMPLING_FLAGS:
        if cfg.get(key) is not None:
            sampling_args.extend([flag, str(cfg[key])])

    ctx = cfg.get("ctx") or 4096
    vram_reserve = cfg.get("vram_reserve_mib")
    if vram_reserve is None:
        vram_reserve = 4096

    return [
        rt.frontend,
        "--engine",
        rt.engine,
        "-m",
        model,
        "--alias",
        str(cfg["model_name"] or "inkling-2-mini"),
        "--host",
        str(cfg["host"]),
        "--port",
        str(cfg["port"]),
        *sampling_args,
        *front_args,
        "--",
        "--native",
        model,
        "--max-context",
        str(ctx),
        "--parallel",
        "1",
        "--vram-reserve-mib",
        str(vram_reserve),
        *kv_args,
        *draft_args,
        *engine_extra,
    ]


def serve_strata(argv: list[str], rt: StrataInklingRuntime) -> int:
    if has_help_flag(argv):
        print(_strata_usage(rt), end="")
        return 0
    cmd = build_strata_command(argv, rt)
    os.environ["LLAMA_ARG_OFFLINE"] = "1"
    os.execvp(cmd[0], cmd)
    return 0
