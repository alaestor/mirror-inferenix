# v002 short-code benchmark: Muse-Glimmer 1.5 30B on Armatus — 2026-12-22

Multi-start performance measurement on **Armatus** (Quadro P5000, 16 GiB VRAM,
CUDA `sm_61`, 64 GiB RAM) using the [v002 short-code protocol](../methodology.md)
at **`ctx=131072`** and **`max_tokens=16384`** for
`AtomicChat/Muse-Glimmer-1.5-30B-Uncensored-IQ3_XXS.gguf` with
`strata-glimmer-cuda-0.2.39`.

Each arm ran **3 independent server starts** with 3 successive identical
requests per start (**cold, warm1, warm2**). Total: **6 starts, 18 requests,
0 failures, 0 telemetry errors**. Every response ended with `stop`. Per-start
summaries (without generated text) are stored in
[2026-12-22-muse-glimmer-armatus.json](2026-12-22-muse-glimmer-armatus.json).

## Results

| Engine | Arm | Policy | Starts | Cold tok/s, median (range) | Warm per-start median tok/s, median (range) | Peak VRAM (GiB) | Min RAM avail (GiB) | Gen tokens (cold / warm) |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `strata-glimmer-cuda-0.2.39` | `no-dflash`, `kv=q4_0` | greedy (`--serve-stdio`) | 3 | **10.11** (10.11–10.12) | **10.15** (10.14–10.16) | 15.24 | 57.3 | 1347 / 1124 |
| `strata-glimmer-cuda-0.2.39` | `no-dflash`, `kv=q8_0` | greedy (`--serve-stdio`) | 3 | 10.10 (10.10–10.13) | 10.13 (10.13–10.14) | 15.24 | 56.8 | 1561 / 1264 |

## Key observations

- **Both `kv=q8_0` and `kv=q4_0` fit fully on GPU at `ctx=131072`** (`res=13/13, host_mib=0.0`, 14.62 GiB device bytes, 15.24 GiB peak `nvidia-smi` VRAM). `kv=q4_0` freed enough headroom for 5 extra `iq_repack` tiles (`148/364` vs `143/364`) but decode speed is effectively tied (~10.1–10.2 tok/s).
- **Pascal `sm_61` works natively via `strata-glimmer-cuda-0.2.39`**, whereas `llama-cpp-cuda-e0c4891` aborted at launch on `sm_61` (`CUDA error: too many resources requested for launch`).
- **DFlash is unusable on 16 GiB VRAM with `IQ3_XXS`:** in an earlier 32k probe, `dflash-q4_0` triggered host-RAM selector fallback (`host_sel=1`, `iq_repack` dropped to `131/364`), slowing decode to **2.32 tok/s** (4.4× slower). `dflash-q8_0` (1.4 GiB larger) was therefore skipped.

## Caveats and what was not tested

- **Sampling parity:** `strata-glimmer-cuda-0.2.39`'s `--serve-stdio` path is greedy-only (does not honor `top_p`, `top_k`, or `seed`). The prompt was encoded externally (`25` tokens) rather than via `chat_template.jinja`.
- **Not tested:** sampled arm, `dflash-q8_0`, long-context fill (`N5050`), reasoning/retrieval prompts, vision (`mmproj`), and quality/capability scoring.
