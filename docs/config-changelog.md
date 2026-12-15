# Configuration changelog

Semver history for `inferenix.toml` (`config_version`).

- **Major (`X.0.0`)**: breaking key renames, removals, or type changes; runners reject configs with a mismatched major version.
- **Minor (`1.X.0`)**: backwards-compatible new keys or sections.
- **Patch (`1.0.X`)**: default or documentation clarifications without schema changes.

## 1.0.0

- Initial versioned TOML configuration schema replacing untyped Bash `.env` files.
- Sections: `[shared]`, `[images]`, `[qwen4]` (`[qwen4.images]`), `[qwen38]` (`[qwen38.images]`), `[qwen36]`, `[qwenimage21]`, and `[inkling2mini]`.
- Added native types (`bool`, `int`, `float`, `str`, `path` with `~` expansion, `list` for `allowed_hosts`).
- Added `ram_headroom_gib` (`STRATA_RESIDENT_HEADROOM_GIB`), `ram_cap_gib = 0` to unset `--resident-budget-gib`, and `memory_max = "infinity"` / `"none"` / `"off"` to lift the 48G systemd cgroup cap.
- Generated `inferenix.toml.example` and `docs/config.md` from `runner/inferenix/schema.py` via `nix run .#mkdocs`.
