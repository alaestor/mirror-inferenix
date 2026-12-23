# Native Linux

Build and run InfereNix on an AMD Radeon without Nix. The [native setup guide](strata/README.md) covers Qwen4, Qwen3.8, Qwen-Image, Muse-Glimmer, NemoChonk Nano, and SOV-Omni-1-Mini.

The native scripts reuse source pins and patch order from [`pkgs/`](../pkgs/) and
runner policy from [`runner/inferenix/`](../runner/inferenix/) (see [`inferenix.toml.example`](../inferenix.toml.example)).
They do not install system packages or download model weights. Running and
preparing models requires Python 3.11+ for TOML configuration parsing.

## GPU targets

`build.sh` and `run.sh` auto-detect your primary AMD GPU (preferring a discrete
Radeon over an iGPU) and honor `HIP_VISIBLE_DEVICES`, `ROCR_VISIBLE_DEVICES`,
and `HSA_OVERRIDE_GFX_VERSION`. The common auto-detected targets are `gfx1100`
(RX 7900 XT/XTX) and `gfx1201` (RX 9070/9070 XT)—check yours with
`rocminfo | grep gfx`. To override auto-detection, pass `--gpu TARGET` or set
`INFERENIX_GPU` (or `<family>.gpu` in `inferenix.toml`).
