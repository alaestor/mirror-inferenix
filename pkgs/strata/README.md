# Niko Strata

Standalone HIP/CUDA engine recipes built from [Niko1221/Strata](https://github.com/Niko1221/Strata).

## Qwen4-35B-A3B (`q4lite.nix` — Strata `v0.2.29`)

Builds `strata-q4lite` (HIP or CUDA, including Pascal `sm_61` with
`experimentalSm60 = true`) and CPU-only `strata-vision` from
[`q4lite-source.json`](q4lite-source.json) with
[`0002-q4lite-vision-close-ignore-oserror.patch`](patches/0002-q4lite-vision-close-ignore-oserror.patch)
(swallows `BrokenPipeError` when closing the vision worker pipe during
`SIGTERM` shutdown) and
[`0003-rdna23-allow-7900-xtx.patch`](patches/0003-rdna23-allow-7900-xtx.patch)
(widens the `STRATA_RDNA23=1` `gfx1100` card guard to allow RX 7900 XTX).

```sh
nix run .#prepare-qwen4
nix run .#qwen4                      # packages: .#strata-q4lite, .#strata-vision
```

See [nix/USAGE.md](../../nix/USAGE.md) for `qwen4` service controls, pack
options, and NixOS CUDA configuration.
