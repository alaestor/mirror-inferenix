"""Shared helpers for model family runners."""

from __future__ import annotations

import os
import shutil
import sys
from pathlib import Path


class RunnerError(Exception):
    """Raised when runner preflight, argument parsing, or execution fails."""

    def __init__(self, message: str, exit_code: int = 2) -> None:
        super().__init__(message)
        self.exit_code = exit_code


def warn(family: str, message: str) -> None:
    print(f"{family}: warning: {message}", file=sys.stderr)


def is_readable_nonempty_file(path: str | Path | None) -> bool:
    if not path:
        return False
    p = Path(path)
    try:
        return p.is_file() and os.access(p, os.R_OK) and p.stat().st_size > 0
    except OSError:
        return False


def publish_no_clobber(src: Path, dst: Path, family: str) -> None:
    """Publish staging file or directory to dst without overwriting an existing entry."""
    if dst.exists() or dst.is_symlink():
        raise RunnerError(f"{family}: Could not publish {dst} without replacing an existing entry.")
    try:
        os.rename(src, dst)
    except OSError as exc:
        raise RunnerError(f"{family}: Could not publish {dst}: {exc}") from exc


def write_private_json(path: Path, payload: str) -> None:
    """Write JSON config file with 0600 permissions atomically."""
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + f".tmp.{os.getpid()}")
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(payload)
            fh.write("\n")
        os.replace(tmp, path)
    except Exception:
        try:
            tmp.unlink(missing_ok=True)
        except OSError:
            pass
        raise


def copy_file(src: Path, dst: Path) -> None:
    dst.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(src, dst)
