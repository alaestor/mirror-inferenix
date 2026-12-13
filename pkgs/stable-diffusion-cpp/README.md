# stable-diffusion.cpp (`sd-cli`)

Pinned build of [leejet/stable-diffusion.cpp](https://github.com/leejet/stable-diffusion.cpp)
matching the commit and `ggml` submodule pinned by Strata `v0.2.29`
(`terminal/tools/image/qimage.py`) for **Qwen-Image-2.1-Turbo** generation via
Strata's `POST /v1/images/generations` endpoint.

```sh
nix build .#sd-cli
```

- **Backends:** `hip` (default, `gfx1100`), `cuda` (`gpuArch = "89"` by default),
  and `cpu`.
- **Used by:** `qwen4` and `qwen38` runners when `INFERENIX_IMAGE_MODEL` is set
  (see [`nix/USAGE.md`](../../nix/USAGE.md) and [`native/strata/README.md`](../../native/strata/README.md)).
- **Model license:** `Qwen-Image-2.1-Turbo` weights are under the Qwen Research
  License, not Apache 2.0.
