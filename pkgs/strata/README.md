# Niko Strata

Standalone HIP/CUDA engine recipes built from [Niko1221/Strata](https://github.com/Niko1221/Strata).

## Qwen3.8-Flash-Next and Qwen4-35B-A3B (`q4lite.nix` — Strata `v0.2.33`)

`strata-flash` (Qwen3.8) and `strata-q4lite` (Qwen4) support HIP and CUDA,
including Pascal `sm_61` with `experimentalSm60 = true`. Both engines and
the CPU-only `strata-vision` use the same
[`q4lite-source.json`](q4lite-source.json) with
[`0002-q4lite-vision-close-ignore-oserror.patch`](patches/0002-q4lite-vision-close-ignore-oserror.patch)
(swallows `BrokenPipeError` when closing the vision worker pipe during
`SIGTERM` shutdown),
[`0003-rdna23-allow-7900-xtx.patch`](patches/0003-rdna23-allow-7900-xtx.patch)
(widens the `STRATA_RDNA23=1` `gfx1100` card guard to allow RX 7900 XTX),
[`0004-guard-optional-hipblaslt.patch`](patches/0004-guard-optional-hipblaslt.patch)
(keeps the hipBLAS fallback buildable without hipBLASLt), and
[`0005-normalize-image-dimensions.patch`](patches/0005-normalize-image-dimensions.patch)
(scales generation requests to the configured longest-side limit and aligns
the dimensions to the model’s 32-pixel grid).

```sh
nix run .#prepare-qwen38
nix run .#qwen38
nix run .#prepare-qwen4
nix run .#qwen4
```

See [nix/USAGE.md](../../nix/USAGE.md) for service controls, pack
options, and NixOS CUDA configuration.

## AMD diagnostics

`nix flake check --offline` builds both HIP engines, CPU vision and the GPU
diagnostics. Run `nix run .#check-gpu` on the target AMD host to report the
device and compare synthetic expert outputs against the vendored ggml
reference. This uses a separate test build of `flash_next` and needs no
model weights. It does not validate model quality or performance.
