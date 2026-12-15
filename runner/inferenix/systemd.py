"""Systemd user-service dispatch and cgroup v2 memory controller preflight."""

from __future__ import annotations

import os
import subprocess
import sys
from pathlib import Path

LOCAL_PASSTHROUGH_ENV = (
    "LD_LIBRARY_PATH",
    "HIP_VISIBLE_DEVICES",
    "ROCR_VISIBLE_DEVICES",
    "CUDA_VISIBLE_DEVICES",
    "GPU_DEVICE_ORDINAL",
    "HSA_OVERRIDE_GFX_VERSION",
)


class ServiceError(Exception):
    """Raised when systemd user-service management or cgroup preflight fails."""

    def __init__(self, message: str, exit_code: int = 1) -> None:
        super().__init__(message)
        self.exit_code = exit_code


def check_memory_controller(
    membership: Path = Path("/proc/self/cgroup"),
    cgroup_root: Path = Path("/sys/fs/cgroup"),
) -> None:
    """Verify cgroup v2 memory accounting and memory.stat counters before loading weights."""
    group_path: Path | None = None
    try:
        lines = membership.read_text(encoding="utf-8").splitlines()
    except OSError as exc:
        raise ServiceError(
            f"Strata requires cgroup v2 memory control for safe resident RAM and service limits ({exc})."
        ) from exc

    for line in lines:
        parts = line.split(":", 2)
        if len(parts) == 3 and parts[0] == "0" and parts[1] == "":
            rel = parts[2].rstrip("/")
            group_path = Path(str(cgroup_root) + rel)
            break

    if group_path is None:
        raise ServiceError(
            "Strata requires cgroup v2 memory control for safe resident RAM and service limits."
        )

    cur = group_path
    root_str = str(cgroup_root)
    while True:
        if cur == cgroup_root and not (cur / "memory.max").exists() and (cur / "cgroup.controllers").is_file():
            break

        max_file = cur / "memory.max"
        cur_file = cur / "memory.current"
        try:
            limit = max_file.read_text(encoding="utf-8").strip()
            current = cur_file.read_text(encoding="utf-8").strip()
        except OSError as exc:
            raise ServiceError(
                f"Strata: missing or unreadable memory controller files in {cur}.\n"
                "Check memory accounting on the parent slices and app.slice. "
                "See native/strata/TROUBLESHOOT.md."
            ) from exc

        if not current.isdigit() or (limit != "max" and not limit.isdigit()):
            raise ServiceError(
                f"Strata: missing or unreadable memory controller files in {cur}.\n"
                "Check memory accounting on the parent slices and app.slice. "
                "See native/strata/TROUBLESHOOT.md."
            )

        if limit != "max":
            stat_file = cur / "memory.stat"
            counters: dict[str, str] = {}
            try:
                for sline in stat_file.read_text(encoding="utf-8").splitlines():
                    fields = sline.split()
                    if len(fields) >= 2 and fields[0] in ("inactive_file", "file_dirty", "file_writeback"):
                        counters[fields[0]] = fields[1]
            except OSError:
                pass
            if not all(counters.get(k, "").isdigit() for k in ("inactive_file", "file_dirty", "file_writeback")):
                raise ServiceError(
                    f"Strata: missing memory.stat counters in {cur}; resident RAM detection would fail."
                )

        if cur == cgroup_root:
            break
        cur = cur.parent
        cur_str = str(cur)
        if cur_str != root_str and not cur_str.startswith(root_str + "/"):
            raise ServiceError(f"Strata: cgroup path escaped mount root: {cur}")


def _query_unit_state(unit: str) -> tuple[str, str]:
    proc = subprocess.run(
        ["systemctl", "--user", "show", unit, "-p", "LoadState", "-p", "ActiveState"],
        capture_output=True,
        text=True,
        check=False,
    )
    info = proc.stdout + proc.stderr
    if proc.returncode != 0 and "LoadState=not-found" not in info:
        raise ServiceError(
            "Cannot query the systemd user manager. Use the same login user, without sudo."
        )
    load_state = ""
    active_state = ""
    for line in proc.stdout.splitlines():
        if line.startswith("LoadState="):
            load_state = line.split("=", 1)[1].strip()
        elif line.startswith("ActiveState="):
            active_state = line.split("=", 1)[1].strip()
    if not load_state or not active_state:
        raise ServiceError("Cannot determine service state.")
    return load_state, active_state


def dispatch_service_action(
    *,
    unit: str,
    foreground_service: bool,
    argv: list[str],
) -> tuple[str, list[str], int | None]:
    """Handle optional leading start|stop|status|logs action.

    Returns (action, remaining_argv, immediate_exit_code).
    When immediate_exit_code is not None, the caller should exit with that code.
    """
    action = "foreground"
    rest = list(argv)
    if rest and rest[0] in ("start", "stop", "status", "logs"):
        action = rest.pop(0)

    if action in ("stop", "status", "logs") and rest:
        raise ServiceError(f"{action} takes no arguments.", exit_code=2)

    if action == "status":
        print(
            "Service state is not API readiness. Query the configured /health endpoint to check readiness."
        )
        os.execvp("systemctl", ["systemctl", "--user", "--no-pager", "--full", "status", unit])

    if action == "logs":
        os.execvp("journalctl", ["journalctl", "--user", f"--unit={unit}", "--follow"])

    if action != "foreground" or foreground_service:
        load_state, active_state = _query_unit_state(unit)
        if action == "stop":
            if load_state != "not-found":
                res = subprocess.run(["systemctl", "--user", "stop", unit], check=False)
                if res.returncode != 0:
                    return action, rest, res.returncode
            print("Server stopped.")
            return action, rest, 0

        if active_state in ("active", "activating", "reloading"):
            print("Already running. Use status or logs to inspect it; stop before starting again.")
            return action, rest, 0
        if active_state == "deactivating":
            raise ServiceError("Server is stopping. Wait for shutdown before starting again.")
        if load_state != "not-found":
            raise ServiceError(
                f"{unit} is still loaded although the server is not running.\n"
                "The previous launcher may still be suspended. In its original shell, run\n"
                "`jobs -l`, then `fg %N` for that launcher. Let it exit, or press Ctrl-C.\n"
                f"If no launcher remains, inspect `systemctl --user status {unit}`."
            )

    return action, rest, None


def build_systemd_run_cmd(
    *,
    unit: str,
    mode: str,
    service_mode: str,
    properties: list[str],
    cmd: list[str],
    cwd: str | None = None,
    env_map: dict[str, str] | None = None,
) -> list[str]:
    """Build a systemd-run --user command line."""
    workdir = cwd or os.getcwd()
    opts = [
        "systemd-run",
        "--user",
        "--collect",
        f"--unit={unit}",
        f"--working-directory={workdir}",
    ]
    if mode == "local":
        src_env = env_map if env_map is not None else os.environ
        for var in LOCAL_PASSTHROUGH_ENV:
            if var in src_env:
                opts.append(f"--setenv={var}={src_env[var]}")
    if service_mode == "start":
        opts.extend(
            [
                "--service-type=exec",
                "-p",
                "StandardInput=null",
                "-p",
                "StandardOutput=journal",
                "-p",
                "StandardError=journal",
            ]
        )
    else:
        opts.append("--pipe")
        if sys.stdin.isatty():
            opts.append("--pty")
        else:
            opts.append("--wait")
    for prop in properties:
        opts.extend(["-p", prop])
    opts.append("--")
    opts.extend(cmd)
    return opts


def run_in_systemd(
    *,
    unit: str,
    mode: str,
    service_mode: str,
    properties: list[str],
    cmd: list[str],
) -> int:
    """Execute cmd via systemd-run --user."""
    full_cmd = build_systemd_run_cmd(
        unit=unit,
        mode=mode,
        service_mode=service_mode,
        properties=properties,
        cmd=cmd,
    )
    if service_mode == "start":
        res = subprocess.run(full_cmd, check=False)
        if res.returncode == 0:
            print(f"Started {unit} in the background. Use `status`, `logs`, or `stop` to manage it.")
        return res.returncode
    os.execvp(full_cmd[0], full_cmd)
    return 0
