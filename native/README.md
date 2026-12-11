# Native Linux

Build and run InfereNix backends on an AMD Radeon without Nix. Pick the backend
directory for your model and quant format:

| Directory | Backend | Models & quants | Role & key differences |
| --- | --- | --- | --- |
| [`native/maya/`](maya/README.md) | `maya-ik2` ([PR #25](https://github.com/alesha-pro/maya-inkling-mini/pull/25)) + CPU `maya-vision` | Inkling 2 Mini (Unsloth `UD-Q4_K_M`, `UD-Q4_K_XL`) | **Default for Inkling** — faster on `gfx1100`, `163840` ctx, CPU vision, reasoning effort; stricter quant/drafter support |
| [`native/strata/`](strata/README.md) | UnbiasedStrata + Niko Strata `0.1.67` | Qwen3.8 Flash-Next; Inkling 2 Mini (Unsloth `UD-*` and `Swift` `Q4_1`/`Q4_K_M`) | **Qwen3.8 & Inkling compatibility** — broader Inkling quant support, `4096` default ctx, sampling env vars, no Inkling vision |

Both backends reuse source pins and patch order from [`pkgs/`](../pkgs/) and
runner policy from [`nix/runners/`](../nix/runners/) (see [`.env.template`](../.env.template)).
Neither installs system packages or downloads model weights.

## GPU targets

`build.sh` and `run.sh` auto-detect your primary AMD GPU (preferring a discrete
Radeon over an iGPU) and honor `HIP_VISIBLE_DEVICES`, `ROCR_VISIBLE_DEVICES`,
and `HSA_OVERRIDE_GFX_VERSION`. Supported primary targets are `gfx1100`
(RX 7900 XT/XTX) and `gfx1201` (RX 9070/9070 XT)—check yours with
`rocminfo | grep gfx`. To override auto-detection, pass `--gpu TARGET` or set
`INFERENIX_GPU` (or `INFERENIX_GPU_<FAMILY>` in `.env`).
