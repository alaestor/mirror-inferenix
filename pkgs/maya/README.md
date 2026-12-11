# Maya (`maya-ik2`) HIP backend

Builds `maya-ik2` from [`alesha-pro/maya-inkling-mini` PR #25](https://github.com/alesha-pro/maya-inkling-mini/pull/25)
(`4c55368e`) with local patches:

- [`0001-inkling2-loop-loader.patch`](patches/0001-inkling2-loop-loader.patch):
  backport from `main` (`262540e4`) for post-2026-11-23 mainline `inkling2_loop`
  GGUFs.
- [`0002-inkling-tool-ids-and-topk.patch`](patches/0002-inkling-tool-ids-and-topk.patch):
  preserve Inkling tool call IDs and tool names across Maya's HTTP adapters so
  tool results carry `<|message_tool|>NAME`, and allow `maya-ik2` requests with
  `top_k=0` (or `top_k > 64`) to use `maya-ik2`'s full 1,000-candidate pool
  instead of clamping to 64.
- [`0003-inkling-reasoning-effort-decimal-and-cap.patch`](patches/0003-inkling-reasoning-effort-decimal-and-cap.patch):
  accept Inkling decimal `reasoning_effort` values (`0.0`–`0.99`) in configs
  and HTTP requests, and support an optional `reasoning_effort_max` ceiling so
  higher client requests (such as `"high"` or `"xhigh"`) clamp while lower
  levels stay untouched.

## Compatibility

This is the default Inkling 2 Mini backend, but it is stricter about quant
layouts than [Niko Strata `0.1.67`](../strata/README.md):

- **Supported expert quants:** `NVFP4`, `Q8_0`, `Q5_K`, `Q6_K`, `IQ3_XXS`,
  `IQ4_XS` (validated on Unsloth `Inkling-2-Mini-UD-Q4_K_M.gguf` and
  `Inkling-2-Mini-UD-Q4_K_XL.gguf`).
- **Unsupported quants:** `Q4_1`, `Q4_K`, `Q5_0` (such as
  `Swift-Inkling-2-Mini-Q4_1` and `Q4_K_M`). Keep `nix run .#inkling2mini-strata`
  (or `native/strata/`) for those models.
- **Drafter:** Optional `INFERENIX_DRAFT_INKLING2MINI` accepts Thinking
  Machines' BF16 `mtp.safetensors` only, not Unsloth's `dflash` GGUF.
- **Vision (images):** Optional `INFERENIX_MMPROJ_INKLING2MINI` (or
  `--mmproj PATH`) enables image inputs via the CPU-only `maya-vision` encoder
  (built against `llama.cpp` `v1.1.1` for `inkling2v` + `inkling2_loop`
  support) using Unsloth's `mmproj-BF16.gguf`. Because `maya-vision` runs on
  the CPU, it uses no VRAM. Optional `INFERENIX_VISION_THREADS_INKLING2MINI`
  overrides `mtmd`'s default thread count (4).

## Usage

```sh
nix run .#inkling2mini
# or explicitly:
nix run .#inkling2mini-maya
```

- Context defaults to `163840` tokens (`INFERENIX_CTX_INKLING2MINI`) and KV
  cache defaults to `fp8` (`INFERENIX_KV_INKLING2MINI=fp8` or `fp16`).
- Optional `INFERENIX_REASONING_EFFORT_INKLING2MINI` sets the default thinking
  effort (`auto`, `none`, `minimal`, `low`, `medium`, `high`, `xhigh`, `max`,
  or a decimal in `0..0.99`), and `INFERENIX_REASONING_EFFORT_MAX_INKLING2MINI`
  sets an upper ceiling that clamps higher client-requested efforts.
- On `gfx1100`, the launcher enables `IK2_FUSE_MASK=0xf14f`, `IK2_GRAPH=1`,
  `IK2_HBPF=183`, and `IK2_MEMTRIM=0x13` unless overridden in the environment.
- Automatic GitHub update checks in Maya's `serve/server.py` are disabled
  (`MAYA_UPDATE_CHECK=0`).
- Tokenizer files are extracted automatically once per model into
  `${XDG_CACHE_HOME:-$HOME/.cache}/inferenix/inkling2mini-maya` (overridable
  with `INFERENIX_CACHE_DIR_INKLING2MINI`).
