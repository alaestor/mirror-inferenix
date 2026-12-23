# APC agentic-code preview — 2026-12-22

Exploratory performance measurements on APC (RX 7900 XTX, 24 GiB VRAM,
64 GB system RAM), using the [v002 short-code preview](../methodology.md#agentic-code-preview).
This is not a quality or capability evaluation, a full v002 run, or evidence of
a stable winner. The machine was running its desktop; no game coexistence test
was performed.

Each profile used one fresh server followed by three successive identical
sampled requests: cold, warm, warm. The prompt asks for an efficient Rust
producer-consumer example and an explanation in at most three paragraphs. The
context window was configured to 131,072 tokens and the output ceiling to
16,384 tokens, but these were **short prompts**, not a filled-context test.
Qwen's server reported a 12,288-token reasoning budget within that output cap.
Time to first token includes the first reasoning or answer content. Warm Qwen
requests reused prompt cache; the cold request did not. Different sampled output
lengths and the different models' policies mean these are practical previews,
not controlled comparisons of model capabilities or sampling policies.

## Results

Each cell is **cold / warm / warm**, in request order. Decode rates are the
backend-reported generation rates, not tokens divided by end-to-end time.

| Model and profile | Decode, tok/s | Completion tokens | First-token latency, s | End-to-end latency, s | Peak total VRAM, GiB |
| --- | --- | --- | --- | --- | ---: |
| NemoChonk Q4, comfortable | 43.7 / 45.1 / 41.9 | 1,214 / 1,285 / 1,231 | 0.798 / 0.473 / 0.460 | 28.58 / 28.93 / 29.77 | 17.39 |
| NemoChonk Q4, maximum | 56.3 / 59.0 / 64.5 | 1,363 / 1,560 / 1,417 | 0.778 / 0.340 / 0.317 | 24.97 / 26.75 / 22.25 | 23.63 |
| Qwen4 IQ3_S, comfortable | 142.0 / 149.1 / 142.7 | 2,169 / 5,717 / 10,342 | 0.216 / 0.040 / 0.040 | 15.48 / 38.38 / 72.49 | 17.27 |
| Qwen4 IQ3_S, maximum | 178.1 / 194.5 / 194.3 | 3,132 / 3,132 / 3,132 | 0.153 / 0.034 / 0.033 | 17.73 / 16.13 / 16.15 | 19.64 |
| Qwen3.8 Flash Next IQ3_S, comfortable | 43.1 / 42.8 / 44.2 | 1,734 / 3,161 / 2,555 | 1.023 / 0.141 / 0.112 | 41.24 / 74.03 / 57.94 | 17.58 |
| Qwen3.8 Flash Next IQ3_S, maximum | 47.1 / 38.5 / 38.0 | 1,318 / 3,401 / 2,154 | 5.337 / 0.084 / 0.081 | 33.28 / 88.40 / 56.81 | 23.78 |

All 18 responses ended with `stop` and contained nonempty output with a code
fence. The Rust code was not compiled and formatting and correctness were not
systematically scored. Identical requested seeds did not yield identical
completion lengths in all runs. The Flash Next maximum warm rates were lower
than the comfortable warm rates here; this limited, sampled sequence does not
establish why or whether that difference is repeatable.

Total GPU VRAM, including the desktop, was sampled at 0.5-second intervals.
The first seconds of server startup were not captured; short spikes can be
missed. All comfortable previews remained below 18.5 GiB **in the samples**,
but this does not establish compliance at full context or under desktop/game
load. The maximum NemoChonk and Flash Next runs left little GPU headroom.
Qwen cgroup memory peaks, including charged page cache, were 32.25 / 31.38 GiB
for Qwen4 comfortable / maximum and 51.36 / 53.62 GiB for Flash Next; the
NemoChonk cgroup peak was not captured. These are not process RSS measurements.

## Configurations and limitations

- **NemoChonk:** Unsloth UD-Q4_K_XL; experimental Strata NemoChonk HIP pilot
  0.2.38 (source `91eb3c22e7e3986030e2304a5d6c77d7672c3494`), Q8_0 KV,
  expert profile off, MTP off, 48 GiB cgroup limit, no swap. Comfortable used
  a 6 GiB expert target and 8.5 GiB backend reserve; maximum used automatic
  experts and 1.5 GiB reserve. The engine also chose different prefill chunks:
  256 versus 1,024. It reported 13.3% versus 36.3% expert slots on GPU.
- **Qwen4:** Abiray IQ3_S, Strata 0.2.33, int8 KV, DFlash2 with speculation
  depth 5, 52 GiB cgroup limit. Comfortable and maximum requested 8,192 MiB
  and 1,024 MiB backend reserves, respectively.
- **Qwen3.8 Flash Next:** Swift 1.5 IQ3_S, Strata 0.2.33, K8V4 KV, MTP
  depth 4, 44 GiB resident budget, 54 GiB cgroup limit. Comfortable and
  maximum requested 8,192 MiB and 1,024 MiB backend reserves, respectively.
  The Qwen builds use source `4f07a6b1821ddb9f367ed113d68341d7761b1ceb`.

The requested sampling and reasoning settings are in the [methodology](../methodology.md#agentic-code-preview)
and the [per-run JSON](2026-12-22-apc-preview.json); not every setting's
backend behavior was independently verified. The exact local launch commands,
configuration, server logs, full streamed events, and sampled telemetry are
retained under the ignored `.benchmarks/v002-preview/` directory on APC. The
JSON records per-run timings, usage, output hashes, and local raw-file paths
without vendoring model outputs. No long-context fill, independent server
restarts, greedy controls, other prompts, or Armatus tests were performed.
