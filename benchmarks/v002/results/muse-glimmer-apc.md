# v002 short-code benchmark: Muse-Glimmer 1.5 30B on APC — 2026-12-22

Multi-start performance comparison on **APC** (RX 7900 XTX, 24 GiB VRAM,
ROCm/HIP, 64 GiB RAM) using the [v002 short-code protocol](../methodology.md)
at **`ctx=131072`** and **`max_tokens=16384`** for
`AtomicChat/Muse-Glimmer-1.5-30B-Uncensored-IQ4_XS.gguf`.

Each arm ran **3 independent server starts** with 3 successive identical
requests per start (**cold, warm1, warm2**). Total: **21 starts, 63 requests,
0 failures, 0 telemetry errors**. Every response ended with `stop`. Per-start
summaries (without generated text) are stored in
[2026-12-22-muse-glimmer-apc.json](2026-12-22-muse-glimmer-apc.json).

## Results

| Engine | Arm | Policy | Starts | Cold tok/s, median (range) | Warm per-start median tok/s, median (range) | Peak VRAM (GiB) | Min RAM avail (GiB) | Gen tokens (cold / warm) | Draft acc (median) |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `strata-glimmer-hip-0.2.39` | `dflash-q8_0`, `kv=q8_0` | greedy (`--serve-stdio`) | 3 | **81.26** (81.17–81.28) | **84.98** (84.98–85.03) | 20.50 | 51.5 | 1408 / 1370 | n/a |
| `llama-cpp-hip-e0c4891` | `dflash-q8_0`, `ctk/ctv=q8_0` | greedy | 3 | 78.58 (76.73–78.69) | 75.23 (74.40–75.29) | 21.14 | 51.0 | 2124 / 2686 | 55.9% |
| `llama-cpp-hip-e0c4891` | `dflash-q8_0`, `ctk/ctv=q8_0` | sampled (`T=1, top_p=0.95, top_k=64`) | 3 | 72.29 (71.23–72.55) | 73.43 (72.42–73.58) | 21.65 | 50.6 | 2024 / 2495 | 52.8% |
| `strata-glimmer-hip-0.2.39` | `dflash-q4_0`, `kv=q8_0` | greedy (`--serve-stdio`) | 3 | 63.61 (63.57–63.65) | 62.01 (61.91–62.10) | 19.19 | 51.3 | 916 / 1581 | n/a |
| `strata-glimmer-hip-0.2.39` | `no-dflash`, `kv=q8_0` | greedy (`--serve-stdio`) | 3 | 42.92 (42.46–43.08) | 43.61 (43.57–43.64) | 17.27 | 51.4 | 1334 / 992 | — |
| `llama-cpp-hip-e0c4891` | `no-dflash`, `ctk/ctv=q8_0` | sampled (`T=1, top_p=0.95, top_k=64`) | 3 | 42.34 (42.32–42.38) | 42.34 (42.25–42.45) | 17.45 | 51.1 | 2489 / 2100 | — |
| `llama-cpp-hip-e0c4891` | `no-dflash`, `ctk/ctv=q8_0` | greedy | 3 | 42.31 (42.26–42.35) | 42.32 (42.31–42.34) | 17.10 | 52.4 | 2290 / 2026 | — |

## Decision

Adopt **`strata-glimmer`** (`Niko1221/Strata`, `v0.2.39` / `0.1.91`) for Muse-Glimmer on APC and drop `llama.cpp` for this model family. Runner/packaging wiring is not part of this benchmark commit.

## Key observations

- **Non-speculative baseline is nearly identical:** `strata-glimmer-hip` (42.92 cold / 43.61 warm) vs `llama-cpp-hip` (42.31–42.34), within ~1–3% and ~17.1–17.5 GiB peak VRAM.
- **With `dflash-q8_0` (greedy control):** `strata-glimmer-hip` is **+13.0% faster warm** (84.98 vs 75.23 tok/s), **+3.4% faster cold** (81.26 vs 78.58 tok/s), and uses **0.64 GiB less peak VRAM** (20.50 vs 21.14 GiB).
- **`dflash-q4_0` on `strata-glimmer-hip` is much slower than `dflash-q8_0`** (62.01 vs 84.98 tok/s warm, -27%). Its `selector_predecessor.weight` and `selector_successor.weight` are quantized at `qtype=2` (Q4_0) rather than `qtype=8` (Q8_0) in the GGUF.
- **No `gfx1100` fast-path patch required** for `strata-glimmer-hip-0.2.39`: upstream `Niko1221/Strata@v0.2.39` (`engine/src/glimmer/`) already enables native RDNA3 Wave32 WMMA + FlashAttention-2 with zero `rocBLAS`/`hipBLAS` GEMM calls.
- **APC resource profile note:** At `ctx=131072`, all `dflash-q8_0` arms exceed the **18.5 GiB comfortable** target (20.50–21.65 GiB total GPU usage); only `no-dflash` (17.10–17.45 GiB) fits comfortably.

## Caveats and what was not tested

- **Sampling parity:** `strata-glimmer-hip-0.2.39`'s `--serve-stdio` path does not honor `top_p`, `top_k`, or `seed` (and returned identical token IDs on repeated `temp=1.0` calls in probing). Its arms are therefore recorded as **greedy** and compared directly against the `llama-cpp-hip` greedy control. A sampled `strata-glimmer` arm was not available through `--serve-stdio`.
- **Prompt rendering difference:** `strata-glimmer` has no built-in tokenizer/template engine, so the prompt was encoded externally from the exported `vocab.json` + `merges.txt` as `<|begin_of_text|><|start|>user<|message|>...<|eot|><|start|>assistant` (**25 tokens**). `llama-server` applied the full embedded `chat_template.jinja` (including default system/date/effort header, **166 tokens**, `cached=165` on warm requests). This explains the shorter outputs on `strata-glimmer` (992–1581 vs 2026–2686 tokens) and means cold `pp_s` vs `ttft_s` are not directly comparable.
- **Draft acceptance reporting:** `strata-glimmer-hip` does not emit `draft_n` / `draft_n_accepted` in `--serve-stdio` output.
- **Armatus (Quadro P5000, `sm_61`) is not included** in this v002 result. In exploratory 32k tests, `llama-cpp-cuda-e0c4891` aborted at launch (`CUDA error: too many resources requested for launch`), and `strata-glimmer-cuda-0.2.39` ran `no-dflash` at ~10.2–10.3 tok/s but fell back to host-RAM selector tables (`host_sel=1`, 2.32 tok/s) with `dflash-q4_0`. Note also that `pkgs/llama-cpp/default.nix` is missing `cudaPackages.cuda_nvml_dev` in `buildInputs` for CUDA builds (`ggml-cuda.cu` includes `<nvml.h>`).
- **Not tested:** long-context fill (`N5050`), reasoning/retrieval prompts, vision (`mmproj`), `kv=q4_0` at `ctx=131072`, quality/capability scoring, and multi-session coexistence under desktop load.
