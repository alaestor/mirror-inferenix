# Native Linux

Build and run InfereNix backends on an AMD Radeon without Nix. Pick the backend
directory for your model and quant format:

| Directory | Backend | Models & quants | Role & key differences |
| --- | --- | --- | --- |
| [`native/maya/`](maya/README.md) | `maya-ik2` ([PR #25](https://github.com/alesha-pro/maya-inkling-mini/pull/25)) + CPU `maya-vision` | Inkling 2 Mini (Unsloth `UD-Q4_K_M`, `UD-Q4_K_XL`) | **Default for Inkling** — faster on `gfx1100`, `163840` ctx, CPU vision, reasoning effort; stricter quant/drafter support |
| [`native/strata/`](strata/README.md) | Strata `v0.2.29` (`q4_lite` / `flash_next` + CPU `strata-vision`), `sd-cli` / `sd-server`; Niko Strata `0.1.67` + UnbiasedStrata | Qwen4-35B-A3B, Qwen3.8 Flash-Next, Qwen-Image-2.1-Turbo (combo or standalone `qwenimage21`); Inkling 2 Mini (`UD-*` and `Swift` quants) | **Qwen, Qwen-Image & Inkling compatibility** — Qwen4/Qwen3.8 with CPU vision and optional image generation, standalone `qwenimage21` (`sd-server` + optional local web UI), and broader Inkling quant fallback |

Both backends reuse source pins and patch order from [`pkgs/`](../pkgs/) and
runner policy from [`runner/inferenix/`](../runner/inferenix/) (see [`inferenix.toml.example`](../inferenix.toml.example)).
Neither installs system packages or downloads model weights. Running and
preparing models requires Python 3.11+ for TOML configuration parsing.

## GPU targets

`build.sh` and `run.sh` auto-detect your primary AMD GPU (preferring a discrete
Radeon over an iGPU) and honor `HIP_VISIBLE_DEVICES`, `ROCR_VISIBLE_DEVICES`,
and `HSA_OVERRIDE_GFX_VERSION`. Supported primary targets are `gfx1100`
(RX 7900 XT/XTX) and `gfx1201` (RX 9070/9070 XT)—check yours with
`rocminfo | grep gfx`. To override auto-detection, pass `--gpu TARGET` or set
`INFERENIX_GPU` (or `<family>.gpu` in `inferenix.toml`).
