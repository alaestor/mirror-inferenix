# v002 short-code model sweep — 2026-12-22

Multi-start performance measurements on **APC** (RX 7900 XTX, 24 GiB VRAM,
ROCm/HIP, 64 GiB RAM) and **Armatus** (Quadro P5000, 16 GiB VRAM, CUDA,
64 GiB RAM) using the [v002 short-code protocol](../methodology.md). This is a
performance sweep of established agentic text models — not a quality or
capability evaluation, not a long-context fill (`N5050` is deferred), and not
evidence of a stable winner across workloads.

Each sequence started a fresh server followed by three successive identical
sampled requests: **cold, warm, warm**. Six preview sequences from
[apc-preview.md](apc-preview.md) serve as start 1 for `abiray-iq3s`,
`qwen38`, and `nemochonk` on each APC profile. All other model/profile pairs
have three new independent starts.

## Results

Total: **63 starts, 189 requests, 0 failures, 0 telemetry errors**. Every
response ended with `stop` and contained nonempty output with a code fence.
Per-start summaries (without generated text) are stored in
[2026-12-22-short-code-sweep.json](2026-12-22-short-code-sweep.json).

| Host | Model/profile | Starts | Cold tok/s, median (range) | Warm per-start median tok/s, median (range) | Peak sampled VRAM, GiB |
| --- | --- | ---: | ---: | ---: | ---: |
| apc | abiray-iq3s-comfortable | 3 | 142.0 (141.4–145.4) | 147.2 (145.9–160.6) | 17.42 |
| apc | abiray-iq3s-maximum | 3 | 184.4 (178.1–188.7) | 194.4 (194.2–194.4) | 19.90 |
| apc | abiray-q3k-comfortable | 3 | 141.6 (139.3–147.0) | 144.4 (138.1–146.3) | 17.47 |
| apc | abiray-q3k-maximum | 3 | 190.5 (189.9–190.7) | 196.1 (195.9–196.4) | 21.38 |
| apc | abiray-q3kxxs-comfortable | 3 | 148.8 (148.5–154.6) | 151.1 (148.6–151.1) | 17.45 |
| apc | abiray-q3kxxs-maximum | 3 | 185.4 (185.0–185.8) | 192.0 (191.8–192.1) | 18.63 |
| apc | ista-iq3s-comfortable | 3 | 154.2 (152.2–155.3) | 147.6 (143.1–149.1) | 22.93 |
| apc | ista-iq3s-maximum | 3 | 188.2 (186.4–189.0) | 193.6 (193.2–194.0) | 19.19 |
| apc | ista-iq3xxs-comfortable | 3 | 144.0 (134.6–145.0) | 157.9 (149.3–164.9) | 17.31 |
| apc | ista-iq3xxs-maximum | 3 | 185.7 (185.0–187.0) | 192.2 (192.0–192.5) | 18.12 |
| apc | nemochonk-comfortable | 3 | 43.7 (43.5–44.4) | 44.7 (43.5–45.3) | 17.39 |
| apc | nemochonk-maximum | 3 | 63.3 (56.3–65.4) | 65.4 (61.7–66.7) | 23.63 |
| apc | qwen38-comfortable | 3 | 43.7 (43.1–44.7) | 43.5 (38.8–44.6) | 17.75 |
| apc | qwen38-maximum | 3 | 53.3 (47.1–54.7) | 53.2 (38.2–54.5) | 23.78 |
| armatus | abiray-q3k-maximum | 3 | 41.5 (39.9–43.1) | 41.2 (39.0–42.5) | 14.81 |
| armatus | abiray-q3kxxs-maximum | 3 | 46.5 (45.4–47.0) | 44.1 (43.8–45.2) | 14.81 |
| armatus | ista-iq3s-maximum | 3 | 50.8 (48.2–51.1) | 49.4 (49.2–49.5) | 14.81 |
| armatus | ista-iq3xxs-maximum | 3 | 50.5 (48.1–54.4) | 49.5 (47.8–51.6) | 14.81 |
| armatus | qwen38-maximum | 3 | 18.2 (18.0–18.4) | 18.4 (18.1–19.1) | 15.07 |
| armatus | unsloth-iq4xs-maximum | 3 | 48.8 (46.8–48.9) | 49.5 (49.0–50.4) | 14.81 |
| armatus | unsloth-q6kxl-maximum | 3 | 34.0 (32.7–35.6) | 33.0 (32.6–33.8) | 14.82 |

## Key observations

- **Same-host Abiray `Q3_K_XXS` vs `Q3_K` control:**
  - Under VRAM pressure on **Armatus** (16 GiB, native MTP), `Q3_K_XXS` was
    faster than `Q3_K` (`46.5` cold / `44.1` warm vs `41.5` cold / `41.2` warm,
    +12% cold / +7% warm).
  - Under the **APC comfortable** cap (`<=18.5 GiB` target), `Q3_K_XXS` was
    faster (`148.8` / `151.1` vs `141.6` / `144.4` tok/s) at similar peak VRAM
    (`17.45` vs `17.47 GiB`).
  - Unconstrained on **APC maximum** (DFlash2), `Q3_K` edged out `Q3_K_XXS`
    (`190.5` / `196.1` vs `185.4` / `192.0` tok/s) while using more VRAM
    (`21.38` vs `18.63 GiB`).
  - These speed results do not evaluate quality tradeoffs (the Abiray card
    reports KLD against each build's matching stock ISTA shard: `Q3_K_XXS`
    0.13948 vs `Q3_K` 0.09023, not a common full-precision reference).
- **Single transient VRAM spike on APC:** `ista-iq3s-comfortable-start3`
  recorded **1 of 217 samples** above 18.5 GiB (22.93 GiB; starts 1 and 2
  peaked at 17.32 and 17.26 GiB).
- **Speculation ablations deferred:** Because these model families are already
  well established and this sweep refreshes methodology and baselines, native
  MTP vs DFlash2 vs no-speculation ablations are skipped for now.

## Protocol deviations and limitations

- Candidate order was **not balanced across starts**.
- Configured context was 131,072 tokens with a 16,384 output ceiling (Qwen
  server reports a 12,288 reasoning cap), but prompts were short; full-context
  VRAM was not validated.
- Runs were sampled with card-specific reasoning settings (`xhigh` for ISTA and
  Flash Next; `high` for Abiray, Unsloth, and NemoChonk), so comparisons are
  practical model-policy comparisons rather than isolated sampling-policy or
  quantization-quality comparisons.
- **Backend speculation differs by host and model:** APC Qwen4 used DFlash2
  (`spec = 5`, `draft_conf = 0.5`); Armatus Qwen4 used native MTP (`spec = 3`,
  `spec_min_p = 0.5`) except `unsloth-q6kxl`, which ran without MTP. NemoChonk
  used the experimental Strata 0.2.38 pilot with MTP off; Qwen models used
  Strata 0.2.33.
- Armatus's 4 Unsloth Qwen4 model weight shards were permanently deleted after
  their 6 runs completed cleanly to free disk space for the same-host Abiray
  control (`mmproj-BF16.gguf`, `mtp-Qwen4-35B-A3B-Q8_0.gguf`, and prepared
  packs were preserved).
- Raw logs, streamed events, server configs, and telemetry remain under the
  ignored `.benchmarks/v002-sweep/` directory.
