"""Qwen4-35B-A3B runner (Strata q4_lite): serve and prepare."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from ..config import has_help_flag, normalize_memory_max, parse_config_args, resolve_family_config
from ..images import ImageConfigError, build_strata_images_json
from ..systemd import run_in_systemd
from . import RunnerError, copy_file, is_readable_nonempty_file, publish_no_clobber, warn, write_private_json

PACK_FILES = ("dense.bin", "index.txt", "native_experts.txt", "expert-profile.bin", "tokenizer/vocab.json")
MTP_FILES = ("dense.bin", "dense.txt", "experts.bin", "experts.txt")
MTP_EXPERT_CHOICES = ("native", "iq4_nl", "q4_0", "q8_0")


@dataclass(frozen=True)
class Qwen4Runtime:
    engine: str
    backend: str
    vision: str
    python: str
    tools_dir: str = ""
    data_dir: str = ""
    sd_cli: str = ""
    sd_backend: str = "hip"
    sd_missing_hint: str = ""
    supervised: bool = False
    service_mode: str = "foreground"
    systemd_mode: str = "nix"
    usage_cmd: str = "strata-qwen4"
    prepare_cmd: str = "nix run .#prepare-qwen4"
    has_gpu_flag: bool = False


def _check_model(model: str) -> None:
    if not is_readable_nonempty_file(model):
        raise RunnerError(
            f"qwen4: Set `[qwen4].model` in inferenix.toml or pass a readable, nonempty model GGUF. Got: {model or '<unset>'}"
        )
    if not model.endswith(".gguf"):
        warn("qwen4", f"Model path does not end in .gguf: {model}. The backend will check its format.")


def _resolve_ple_model(model: str, explicit: str) -> str:
    if explicit:
        return explicit
    suffix = "-00001-of-00002.gguf"
    if model.endswith(suffix):
        return model[: -len(suffix)] + "-00002-of-00002.gguf"
    raise RunnerError(
        f"qwen4: Could not derive PLE shard 2 from {model}. Set `[qwen4].ple_model` explicitly."
    )


def _check_pack(kind: str, path: Path) -> bool:
    files = PACK_FILES if kind == "pack" else MTP_FILES
    if not path.is_dir():
        warn("qwen4", f"No {kind} directory at {path}.")
        return False
    ok = True
    for rel in files:
        if not is_readable_nonempty_file(path / rel):
            warn("qwen4", f"Expected readable, nonempty {kind} file: {path / rel}")
            ok = False
    return ok


def _format_usage(rt: Qwen4Runtime) -> str:
    gpu_syn = " [--gpu TARGET]" if rt.has_gpu_flag else ""
    gpu_opt = (
        "  --gpu TARGET           AMD GPU target, e.g. gfx1100 (default: auto-detect)\n"
        if rt.has_gpu_flag
        else ""
    )
    return f"""Usage: {rt.usage_cmd}{gpu_syn} [--config PATH] [MODEL.gguf [PREPARED_DIR]] [SERVER_FLAGS...] [-- ENGINE_FLAGS...]

Serve Qwen4-35B-A3B via Strata q4_lite from local weights and prepared packs.

Runner options:
{gpu_opt}  --config PATH          Read PATH instead of inferenix.toml (overrides INFERENIX_CONFIG)
  --host HOST            Bind address (default: 127.0.0.1)
  --port PORT            Listen port (default: 8080)
  --model-name NAME      Served API model name (default: qwen4-35b-a3b)
  --allowed-hosts LIST   Comma-separated HTTP Host header allowlist
  --image-model PATH     Qwen-Image-2.1-Turbo denoiser GGUF (enables /v1/images/generations)
  --image-vae PATH       Image VAE safetensors (auto-discovered beside --image-model)
  --image-llm PATH       Image text encoder GGUF (auto-discovered beside --image-model)
  --image-gpu-policy P   Image GPU policy: auto, keep, shrink (CUDA only), or unload
  --image-reload P       Reload policy after unload: lazy or eager
  --[no-]image-offload   Toggle --offload-to-cpu for sd-cli
  --[no-]image-mmap      Toggle --mmap for sd-cli
  --[no-]image-vae-tiling Toggle --vae-tiling for sd-cli
  -h, --help             Show this help and exit

Pass-through flags:
  SERVER_FLAGS           Extra flags forwarded to Strata's HTTP server (serve.server)
  -- ENGINE_FLAGS        Literal '--' separator followed by flags forwarded to strata

Config: reads --config, INFERENIX_CONFIG, or inferenix.toml (see inferenix.toml.example and docs/config.md).
"""


def _parse_serve_cli(
    argv: list[str],
    cfg: dict[str, Any],
    images_cfg: dict[str, Any],
) -> tuple[list[str], list[str]]:
    server_extra: list[str] = []
    engine_extra: list[str] = []
    pos_idx = 0
    i = 0

    def need_val(flag: str) -> str:
        nonlocal i
        if i + 1 >= len(argv) or not argv[i + 1]:
            raise RunnerError(f"qwen4: {flag} requires a value.")
        val = argv[i + 1]
        i += 2
        return val

    while i < len(argv):
        arg = argv[i]
        if arg == "--":
            engine_extra.extend(argv[i + 1 :])
            break
        if arg == "--engine" or arg.startswith("--engine="):
            raise RunnerError("qwen4: --engine is managed by this runner. Pass engine flags after '--'.")
        if arg == "--host":
            cfg["host"] = need_val(arg)
        elif arg.startswith("--host="):
            cfg["host"] = arg.split("=", 1)[1]
            i += 1
        elif arg == "--port":
            val = need_val(arg)
            try:
                cfg["port"] = int(val)
            except ValueError as exc:
                raise RunnerError(f"qwen4: Invalid port: {val}") from exc
        elif arg.startswith("--port="):
            val = arg.split("=", 1)[1]
            try:
                cfg["port"] = int(val)
            except ValueError as exc:
                raise RunnerError(f"qwen4: Invalid port: {val}") from exc
            i += 1
        elif arg in ("--model-name", "--alias", "-a"):
            cfg["model_name"] = need_val(arg)
        elif arg.startswith(("--model-name=", "--alias=")):
            val = arg.split("=", 1)[1]
            if not val:
                raise RunnerError("qwen4: --model-name requires a value.")
            cfg["model_name"] = val
            i += 1
        elif arg == "--allowed-hosts":
            raw = need_val(arg)
            cfg["allowed_hosts"] = [h.strip() for h in raw.split(",") if h.strip()]
        elif arg.startswith("--allowed-hosts="):
            raw = arg.split("=", 1)[1]
            cfg["allowed_hosts"] = [h.strip() for h in raw.split(",") if h.strip()]
            i += 1
        elif arg == "--image-model":
            images_cfg["model"] = os.path.expanduser(need_val(arg))
            images_cfg["enabled"] = True
        elif arg.startswith("--image-model="):
            val = arg.split("=", 1)[1]
            if not val:
                raise RunnerError("qwen4: --image-model requires a value.")
            images_cfg["model"] = os.path.expanduser(val)
            images_cfg["enabled"] = True
            i += 1
        elif arg == "--image-vae":
            images_cfg["vae"] = os.path.expanduser(need_val(arg))
        elif arg.startswith("--image-vae="):
            val = arg.split("=", 1)[1]
            if not val:
                raise RunnerError("qwen4: --image-vae requires a value.")
            images_cfg["vae"] = os.path.expanduser(val)
            i += 1
        elif arg == "--image-llm":
            images_cfg["llm"] = os.path.expanduser(need_val(arg))
        elif arg.startswith("--image-llm="):
            val = arg.split("=", 1)[1]
            if not val:
                raise RunnerError("qwen4: --image-llm requires a value.")
            images_cfg["llm"] = os.path.expanduser(val)
            i += 1
        elif arg == "--image-gpu-policy":
            images_cfg["gpu_policy"] = need_val(arg)
        elif arg.startswith("--image-gpu-policy="):
            val = arg.split("=", 1)[1]
            if not val:
                raise RunnerError("qwen4: --image-gpu-policy requires a value.")
            images_cfg["gpu_policy"] = val
            i += 1
        elif arg == "--image-reload":
            images_cfg["reload"] = need_val(arg)
        elif arg.startswith("--image-reload="):
            val = arg.split("=", 1)[1]
            if not val:
                raise RunnerError("qwen4: --image-reload requires a value.")
            images_cfg["reload"] = val
            i += 1
        elif arg == "--image-offload":
            images_cfg["offload"] = True
            i += 1
        elif arg == "--no-image-offload":
            images_cfg["offload"] = False
            i += 1
        elif arg == "--image-mmap":
            images_cfg["mmap"] = True
            i += 1
        elif arg == "--no-image-mmap":
            images_cfg["mmap"] = False
            i += 1
        elif arg == "--image-vae-tiling":
            images_cfg["vae_tiling"] = True
            i += 1
        elif arg == "--no-image-vae-tiling":
            images_cfg["vae_tiling"] = False
            i += 1
        elif not arg.startswith("-") and pos_idx < 2:
            if pos_idx == 0:
                cfg["model"] = os.path.expanduser(arg)
            else:
                cfg["prepared_dir"] = os.path.expanduser(arg)
            pos_idx += 1
            i += 1
        else:
            server_extra.append(arg)
            i += 1

    return server_extra, engine_extra


def build_serve_plan(
    argv: list[str],
    rt: Qwen4Runtime,
) -> tuple[dict[str, Any], list[str], list[str]]:
    """Resolve config, validate inputs, and return (strata_json_cfg, server_cmd, systemd_props)."""
    cli_config, rest = parse_config_args(argv)
    cfg, images_cfg, _ = resolve_family_config("qwen4", cli_config)
    server_extra, engine_extra = _parse_serve_cli(rest, cfg, images_cfg)

    model = cfg.get("model") or ""
    _check_model(model)
    ple_model = _resolve_ple_model(model, cfg.get("ple_model") or "")
    if not is_readable_nonempty_file(ple_model):
        raise RunnerError(
            f"qwen4: PLE shard 2 is missing or unreadable: {ple_model}. "
            "Set `[qwen4].ple_model` or place shard 2 beside shard 1."
        )

    mmproj = cfg.get("mmproj") or ""
    if mmproj and not is_readable_nonempty_file(mmproj):
        raise RunnerError(f"qwen4: Vision projector (mmproj) is not a readable, nonempty file: {mmproj}")

    prepared_dir = Path(cfg["prepared_dir"])
    trunk = prepared_dir / "trunk40.gguf"
    pack = prepared_dir / "pack"
    mtp = prepared_dir / "mtp"

    if not is_readable_nonempty_file(trunk):
        raise RunnerError(f"qwen4: Missing prepared trunk {trunk}. Run `{rt.prepare_cmd}` first.")
    if not _check_pack("pack", pack):
        raise RunnerError(f"qwen4: Prepared pack is incomplete at {pack}. Run `{rt.prepare_cmd}` first.")

    try:
        images_json, need_elastic = build_strata_images_json(
            images_cfg,
            sd_cli=rt.sd_cli,
            sd_backend=rt.sd_backend,
            missing_hint=rt.sd_missing_hint,
        )
    except ImageConfigError as exc:
        raise RunnerError(f"qwen4: {exc}") from exc

    # DFlash2 resolution
    use_dflash2 = cfg.get("use_dflash2")
    dflash2_model = cfg.get("dflash2_model") or ""
    want_dflash2 = bool(use_dflash2) if use_dflash2 is not None else bool(dflash2_model)
    dflash2_pack = ""
    dflash2_active = False

    if want_dflash2:
        if dflash2_model:
            if not is_readable_nonempty_file(dflash2_model):
                raise RunnerError(f"qwen4: DFlash2 pack is missing or unreadable: {dflash2_model}")
            dflash2_pack = dflash2_model
            dflash2_active = True
        else:
            default_pack = prepared_dir / "dflash2" / "dflash2.pack"
            if is_readable_nonempty_file(default_pack):
                dflash2_pack = str(default_pack)
                dflash2_active = True
            else:
                df2_dir = prepared_dir / "dflash2"
                matches = sorted(df2_dir.glob("*.pack")) if df2_dir.is_dir() else []
                if len(matches) == 1 and is_readable_nonempty_file(matches[0]):
                    dflash2_pack = str(matches[0])
                    dflash2_active = True
                else:
                    warn(
                        "qwen4",
                        f"`qwen4.use_dflash2` is enabled, but no DFlash2 pack exists under {df2_dir}. "
                        "Serving without DFlash2.",
                    )

    spec = cfg.get("spec")
    if spec is None:
        spec = 5 if dflash2_active else 4

    engine_args: list[str] = [
        "--pack",
        str(pack),
        "--native",
        str(trunk),
        "--native-dense-gguf",
        str(trunk),
        "--ple-gguf",
        ple_model,
        "--expert-profile",
        str(pack / "expert-profile.bin"),
        "--expert-cache",
        "auto",
        "--prefill",
        str(cfg["prefill"]),
        "--max-context",
        str(cfg["ctx"]),
        "--kv",
        str(cfg["kv"]),
        "--ple-io",
        str(cfg["ple_io"]),
        "--spec",
        str(spec),
        "--vram-reserve-mib",
        str(cfg["vram_reserve_mib"]),
    ]

    ram_cap = cfg.get("ram_cap_gib")
    if ram_cap is not None and ram_cap > 0:
        engine_args.extend(["--resident-budget-gib", str(ram_cap)])

    threads = cfg.get("threads")
    if threads is not None:
        engine_args.extend(["--pool-workers", str(threads)])

    conv_cache = cfg.get("conversation_cache_mib")
    if conv_cache is not None and conv_cache > 0:
        engine_args.extend(["--conversation-cache-mib", str(conv_cache)])

    drafting_mode = ""
    if dflash2_active:
        drafting_mode = "manual"
        draft_conf = cfg.get("draft_conf", 0.5)
        engine_args.extend(
            [
                "--draft",
                "dflash2",
                "--draft-model",
                dflash2_pack,
                "--draft-tap",
                "block-input",
                "--draft-fallback",
                "none",
                "--draft-conf",
                str(draft_conf),
            ]
        )
        candidates = [
            prepared_dir / "dflash2" / "draft_vocab.bin",
            mtp / "draft_vocab.bin",
        ]
        if rt.data_dir:
            candidates.append(Path(rt.data_dir) / "draft_vocab.bin")
        for cand in candidates:
            if is_readable_nonempty_file(cand):
                engine_args.extend(["--mtp-draft-vocab", str(cand)])
                break
    elif cfg.get("use_mtp", False):
        if mtp.is_dir():
            if not _check_pack("mtp", mtp):
                warn("qwen4", "Trying the supplied draft pack anyway.")
            engine_args.extend(["--mtp", str(mtp)])
            if cfg.get("spec_min_p") is not None:
                engine_args.extend(["--spec-min-p", str(cfg["spec_min_p"])])
        else:
            warn("qwen4", f"`qwen4.use_mtp` is enabled, but no draft pack exists at {mtp}. Serving without MTP.")

    vision_json: dict[str, Any] | None = None
    if mmproj:
        engine_args.append("--vision")
        vthreads = cfg.get("vision_threads") or threads or 4
        vision_json = {
            "exe": rt.vision,
            "mmproj": mmproj,
            "model": str(trunk),
            "gpu": False,
            "max_tokens": int(cfg["vision_tokens"]),
            "threads": int(vthreads),
        }

    if need_elastic and "--vram-elastic" not in engine_extra:
        engine_args.append("--vram-elastic")
    engine_args.extend(engine_extra)

    sampling_json: dict[str, Any] = {}
    for skey in ("temperature", "top_p", "top_k", "min_p"):
        if cfg.get(skey) is not None:
            sampling_json[skey] = cfg[skey]

    env_json: dict[str, str] = {"STRATA_NO_ARENA_THP": "1"}
    if cfg.get("spec_cost", False):
        env_json["STRATA_SPEC_COST"] = "1"
    if rt.backend == "hip" and cfg.get("rdna23", True):
        env_json["STRATA_RDNA23"] = "1"
        if cfg.get("rdna23_exact", False):
            env_json["STRATA_RDNA23_EXACT"] = "1"
    if cfg.get("ram_headroom_gib") is not None:
        hval = cfg["ram_headroom_gib"]
        env_json["STRATA_RESIDENT_HEADROOM_GIB"] = str(int(hval) if float(hval).is_integer() else hval)

    strata_cfg: dict[str, Any] = {
        "exe": rt.engine,
        "model_name": cfg["model_name"],
        "args": engine_args,
        "env": env_json,
    }
    if rt.backend:
        strata_cfg["backend"] = rt.backend
    if drafting_mode:
        strata_cfg["drafting"] = drafting_mode
    if vision_json is not None:
        strata_cfg["vision"] = vision_json
    if images_json is not None:
        strata_cfg["images"] = images_json
    if sampling_json:
        strata_cfg["sampling"] = sampling_json
    allowed_hosts = cfg.get("allowed_hosts") or []
    if allowed_hosts:
        strata_cfg["allowed_hosts"] = allowed_hosts

    runtime_dir = Path(os.environ.get("RUNTIME_DIRECTORY") or os.environ.get("XDG_RUNTIME_DIR") or "/tmp")
    cfg_file = runtime_dir / f"inferenix-qwen4-{cfg['port']}.json"

    server_cmd = [
        rt.python,
        "-m",
        "serve.server",
        "--engine",
        "strata",
        "--config",
        str(cfg_file),
        "--tokenizer",
        str(pack / "tokenizer"),
        "--offline",
        "--host",
        str(cfg["host"]),
        "--port",
        str(cfg["port"]),
        *server_extra,
    ]

    mem_max = normalize_memory_max(cfg.get("memory_max"))
    systemd_props = [f"MemoryMax={mem_max}", "MemorySwapMax=0"]
    return strata_cfg, server_cmd, systemd_props


def serve(argv: list[str], rt: Qwen4Runtime) -> int:
    if has_help_flag(argv):
        print(_format_usage(rt), end="")
        return 0

    strata_cfg, server_cmd, systemd_props = build_serve_plan(argv, rt)
    cfg_file = Path(server_cmd[server_cmd.index("--config") + 1])
    write_private_json(cfg_file, json.dumps(strata_cfg, indent=2))

    if rt.supervised:
        return run_in_systemd(
            unit="strata-qwen4.service",
            mode=rt.systemd_mode,
            service_mode=rt.service_mode,
            properties=systemd_props,
            cmd=server_cmd,
        )

    os.execvp(server_cmd[0], server_cmd)
    return 0


def prepare(argv: list[str], rt: Qwen4Runtime) -> int:
    cli_config, rest = parse_config_args(argv)
    if rest and rest[0] in ("-h", "--help"):
        print("Usage: prepare-qwen4 [--config PATH] [MODEL.gguf OUTPUT_DIR [MTP_SOURCE]]")
        return 0

    cfg, _, _ = resolve_family_config("qwen4", cli_config)
    if len(rest) == 0:
        pass
    elif len(rest) in (2, 3):
        cfg["model"] = os.path.expanduser(rest[0])
        cfg["prepared_dir"] = os.path.expanduser(rest[1])
        if len(rest) == 3:
            cfg["mtp_source"] = os.path.expanduser(rest[2])
    else:
        raise RunnerError("qwen4: Usage: prepare-qwen4 [--config PATH] [MODEL.gguf OUTPUT_DIR [MTP_SOURCE]]")

    model = cfg.get("model") or ""
    _check_model(model)
    out_str = cfg.get("prepared_dir") or ""
    if not out_str:
        raise RunnerError("qwen4: Output directory must not be empty.")
    out = Path(out_str)
    draft = cfg.get("mtp_source") or ""
    dflash2_src = cfg.get("dflash2_source") or ""

    trunk = out / "trunk40.gguf"
    pack = out / "pack"
    mtp = out / "mtp"
    dflash2_dir = out / "dflash2"

    want_trunk = not (trunk.exists() or trunk.is_symlink())
    if not want_trunk and not is_readable_nonempty_file(trunk):
        warn("qwen4", f"Keeping existing {trunk} as-is, but it is not a readable nonempty file.")

    want_pack = not (pack.exists() or pack.is_symlink())
    if not want_pack and not _check_pack("pack", pack):
        warn("qwen4", "Keeping the existing pack as-is. Use a fresh output directory to rebuild it.")

    want_mtp = not (mtp.exists() or mtp.is_symlink())
    if not want_mtp and not _check_pack("mtp", mtp):
        warn("qwen4", "Keeping the existing draft pack as-is. Use a fresh output directory to rebuild it.")
    if want_mtp:
        if not draft:
            want_mtp = False
        elif not is_readable_nonempty_file(draft):
            raise RunnerError(f"qwen4: MTP source is not a readable, nonempty file: {draft}")

    want_dflash2 = not (dflash2_dir.exists() or dflash2_dir.is_symlink())
    if want_dflash2:
        if not dflash2_src:
            want_dflash2 = False
        else:
            df2_p = Path(dflash2_src)
            if df2_p.is_dir():
                if not (
                    is_readable_nonempty_file(df2_p / "model.safetensors")
                    and is_readable_nonempty_file(df2_p / "config.json")
                ):
                    raise RunnerError(
                        f"qwen4: DFlash2 source directory must contain readable model.safetensors and config.json: {dflash2_src}"
                    )
            elif not is_readable_nonempty_file(df2_p):
                raise RunnerError(f"qwen4: DFlash2 source is not a readable directory or .pack file: {dflash2_src}")

    if not any((want_trunk, want_pack, want_mtp, want_dflash2)):
        print(f"No packs to prepare in {out}.")
        return 0

    tools = Path(rt.tools_dir)
    out.mkdir(parents=True, exist_ok=True)
    work = Path(tempfile.mkdtemp(prefix=".prepare.", dir=out))
    try:
        if want_trunk:
            subprocess.run(
                [rt.python, str(tools / "qwen4_split_gguf.py"), "--gguf", model, "--out", str(work / "trunk40.gguf")],
                check=True,
            )
            publish_no_clobber(work / "trunk40.gguf", trunk, "qwen4")
            print(f"Prepared {trunk}")

        if want_pack:
            subprocess.run(
                [rt.python, str(tools / "iq_pack.py"), "--gguf", str(trunk), "--out", str(work / "pack"), "--compat-bf16"],
                check=True,
            )
            subprocess.run(
                [
                    rt.python,
                    str(tools / "make_profile.py"),
                    "--no-base",
                    "--n-layer",
                    "40",
                    "--n-expert",
                    "256",
                    "--out",
                    str(work / "pack" / "expert-profile.bin"),
                ],
                check=True,
            )
            if not _check_pack("pack", work / "pack"):
                raise RunnerError("qwen4: Prepared pack failed validation.")
            publish_no_clobber(work / "pack", pack, "qwen4")
            print(f"Prepared {pack}")

        if want_mtp:
            mtp_experts = cfg.get("mtp_experts") or ""
            if mtp_experts and mtp_experts not in MTP_EXPERT_CHOICES:
                raise RunnerError(
                    f"qwen4: `qwen4.mtp_experts` must be one of: {', '.join(MTP_EXPERT_CHOICES)}. Got: {mtp_experts}"
                )
            if draft.endswith(".safetensors"):
                mtp_experts = mtp_experts or "q8_0"
                if mtp_experts == "native":
                    raise RunnerError(
                        "qwen4: `mtp_experts = \"native\"` is only supported for GGUF MTP sources; "
                        "use q8_0, iq4_nl, or q4_0 for safetensors."
                    )
                subprocess.run(
                    [
                        rt.python,
                        str(tools / "qwen4_mtp_rt.py"),
                        "--safetensors",
                        draft,
                        "--out",
                        str(work / "mtp"),
                        "--experts",
                        mtp_experts,
                    ],
                    check=True,
                )
            else:
                mtp_experts = mtp_experts or "native"
                subprocess.run(
                    [
                        rt.python,
                        str(tools / "qwen4_mtp_rt.py"),
                        "--gguf",
                        draft,
                        "--out",
                        str(work / "mtp"),
                        "--experts",
                        mtp_experts,
                    ],
                    check=True,
                )
            if rt.data_dir and is_readable_nonempty_file(Path(rt.data_dir) / "draft_vocab.bin"):
                copy_file(Path(rt.data_dir) / "draft_vocab.bin", work / "mtp" / "draft_vocab.bin")
            if not _check_pack("mtp", work / "mtp"):
                raise RunnerError("qwen4: Prepared MTP pack failed validation.")
            publish_no_clobber(work / "mtp", mtp, "qwen4")
            print(f"Prepared {mtp}")

        if want_dflash2:
            df2_work = work / "dflash2"
            df2_work.mkdir(parents=True, exist_ok=True)
            df2_p = Path(dflash2_src)
            if df2_p.is_dir():
                subprocess.run(
                    [
                        rt.python,
                        str(tools / "dflash2_pack.py"),
                        str(df2_p / "model.safetensors"),
                        str(df2_p / "config.json"),
                        str(df2_work / "dflash2.pack"),
                        "--q4_0",
                        "--q4_0-selector",
                    ],
                    check=True,
                )
            else:
                copy_file(df2_p, df2_work / "dflash2.pack")
            if rt.data_dir and is_readable_nonempty_file(Path(rt.data_dir) / "draft_vocab.bin"):
                copy_file(Path(rt.data_dir) / "draft_vocab.bin", df2_work / "draft_vocab.bin")
            if not is_readable_nonempty_file(df2_work / "dflash2.pack"):
                raise RunnerError(f"qwen4: DFlash2 pack output is missing or empty: {df2_work / 'dflash2.pack'}")
            publish_no_clobber(df2_work, dflash2_dir, "qwen4")
            print(f"Prepared {dflash2_dir}")
    finally:
        shutil.rmtree(work, ignore_errors=True)
    return 0
