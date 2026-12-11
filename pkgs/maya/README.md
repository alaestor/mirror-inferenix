# Maya (`maya-ik2`) HIP backend

Default Inkling 2 Mini backend. Builds `maya-ik2` + CPU `maya-vision` from
[`alesha-pro/maya-inkling-mini` PR #25](https://github.com/alesha-pro/maya-inkling-mini/pull/25)
(`4c55368e`) + `llama.cpp` (`3cf03257`), pinned in [`sources.json`](sources.json).

## Patch series

1. [`0001-inkling2-loop-loader.patch`](patches/0001-inkling2-loop-loader.patch) —
   backport (`262540e4`) for post-2026-11-23 `inkling2_loop` GGUFs.
2. [`0002-inkling-tool-ids-and-topk.patch`](patches/0002-inkling-tool-ids-and-topk.patch) —
   preserve Inkling tool call IDs/names across HTTP adapters and allow
   `top_k=0` (or `> 64`) to use `maya-ik2`'s full 1,000-candidate pool.
3. [`0003-inkling-reasoning-effort-decimal-and-cap.patch`](patches/0003-inkling-reasoning-effort-decimal-and-cap.patch) —
   accept decimal `reasoning_effort` (`0.0`–`0.99`) and support an optional
   `reasoning_effort_max` ceiling.

## Compatibility

Stricter about tensor layouts than [Niko Strata `0.1.67`](../strata/README.md):

- **Supported experts:** `NVFP4`, `Q8_0`, `Q5_K`, `Q6_K`, `IQ3_XXS`, `IQ4_XS`
  (validated on Unsloth `UD-Q4_K_M` and `UD-Q4_K_XL`).
- **Unsupported experts:** `Q4_1`, `Q4_K`, `Q5_0` (e.g. `Swift-Inkling-2-Mini-*`).
  Use `nix run .#inkling2mini-strata` (or [`native/strata/`](../../native/strata/README.md)).
- **Drafter:** Thinking Machines' BF16 `mtp.safetensors` only (not `dflash` GGUFs).
- **Vision:** Optional `INFERENIX_MMPROJ_INKLING2MINI` / `--mmproj PATH`
  (Unsloth `mmproj-BF16.gguf`) runs on CPU via `maya-vision` (0 VRAM).

## Quick start (Nix)

```sh
nix run .#inkling2mini          # alias for .#inkling2mini-maya
```

Defaults: `163840` ctx, `fp8` KV, `MAYA_UPDATE_CHECK=0`, and `gfx1100` tuning
(`IK2_FUSE_MASK=0xf14f`, `IK2_GRAPH=1`, `IK2_HBPF=183`, `IK2_MEMTRIM=0x13`).
See [native/maya/USAGE.md](../../native/maya/USAGE.md) and
[`.env.template`](../../.env.template) for all options.
