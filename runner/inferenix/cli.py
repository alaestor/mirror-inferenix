"""Unified CLI entrypoint for inferenix runners, preflight, and mkdocs.

Nix wrappers and native scripts pass runtime binary paths via environment variables
(INFERENIX_RT_*) and forward user CLI arguments unchanged after the subcommand.
"""

from __future__ import annotations

import os
import sys

from . import mkdocs
from .config import ConfigError, parse_config_args, resolve_family_config
from .runners import RunnerError, inkling2mini, qwen4, qwen36, qwen38, qwenimage21
from .systemd import ServiceError, check_memory_controller, dispatch_service_action


def _rt_env(name: str, default: str = "") -> str:
    return os.environ.get(f"INFERENIX_RT_{name}", default)


def _rt_bool(name: str, default: bool = False) -> bool:
    raw = os.environ.get(f"INFERENIX_RT_{name}")
    if raw is None:
        return default
    return raw.lower() in ("1", "true", "yes", "on")


def main(argv: list[str] | None = None) -> int:
    args = list(sys.argv[1:] if argv is None else argv)
    if not args or args[0] in ("-h", "--help"):
        print(
            "Usage: inferenix <subcommand> [args...]\n\n"
            "Subcommands:\n"
            "  qwen4 | prepare-qwen4\n"
            "  qwen38 | prepare-qwen38\n"
            "  qwen36\n"
            "  qwenimage21\n"
            "  inkling2mini-maya | inkling2mini-strata\n"
            "  service-dispatch <unit> <foreground_service:0|1> <target_cmd...> -- [user_args...]\n"
            "  memory-preflight -- <cmd...>\n"
            "  get-gpu <family> [--config PATH]\n"
            "  mkdocs [--write|--check] [--root DIR]\n"
        )
        return 0

    cmd, rest = args[0], args[1:]
    try:
        if cmd == "mkdocs":
            return mkdocs.main(rest)

        if cmd == "memory-preflight":
            if rest and rest[0] == "--":
                rest = rest[1:]
            check_memory_controller()
            if rest:
                os.execvp(rest[0], rest)
            return 0

        if cmd == "get-gpu":
            family = rest[0] if rest else "shared"
            cli_cfg, _ = parse_config_args(rest[1:])
            cfg, _, _ = resolve_family_config(family, cli_cfg)
            gpu = cfg.get("gpu") or ""
            if gpu:
                print(gpu)
            return 0

        if cmd == "service-dispatch":
            if "--" not in rest or len(rest) < 4:
                raise RunnerError("service-dispatch: invalid arguments.")
            sep = rest.index("--")
            unit = rest[0]
            fg_service = rest[1] in ("1", "true")
            mode = rest[2]
            target_cmd = rest[3:sep]
            user_args = rest[sep + 1 :]
            action, rem_args, exit_code = dispatch_service_action(
                unit=unit,
                foreground_service=fg_service,
                argv=user_args,
            )
            if exit_code is not None:
                return exit_code
            os.environ["INFERENIX_SERVICE_MODE"] = action
            if mode == "nix":
                os.execvp("nix", ["nix", "run", *target_cmd, "--", *rem_args])
            os.execvp(target_cmd[0], [*target_cmd, *rem_args])

        if cmd == "qwen4":
            rt = qwen4.Qwen4Runtime(
                engine=_rt_env("ENGINE"),
                backend=_rt_env("BACKEND", "hip"),
                vision=_rt_env("VISION"),
                python=_rt_env("PYTHON", sys.executable),
                tools_dir=_rt_env("TOOLS_DIR"),
                data_dir=_rt_env("DATA_DIR"),
                sd_cli=_rt_env("SD_CLI"),
                sd_backend=_rt_env("SD_BACKEND", "hip"),
                sd_missing_hint=_rt_env("SD_MISSING_HINT"),
                supervised=_rt_bool("SUPERVISED"),
                service_mode=os.environ.get("INFERENIX_SERVICE_MODE", "foreground"),
                systemd_mode=_rt_env("SYSTEMD_MODE", "nix"),
                usage_cmd=_rt_env("USAGE_CMD", "strata-qwen4"),
                prepare_cmd=_rt_env("PREPARE_CMD", "nix run .#prepare-qwen4"),
                has_gpu_flag=_rt_bool("HAS_GPU_FLAG"),
            )
            return qwen4.serve(rest, rt)

        if cmd == "prepare-qwen4":
            rt = qwen4.Qwen4Runtime(
                engine="",
                backend="",
                vision="",
                python=_rt_env("PYTHON", sys.executable),
                tools_dir=_rt_env("TOOLS_DIR"),
                data_dir=_rt_env("DATA_DIR"),
            )
            return qwen4.prepare(rest, rt)

        if cmd == "qwen38":
            preflight_raw = _rt_env("PREFLIGHT_CMD")
            preflight_cmd = tuple(preflight_raw.split("\0")) if preflight_raw else ()
            rt = qwen38.Qwen38Runtime(
                engine=_rt_env("ENGINE"),
                backend=_rt_env("BACKEND", "hip"),
                vision=_rt_env("VISION"),
                python=_rt_env("PYTHON", sys.executable),
                tools_dir=_rt_env("TOOLS_DIR"),
                data_dir=_rt_env("DATA_DIR"),
                sd_cli=_rt_env("SD_CLI"),
                sd_backend=_rt_env("SD_BACKEND", "hip"),
                sd_missing_hint=_rt_env("SD_MISSING_HINT"),
                supervised=_rt_bool("SUPERVISED"),
                service_mode=os.environ.get("INFERENIX_SERVICE_MODE", "foreground"),
                systemd_mode=_rt_env("SYSTEMD_MODE", "nix"),
                preflight_cmd=preflight_cmd,
                usage_cmd=_rt_env("USAGE_CMD", "strata-qwen38"),
                prepare_cmd=_rt_env("PREPARE_CMD", "nix run .#prepare-qwen38"),
                has_gpu_flag=_rt_bool("HAS_GPU_FLAG"),
            )
            return qwen38.serve(rest, rt)

        if cmd == "prepare-qwen38":
            rt = qwen38.Qwen38Runtime(
                engine="",
                backend="",
                vision="",
                python=_rt_env("PYTHON", sys.executable),
                tools_dir=_rt_env("TOOLS_DIR"),
                data_dir=_rt_env("DATA_DIR"),
            )
            return qwen38.prepare(rest, rt)

        if cmd == "qwen36":
            rt = qwen36.Qwen36Runtime(
                unbiased_strata=_rt_env("UNBIASED_STRATA"),
                service_mode=os.environ.get("INFERENIX_SERVICE_MODE", "foreground"),
                systemd_mode=_rt_env("SYSTEMD_MODE", "nix"),
                usage_cmd=_rt_env("USAGE_CMD", "strata-qwen36"),
            )
            return qwen36.serve(rest, rt)

        if cmd == "qwenimage21":
            rt = qwenimage21.QwenImage21Runtime(
                sd_server=_rt_env("SD_SERVER"),
                sd_backend=_rt_env("SD_BACKEND", "hip"),
                ui_html=_rt_env("UI_HTML"),
                missing_hint=_rt_env("SD_MISSING_HINT"),
                usage_cmd=_rt_env("USAGE_CMD", "inferenix-qwenimage21"),
            )
            return qwenimage21.serve(rest, rt)

        if cmd == "inkling2mini-maya":
            rt = inkling2mini.MayaRuntime(
                engine=_rt_env("ENGINE"),
                vision=_rt_env("VISION"),
                python=_rt_env("PYTHON", sys.executable),
                server_py=_rt_env("SERVER_PY"),
                tokenizer_tool=_rt_env("TOKENIZER_TOOL"),
                chat_template=_rt_env("CHAT_TEMPLATE"),
                usage_cmd=_rt_env("USAGE_CMD", "inkling2mini-maya"),
                has_gpu_flag=_rt_bool("HAS_GPU_FLAG"),
            )
            return inkling2mini.serve_maya(rest, rt)

        if cmd == "inkling2mini-strata":
            rt = inkling2mini.StrataInklingRuntime(
                frontend=_rt_env("FRONTEND"),
                engine=_rt_env("ENGINE"),
                usage_cmd=_rt_env("USAGE_CMD", "inkling2mini-strata"),
                has_gpu_flag=_rt_bool("HAS_GPU_FLAG"),
            )
            return inkling2mini.serve_strata(rest, rt)

        print(f"inferenix: unknown subcommand: {cmd}", file=sys.stderr)
        return 2
    except ConfigError as exc:
        print(f"config error: {exc}", file=sys.stderr)
        return 2
    except ServiceError as exc:
        print(str(exc), file=sys.stderr)
        return exc.exit_code
    except RunnerError as exc:
        print(str(exc), file=sys.stderr)
        return exc.exit_code


if __name__ == "__main__":
    raise SystemExit(main())
