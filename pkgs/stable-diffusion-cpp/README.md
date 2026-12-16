# stable-diffusion.cpp (`sd-cli` & `sd-server`)

Pinned build of [leejet/stable-diffusion.cpp](https://github.com/leejet/stable-diffusion.cpp)
matching the commit and `ggml` submodule pinned by Strata `v0.2.33`
(`terminal/tools/image/qimage.py`) for **Qwen-Image-2.1-Turbo** generation via
Strata (`sd-cli`) or standalone OpenAI-compatible serving (`sd-server`, with
`POST /v1/images/generations` and `POST /v1/images/edits`).

```sh
nix build .#sd-cli    # installs both bin/sd-cli and bin/sd-server (alias: .#sd-server)
```

- **Backends:** `hip` (default, `gfx1100`), `cuda` (`gpuArch = "89"` by default),
  and `cpu`.
- **Patches:** `0001-sd-server-model-name.patch` adds `--model-name` to
  `sd-server` so `GET /v1/models` advertises the served model ID (default
  `sd-cpp-local`, overridden to `qwen-image-2.1-turbo` by the runner).
- **Used by:** `qwen4` and `qwen38` runners when `INFERENIX_IMAGE_MODEL` is set,
  and the standalone `qwenimage21` runner
  (see [`nix/USAGE.md`](../../nix/USAGE.md) and [`native/strata/README.md`](../../native/strata/README.md)).
- **Model license:** `Qwen-Image-2.1-Turbo` weights are under the Qwen Research
  License, not Apache 2.0.
