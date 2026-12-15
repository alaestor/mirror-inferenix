"""Standalone Qwen-Image-2.1-Turbo runner (stable-diffusion.cpp sd-server)."""

from __future__ import annotations

import os
from dataclasses import dataclass
from pathlib import Path

from ..config import has_help_flag, parse_config_args, resolve_family_config
from . import RunnerError, is_readable_nonempty_file

TURBO_SIGMAS = "1.0,0.978453,0.95418,0.926626,0.89508,0.845148,0.704534,0.414568,0.0"


@dataclass(frozen=True)
class QwenImage21Runtime:
    sd_server: str
    sd_backend: str = "hip"
    ui_html: str = ""
    missing_hint: str = ""
    usage_cmd: str = "inferenix-qwenimage21"


def _format_usage(rt: QwenImage21Runtime) -> str:
    return f"""Usage: {rt.usage_cmd} [--config PATH] [options] [-- extra sd-server args]

Serve Qwen-Image-2.1-Turbo standalone via stable-diffusion.cpp (sd-server)
without loading a chat LLM. Exposes OpenAI-compatible GET /v1/models,
POST /v1/images/generations, and POST /v1/images/edits.

Options:
  --config PATH               Read PATH instead of inferenix.toml (overrides INFERENIX_CONFIG)
  --host HOST                 Bind address (default: 127.0.0.1)
  --port PORT                 Listen port (default: 8080)
  --model, --image-model PATH Path to Qwen-Image-2.1-Turbo denoiser GGUF (required)
  --image-vae PATH            Path to qwen_image_2.1_vae_bf16.safetensors (auto-discovered)
  --image-llm PATH            Path to Qwen3-VL-8B text encoder GGUF (auto-discovered)
  --image-llm-vision PATH     Path to Qwen3-VL-8B vision mmproj GGUF (optional; needed for /v1/images/edits)
  --model-name, --image-model-name NAME
                              Model ID reported by /v1/models (default: qwen-image-2.1-turbo)
  --[no-]image-offload        Toggle --offload-to-cpu (default: on)
  --[no-]image-mmap           Toggle --mmap (default: on)
  --[no-]image-vae-tiling     Toggle --vae-tiling --vae-tile-overlap 0.25
  --steps N                   Default sampling steps (default: 8, with Turbo sigmas)
  --width PX                  Default output width (default: 1024)
  --height PX                 Default output height (default: 1024)
  --[no-]ui                   Serve the bundled local web UI at / (default: off)
  -h, --help                  Show this help and exit

Config: reads --config, INFERENIX_CONFIG, or inferenix.toml (see inferenix.toml.example and docs/config.md).
"""


def _parse_pos_int(val: str, name: str) -> int:
    try:
        n = int(val)
    except ValueError as exc:
        raise RunnerError(f"qwenimage21: Invalid positive integer for {name}: {val}", exit_code=1) from exc
    if n < 1:
        raise RunnerError(f"qwenimage21: Invalid positive integer for {name}: {val}", exit_code=1)
    return n


def build_command(argv: list[str], rt: QwenImage21Runtime) -> list[str]:
    cli_config, rest = parse_config_args(argv)
    cfg, _, _ = resolve_family_config("qwenimage21", cli_config)

    extra_args: list[str] = []
    i = 0

    def need_val(flag: str) -> str:
        nonlocal i
        if i + 1 >= len(rest):
            raise RunnerError(f"qwenimage21: {flag} requires a value.", exit_code=1)
        val = rest[i + 1]
        i += 2
        return val

    while i < len(rest):
        arg = rest[i]
        if arg == "--":
            extra_args.extend(rest[i + 1 :])
            break
        if arg == "--host":
            cfg["host"] = need_val(arg)
        elif arg.startswith("--host="):
            cfg["host"] = arg.split("=", 1)[1]
            i += 1
        elif arg == "--port":
            cfg["port"] = _parse_pos_int(need_val(arg), "--port")
        elif arg.startswith("--port="):
            cfg["port"] = _parse_pos_int(arg.split("=", 1)[1], "--port")
            i += 1
        elif arg in ("--model", "--image-model"):
            cfg["model"] = os.path.expanduser(need_val(arg))
        elif arg.startswith(("--model=", "--image-model=")):
            cfg["model"] = os.path.expanduser(arg.split("=", 1)[1])
            i += 1
        elif arg == "--image-vae":
            cfg["vae"] = os.path.expanduser(need_val(arg))
        elif arg.startswith("--image-vae="):
            cfg["vae"] = os.path.expanduser(arg.split("=", 1)[1])
            i += 1
        elif arg == "--image-llm":
            cfg["llm"] = os.path.expanduser(need_val(arg))
        elif arg.startswith("--image-llm="):
            cfg["llm"] = os.path.expanduser(arg.split("=", 1)[1])
            i += 1
        elif arg == "--image-llm-vision":
            cfg["llm_vision"] = os.path.expanduser(need_val(arg))
        elif arg.startswith("--image-llm-vision="):
            cfg["llm_vision"] = os.path.expanduser(arg.split("=", 1)[1])
            i += 1
        elif arg in ("--model-name", "--image-model-name"):
            cfg["model_name"] = need_val(arg)
        elif arg.startswith(("--model-name=", "--image-model-name=")):
            cfg["model_name"] = arg.split("=", 1)[1]
            i += 1
        elif arg == "--image-offload":
            cfg["offload"] = True
            i += 1
        elif arg == "--no-image-offload":
            cfg["offload"] = False
            i += 1
        elif arg == "--image-mmap":
            cfg["mmap"] = True
            i += 1
        elif arg == "--no-image-mmap":
            cfg["mmap"] = False
            i += 1
        elif arg == "--image-vae-tiling":
            cfg["vae_tiling"] = True
            i += 1
        elif arg == "--no-image-vae-tiling":
            cfg["vae_tiling"] = False
            i += 1
        elif arg == "--steps":
            cfg["steps"] = _parse_pos_int(need_val(arg), "--steps")
        elif arg.startswith("--steps="):
            cfg["steps"] = _parse_pos_int(arg.split("=", 1)[1], "--steps")
            i += 1
        elif arg == "--width":
            cfg["width"] = _parse_pos_int(need_val(arg), "--width")
        elif arg.startswith("--width="):
            cfg["width"] = _parse_pos_int(arg.split("=", 1)[1], "--width")
            i += 1
        elif arg == "--height":
            cfg["height"] = _parse_pos_int(need_val(arg), "--height")
        elif arg.startswith("--height="):
            cfg["height"] = _parse_pos_int(arg.split("=", 1)[1], "--height")
            i += 1
        elif arg == "--ui":
            cfg["ui"] = True
            i += 1
        elif arg == "--no-ui":
            cfg["ui"] = False
            i += 1
        else:
            raise RunnerError(
                f"qwenimage21: Unknown option: {arg} (pass extra sd-server flags after --)",
                exit_code=1,
            )

    port = int(cfg["port"])
    if port < 1 or port > 65535:
        raise RunnerError(f"qwenimage21: Invalid port: {port} (must be 1..65535)", exit_code=1)

    if not rt.sd_server or not os.access(rt.sd_server, os.X_OK):
        hint = f" {rt.missing_hint}" if rt.missing_hint else ""
        raise RunnerError(f"qwenimage21: sd-server binary is missing or not executable.{hint}", exit_code=1)

    model = cfg.get("model") or ""
    if not model:
        raise RunnerError("qwenimage21: `[images].model` / `[qwenimage21].model` (or `--image-model`) is required.", exit_code=1)
    if not is_readable_nonempty_file(model):
        raise RunnerError(f"qwenimage21: Image denoiser file is missing, unreadable, or empty: {model}", exit_code=1)

    model_dir = Path(model).parent
    vae = cfg.get("vae") or str(model_dir / "qwen_image_2.1_vae_bf16.safetensors")
    if not is_readable_nonempty_file(vae):
        raise RunnerError(
            f"qwenimage21: Image VAE file is missing, unreadable, or empty: {vae} "
            f"(set `vae` or place qwen_image_2.1_vae_bf16.safetensors beside {model}).",
            exit_code=1,
        )

    llm = cfg.get("llm") or str(model_dir / "Qwen3-VL-8B-Instruct-UD-Q4_K_XL.gguf")
    if not is_readable_nonempty_file(llm):
        raise RunnerError(
            f"qwenimage21: Image text encoder GGUF is missing, unreadable, or empty: {llm} "
            f"(set `llm` or place Qwen3-VL-8B-Instruct-UD-Q4_K_XL.gguf beside {model}).",
            exit_code=1,
        )

    llm_vision = cfg.get("llm_vision") or ""
    if llm_vision and not is_readable_nonempty_file(llm_vision):
        raise RunnerError(f"qwenimage21: Image vision mmproj GGUF is missing, unreadable, or empty: {llm_vision}", exit_code=1)

    vae_tiling = cfg.get("vae_tiling")
    if vae_tiling is None:
        vae_tiling = rt.sd_backend == "vulkan"

    args: list[str] = [
        rt.sd_server,
        "--listen-ip",
        str(cfg["host"]),
        "--listen-port",
        str(port),
        "--model-name",
        str(cfg["model_name"] or "qwen-image-2.1-turbo"),
        "--diffusion-model",
        model,
        "--vae",
        vae,
        "--llm",
        llm,
        "--steps",
        str(cfg["steps"]),
        "--cfg-scale",
        "1.0",
        "--strength",
        "1.0",
        "--seed",
        "-1",
        "--sampling-method",
        "euler",
        "-W",
        str(cfg["width"]),
        "-H",
        str(cfg["height"]),
        "--diffusion-fa",
    ]
    if llm_vision:
        args.extend(["--llm_vision", llm_vision])
    if int(cfg["steps"]) == 8:
        args.extend(["--sigmas", TURBO_SIGMAS])
    if cfg.get("offload", True):
        args.append("--offload-to-cpu")
    if cfg.get("mmap", True):
        args.append("--mmap")
    if vae_tiling:
        args.extend(["--vae-tiling", "--vae-tile-overlap", "0.25"])
    if cfg.get("ui", False):
        if not rt.ui_html or not is_readable_nonempty_file(rt.ui_html):
            raise RunnerError(
                f"qwenimage21: Bundled UI file is missing or unreadable: {rt.ui_html or '<unset>'}",
                exit_code=1,
            )
        args.extend(["--serve-html-path", rt.ui_html])

    args.extend(extra_args)
    return args


def serve(argv: list[str], rt: QwenImage21Runtime) -> int:
    if has_help_flag(argv):
        print(_format_usage(rt), end="")
        return 0
    cmd = build_command(argv, rt)
    os.execvp(cmd[0], cmd)
    return 0
