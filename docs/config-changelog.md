# Configuration changelog

Semver history for `inferenix.toml` (`config_version`).

- **Major (`X.0.0`)**: breaking key renames, removals, or type changes; runners reject configs with a mismatched major version.
- **Minor (`X.Y.0`)**: backwards-compatible new keys or sections.
- **Patch (`X.Y.Z`)**: default or documentation clarifications without schema changes.

## 4.1.0

- Muse-Glimmer accepts `draft_k = 7` in `[muse15glimmer]` or `--draft-k 7` with a DFlash draft. The default remains 15.

## 4.0.0

- Renamed the `[nemochonk]` section, runner, and native target to `nemochonknano`. Rename the table in local configs, update affected model paths and API clients (`nemochonknano-q4` is the new default model ID), and use `nix run .#nemochonknano`. Native users must fetch and build the renamed target.
- `[muse15glimmer]` now serves HTTP through Strata's frontend. It honors `host`, `port`, `model_name`, and `allowed_hosts`, including inherited shared settings. Remove any empty family `allowed_hosts` override that was only needed for the previous engine-only launcher if you want the shared allowlist. The default model ID is `muse-glimmer-1.5-30b`.
- Set `config_version = "4.0.0"` after migrating. All other runner sections retain their settings.

## 3.5.0

- Added optional `[nemochonk].mmproj`, `mtp`, and `mtp_depth` settings. MTP remains disabled unless a local MTP GGUF is provided; existing configurations retain their behavior.

## 3.4.0

- Added `[nemochonk]` for NemoChonk Nano via standalone Strata HIP. Existing 3.3.0 configs remain compatible.

## 3.3.0

- Added `[muse15glimmer]` for Muse-Glimmer 1.5 30B via standalone `strata-glimmer` (`Niko1221/Strata@v0.2.39`). Existing 3.2.0 configs remain compatible.

## 3.2.0

- Added `[images].max_side` (including family overrides) to limit Strata image generation. Requests are scaled proportionally, then aligned to the 32-pixel grid; existing configurations retain the 2048-pixel longest-side limit.

## 3.1.0

- Added `[sovomni1mini]` for SOV-Omni-1-Mini audio/text inference via patched llama.cpp. The local decoder and audio projector are required; existing 3.0.0 configs remain compatible.

## 3.0.0

- Removed the `[qwen36]` section and Qwen3.6 launcher. Delete any `[qwen36]` table before changing `config_version` to `3.0.0`. Use a supported model family or a separate Qwen3.6 server; inferenix no longer packages `strata-poly`.
- Removed shared `presence_penalty` and `repeat_penalty`, which were only consumed by the Qwen3.6 runner. Remove those keys from `[shared]` before upgrading. Other shared sampling keys remain available.

## 2.0.0

- Removed the `[inkling2mini]` section and the Inkling launchers. Remove any `[inkling2mini]` table and select a supported family before changing `config_version` to `2.0.0`.
- Removed the Maya and Niko `strata-inkling` packages and native build targets.

## 1.0.0

- Initial versioned TOML configuration schema replacing untyped Bash `.env` files.
- Sections: `[shared]`, `[images]`, `[qwen4]` (`[qwen4.images]`), `[qwen38]` (`[qwen38.images]`), `[qwen36]`, `[qwenimage21]`, and `[inkling2mini]`.
- Added native types (`bool`, `int`, `float`, `str`, `path` with `~` expansion, `list` for `allowed_hosts`).
- Added `ram_headroom_gib` (`STRATA_RESIDENT_HEADROOM_GIB`), `ram_cap_gib = 0` to unset `--resident-budget-gib`, and `memory_max = "infinity"` / `"none"` / `"off"` to lift the 48G systemd cgroup cap.
- Generated `inferenix.toml.example` and `docs/config.md` from `runner/inferenix/schema.py` via `nix run .#mkdocs`.
