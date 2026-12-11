# UnbiasedStrata

Builds the Qwen3.6 / Qwen3.8 HIP (or CUDA) engines and HTTP frontend from
[`sources.json`](sources.json) (`robertkarl/UnbiasedStrata` @ `9f75192` + its
pinned `llama.cpp` gitlink). Nix and [`native/strata/`](../../native/strata/)
share the same pins and ordered patch series.

## Build modes (`default.nix`)

- **Default (HIP):** Qwen HIP engines (`strata`, `strata-poly`) + HTTP frontend
  (`unbiased-strata`) + packing tools.
- **CUDA override:** `backend = "cuda"` (e.g. `cudaPackages_12_8`,
  `gpuArch = "61"`, `experimentalSm60 = true` for Pascal).
- **Frontend-only:** `frontendOnly = true` builds the CPU HTTP frontend used by
  `inkling2mini-strata`.

## Patch queue (`patches/`)

1. Fix HIP build/link issues (missing optional sources, blocking sync).
2. Apply model-card sampling defaults and recognize Inkling `inkling2_loop`
   GGUFs during vocabulary loading (with sampling override tests).
3. Ignore signed-zero differences in the FP16 parity diagnostic.

## Updating the pin

1. Update `sources.json` (matching UnbiasedStrata's `third_party/llama.cpp`
   gitlink) and drop patches superseded upstream.
2. Run `nix flake check --offline` (after prefetching) and on AMD hardware run
   `nix run .#check-gpu` plus both Qwen runners before changing defaults—a
   CPU-only frontend check does not validate the HIP engine.
