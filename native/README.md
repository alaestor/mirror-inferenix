# Native Linux

Build and run inferenix backends on a Radeon without Nix. Choose the backend
directory matching your model and compatibility needs:

| Directory | Backend | Models | Status |
| --- | --- | --- | --- |
| [`native/strata/`](strata/README.md) | Niko Strata `0.1.67` + UnbiasedStrata | Inkling 2 Mini (Unsloth `UD-*` and `Swift` quants), Qwen3.8 Swift | Compatibility / default |
| [`native/maya/`](maya/README.md) | Experimental `maya-ik2` ([PR #25](https://github.com/alesha-pro/maya-inkling-mini/pull/25)) | Inkling 2 Mini (Unsloth `UD-Q4_K_M`, `UD-Q4_K_XL` NVFP4+Q8_0) | Experimental (faster on `gfx1100`, stricter quant support) |

Both backends reuse source pins and patch order from [`pkgs/`](../pkgs/) and
shared Bash runner policy from [`nix/runners/`](../nix/runners/). Neither
installs system dependencies or downloads model weights.
