# Niko Strata 0.1.67

[`default.nix`](default.nix) builds the standalone Inkling engine from
[Niko1221/Strata](https://github.com/Niko1221/Strata) at the checked revision
and ordered patch list in [`source.json`](source.json) (currently
`0001-single-pass-cross-pass-guard.patch` so single-pass `loop.count = 1`
GGUFs do not crash in `HipBackend::init` / `CpuBackend::init`). The Inkling
vocabulary compatibility patch belongs to the separately built UnbiasedStrata
frontend.

Set `INFERENIX_MODEL_INKLING2MINI` to a local Inkling 2 Mini GGUF and run
`nix run .#inkling2mini-strata`. The context defaults to 4,096 tokens. Build just the
engine with `nix build .#strata`.

Inkling on HIP supports `auto`, `fp16`, and `fp8` for the KV cache. It
does not support Qwen's `q4_0`. Set `INFERENIX_KV_INKLING2MINI` to
override `INFERENIX_KV`, or leave both unset to let the engine choose.
If you use a shared `INFERENIX_KV=q4_0` for Qwen, set the Inkling override
to `auto` to keep its default. A CLI override takes precedence, for example
`nix run .#inkling2mini-strata -- -- --kv fp8`.

Leave `INFERENIX_DRAFT_INKLING2MINI` empty unless your workload benefits from DSpark.
On the RX 7900 XTX, stock UD-Q4_K_M decoded at 77.0 tok/s without draft
and 74.3 tok/s with the safetensors head. Benchmark your workload and
check the startup logs to confirm drafting is enabled. For a no-draft
comparison, run `nix run .#inkling2mini-strata -- -- --draft off`.
