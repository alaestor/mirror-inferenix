# Niko Strata

Standalone HIP/CUDA engine recipes built from [Niko1221/Strata](https://github.com/Niko1221/Strata).

## Inkling 2 Mini (`default.nix` — Strata `0.1.67`)

Builds `strata-inkling` from [`source.json`](source.json) with
[`0001-single-pass-cross-pass-guard.patch`](patches/0001-single-pass-cross-pass-guard.patch)
(prevents crashes on single-pass `loop.count = 1` GGUFs). Served through the
UnbiasedStrata CPU HTTP frontend as the compatibility fallback for quants
unsupported by [Maya](../maya/README.md).

```sh
nix run .#inkling2mini-strata        # engine only: nix build .#strata
```

- **Defaults:** `4096` ctx, `auto` KV (`auto`, `fp16`, or `fp8` on HIP; `q4_0`
  unsupported—override `INFERENIX_KV_INKLING2MINI=auto` if you share
  `INFERENIX_KV=q4_0` for Qwen).
- **DSpark drafter:** Leave `INFERENIX_DRAFT_INKLING2MINI` unset unless
  benchmarked on your workload (on RX 7900 XTX, `UD-Q4_K_M` decoded at
  `77.0 tok/s` off vs `74.3 tok/s` with the safetensors head). Compare via
  `nix run .#inkling2mini-strata -- -- --draft off`.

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
