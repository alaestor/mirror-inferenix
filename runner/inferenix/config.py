"""TOML configuration loading, semver validation, and layered section resolution."""

from __future__ import annotations

import os
import re
import sys
import tomllib
from pathlib import Path
from typing import Any

from . import (
    CONFIG_ENV_VAR,
    CONFIG_MAJOR,
    CONFIG_VERSION,
    DEFAULT_CONFIG_FILENAME,
)
from .schema import (
    IMAGES_FIELDS,
    SECTIONS_BY_NAME,
    FieldSpec,
    effective_fields,
)

SEMVER_RE = re.compile(r"^(\d+)\.(\d+)\.(\d+)$")
EFFORT_NAMES = frozenset({"none", "minimal", "low", "medium", "high", "xhigh", "max"})


class ConfigError(Exception):
    """Raised when configuration loading or validation fails."""


def parse_config_args(argv: list[str]) -> tuple[str | None, list[str]]:
    """Extract --config PATH / --config=PATH before literal '--', returning (path, remaining)."""
    selected: str | None = None
    remaining: list[str] = []
    i = 0
    while i < len(argv):
        arg = argv[i]
        if arg == "--":
            remaining.extend(argv[i:])
            break
        if arg == "--config":
            if i + 1 >= len(argv) or not argv[i + 1] or argv[i + 1].startswith("-"):
                raise ConfigError("--config requires a nonempty path.")
            selected = argv[i + 1]
            i += 2
            continue
        if arg.startswith("--config="):
            val = arg.split("=", 1)[1]
            if not val:
                raise ConfigError("--config requires a nonempty path.")
            selected = val
            i += 1
            continue
        remaining.append(arg)
        i += 1
    return selected, remaining


def has_help_flag(argv: list[str]) -> bool:
    for arg in argv:
        if arg == "--":
            return False
        if arg in ("-h", "--help"):
            return True
    return False


def expand_path(value: str) -> str:
    if not value:
        return ""
    return os.path.expanduser(value)


def validate_effort(value: Any, *, key: str, allow_auto: bool) -> str | float:
    if isinstance(value, bool):
        raise ConfigError(f"{key}: expected effort string or number in 0..0.99, got boolean.")
    if isinstance(value, (int, float)):
        fval = float(value)
        if 0.0 <= fval <= 0.99:
            return fval
        raise ConfigError(f"{key}: numeric effort must be between 0 and 0.99 (got {value}).")
    if isinstance(value, str):
        if value == "auto":
            if allow_auto:
                return "auto"
            raise ConfigError(f"{key}: 'auto' is not allowed here.")
        if value in EFFORT_NAMES:
            return value
        try:
            fval = float(value)
        except ValueError as exc:
            raise ConfigError(
                f"{key}: unsupported effort {value!r}. Use none, minimal, low, medium, high, xhigh, max"
                + (", auto" if allow_auto else "")
                + ", or a decimal in 0..0.99."
            ) from exc
        if 0.0 <= fval <= 0.99:
            return fval
        raise ConfigError(f"{key}: numeric effort must be between 0 and 0.99 (got {value}).")
    raise ConfigError(f"{key}: expected effort string or number in 0..0.99, got {type(value).__name__}.")


def _validate_value(spec: FieldSpec, value: Any, *, key: str) -> Any:
    if spec.kind == "bool":
        if not isinstance(value, bool):
            raise ConfigError(f"{key}: expected boolean (true/false), got {type(value).__name__}.")
        return value

    if spec.kind == "int":
        if isinstance(value, bool) or not isinstance(value, int):
            raise ConfigError(f"{key}: expected integer, got {type(value).__name__}.")
        if spec.min_value is not None and value < spec.min_value:
            raise ConfigError(f"{key}: must be >= {spec.min_value} (got {value}).")
        if spec.max_value is not None and value > spec.max_value:
            raise ConfigError(f"{key}: must be <= {spec.max_value} (got {value}).")
        return value

    if spec.kind == "float":
        if isinstance(value, bool) or not isinstance(value, (int, float)):
            raise ConfigError(f"{key}: expected number, got {type(value).__name__}.")
        fval = float(value)
        if spec.min_value is not None and fval < spec.min_value:
            raise ConfigError(f"{key}: must be >= {spec.min_value} (got {value}).")
        if spec.max_value is not None and fval > spec.max_value:
            raise ConfigError(f"{key}: must be <= {spec.max_value} (got {value}).")
        return fval

    if spec.kind == "int_or_str":
        if isinstance(value, bool) or not isinstance(value, (int, str)):
            raise ConfigError(f"{key}: expected integer or string, got {type(value).__name__}.")
        if isinstance(value, int) and value < 1:
            raise ConfigError(f"{key}: must be >= 1 (got {value}).")
        return str(value)

    if spec.kind == "str_list":
        if not isinstance(value, list) or not all(isinstance(x, str) for x in value):
            raise ConfigError(f"{key}: expected list of strings.")
        return [x.strip() for x in value if x.strip()]

    if spec.kind == "effort":
        return validate_effort(value, key=key, allow_auto=(spec.name == "reasoning_effort"))

    if spec.kind in ("str", "path"):
        if not isinstance(value, str):
            raise ConfigError(f"{key}: expected string, got {type(value).__name__}.")
        if spec.choices and value and value not in spec.choices:
            choices = ", ".join(map(str, spec.choices))
            raise ConfigError(f"{key}: invalid value {value!r} (expected one of: {choices}).")
        return expand_path(value) if spec.kind == "path" else value

    raise ConfigError(f"{key}: internal error: unknown field kind {spec.kind!r}.")


def _validate_semver(raw: Any, path: Path) -> None:
    if raw is None:
        raise ConfigError(
            f"{path}: missing required top-level `config_version = \"{CONFIG_VERSION}\"`. "
            "See inferenix.toml.example and docs/config-changelog.md."
        )
    if not isinstance(raw, str):
        raise ConfigError(f"{path}: `config_version` must be a semver string (e.g. \"{CONFIG_VERSION}\").")
    m = SEMVER_RE.match(raw)
    if not m:
        raise ConfigError(f"{path}: invalid `config_version` {raw!r} (expected MAJOR.MINOR.PATCH).")
    major, minor, _patch = int(m.group(1)), int(m.group(2)), int(m.group(3))
    cur_minor = int(CONFIG_VERSION.split(".")[1])
    if major != CONFIG_MAJOR:
        raise ConfigError(
            f"{path}: unsupported config_version {raw!r}; this runner uses {CONFIG_VERSION}. "
            "Review the intervening versions in docs/config-changelog.md, update the config, "
            "then set config_version to the version you migrated to."
        )
    if minor > cur_minor:
        print(
            f"warning: {path}: config_version {raw} is newer than runner schema {CONFIG_VERSION}; "
            "some keys may be unsupported.",
            file=sys.stderr,
        )


def _validate_section_table(
    table: dict[str, Any],
    allowed: dict[str, FieldSpec],
    *,
    section_label: str,
    allow_images_subtable: bool = False,
) -> tuple[dict[str, Any], dict[str, Any]]:
    validated: dict[str, Any] = {}
    images_override: dict[str, Any] = {}
    images_allowed = {f.name: f for f in IMAGES_FIELDS}
    for k, v in table.items():
        if k == "images" and allow_images_subtable:
            if not isinstance(v, dict):
                raise ConfigError(f"[{section_label}.images]: expected a TOML table.")
            for ik, iv in v.items():
                if ik not in images_allowed:
                    raise ConfigError(f"[{section_label}.images]: unknown key {ik!r}.")
                images_override[ik] = _validate_value(
                    images_allowed[ik], iv, key=f"[{section_label}.images].{ik}"
                )
            continue
        if k not in allowed:
            raise ConfigError(f"[{section_label}]: unknown key {k!r}.")
        validated[k] = _validate_value(allowed[k], v, key=f"[{section_label}].{k}")
    return validated, images_override


def load_raw_config(cli_path: str | None = None) -> tuple[dict[str, Any], Path | None]:
    """Locate, parse, and validate a single inferenix.toml file (never layered)."""
    env_path = os.environ.get(CONFIG_ENV_VAR, "")
    explicit = cli_path or env_path or None
    target = Path(explicit) if explicit else Path(DEFAULT_CONFIG_FILENAME)

    if not target.exists():
        if explicit:
            raise ConfigError(f"Cannot read configuration file: {target}")
        return {}, None

    if not target.is_file():
        raise ConfigError(f"Configuration path is not a regular file: {target}")

    try:
        data = tomllib.loads(target.read_text(encoding="utf-8"))
    except (OSError, tomllib.TOMLDecodeError) as exc:
        raise ConfigError(f"Failed to read {target}: {exc}") from exc

    _validate_semver(data.get("config_version"), target)

    for key, val in data.items():
        if key == "config_version":
            continue
        if key not in SECTIONS_BY_NAME:
            raise ConfigError(f"{target}: unknown top-level section or key {key!r}.")
        if not isinstance(val, dict):
            raise ConfigError(f"{target}: [{key}] must be a TOML table.")

    return data, target


def resolve_family_config(
    family: str,
    cli_path: str | None = None,
) -> tuple[dict[str, Any], dict[str, Any], Path | None]:
    """Load and resolve (family_cfg, images_cfg, config_path) for `family`.

    Resolution order: [family] -> inherited sections ([shared], [images]) -> defaults.
    """
    if family not in SECTIONS_BY_NAME:
        raise ConfigError(f"Unknown model family: {family!r}")

    data, path = load_raw_config(cli_path)
    spec = SECTIONS_BY_NAME[family]

    # Start from defaults for all effective fields
    resolved: dict[str, Any] = {}
    for fname, fspec in effective_fields(family).items():
        val = fspec.default
        if isinstance(val, tuple):
            val = list(val)
        elif isinstance(val, str) and fspec.kind == "path":
            val = expand_path(val)
        resolved[fname] = val

    # Layer inherited sections in order (e.g. shared, images)
    for parent in spec.inherits:
        if parent in data:
            parent_allowed = effective_fields(parent)
            parent_vals, _ = _validate_section_table(
                data[parent], parent_allowed, section_label=parent
            )
            resolved.update(parent_vals)

    # Layer family section itself
    family_images_override: dict[str, Any] = {}
    if family in data:
        family_allowed = effective_fields(family)
        family_vals, family_images_override = _validate_section_table(
            data[family],
            family_allowed,
            section_label=family,
            allow_images_subtable=spec.allow_images_override,
        )
        resolved.update(family_vals)

    # Resolve images sub-config for families that support sidecar sd-cli ([qwen4.images], [qwen38.images])
    images_cfg: dict[str, Any] = {}
    if spec.allow_images_override:
        for fspec in IMAGES_FIELDS:
            val = fspec.default
            if isinstance(val, str) and fspec.kind == "path":
                val = expand_path(val)
            images_cfg[fspec.name] = val
        if "images" in data:
            img_allowed = {f.name: f for f in IMAGES_FIELDS}
            img_vals, _ = _validate_section_table(data["images"], img_allowed, section_label="images")
            images_cfg.update(img_vals)
        images_cfg.update(family_images_override)

    return resolved, images_cfg, path


def normalize_memory_max(raw: str | None) -> str:
    """Normalize systemd MemoryMax values; default 48G, none/off/infinity -> infinity."""
    val = (raw or "").strip()
    if not val:
        return "48G"
    if val.lower() in ("none", "off", "infinity"):
        return "infinity"
    return val
