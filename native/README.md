# Native Linux

Build and run inferenix backends on an AMD Radeon without Nix. Pick the backend
directory for your model and quant format:

| Directory | Backend | Models & quants | Role & key differences |
| --- | --- | --- | --- |
| [`native/maya/`](maya/README.md) | `maya-ik2` ([PR #25](https://github.com/alesha-pro/maya-inkling-mini/pull/25)) + CPU `maya-vision` | Inkling 2 Mini (Unsloth `UD-Q4_K_M`, `UD-Q4_K_XL` — `NVFP4`/`Q8_0`/`Q5_K`/`Q6_K`/`IQ3_XXS`/`IQ4_XS`) | **Default for Inkling** — faster on `gfx1100`, `163840` ctx, CPU vision, reasoning effort; stricter quant/drafter support |
| [`native/strata/`](strata/README.md) | UnbiasedStrata + Niko Strata `0.1.67` | Qwen3.8 Flash-Next; Inkling 2 Mini (Unsloth `UD-*` and `Swift` `Q4_1`/`Q4_K_M`) | **Qwen3.8 & Inkling compatibility** — broader Inkling quant support, `4096` default ctx, sampling env vars (`INFERENIX_TEMPERATURE`, etc.), no Inkling vision |

Both backends reuse source pins and patch order from [`pkgs/`](../pkgs/) and
shared Bash runner policy from [`nix/runners/`](../nix/runners/), including the
shared `INFERENIX_*_INKLING2MINI` variables (see [`.env.template`](../.env.template)).
Neither installs system dependencies or downloads model weights.
