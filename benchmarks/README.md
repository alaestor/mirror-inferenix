# Agentic inference benchmarks

These benchmarks measure **inference performance** for models intended for
agentic work, especially coding and reasoning. They are not evaluations of
model quality, intelligence, safety, or agentic capability, and throughput
figures alone do not identify the best model for a task. Image and audio
specialists need separate, modality-appropriate benchmarks.

Use representative agentic prompts and each model's documented coding and
reasoning settings. Record output lengths, completion status, latency, decode
and prefill rates, and memory use. Check outputs for obvious failures and
requested format so an empty, truncated, or nonsensical response is not presented
as a successful performance result; these checks are not a capability score.

Compare runs only within the same named protocol and workload, with quant,
context, output length, sampling policy, resource limits, and host differences
visible. Sampled runs with different model-specific settings represent practical
use, not an isolated comparison of the sampling policies. A configured context
window is not the same as a full prompt.

For model, quantization, or tuning benchmarks, use the runner's selected
backend; do not add other backends merely to fill out the benchmark. Compare
backends when backend selection is the question, such as when adopting a new
model family or explicitly evaluating an alternative backend. In that case,
hold the workload and model constant where possible and record differences in
prompt rendering, sampling, and supported features.

The [methodology index](../docs/benchmark-methodology.md) links each protocol
version to its requests, harnesses, and results. The [v002 methodology](v002/methodology.md)
is in development; current results are in
[short-code-sweep.md](v002/results/short-code-sweep.md),
[muse-glimmer-apc.md](v002/results/muse-glimmer-apc.md), and
[muse-glimmer-armatus.md](v002/results/muse-glimmer-armatus.md). The
[APC draft sweep](v002/results/2026-12-29-glimmer-draft-apc.md) compares
Glimmer draft lengths 7 and 15 on two quants. A failed
NemoChonk Q2 load is recorded in [nemochonk-q2-mtp-apc.md](v002/results/nemochonk-q2-mtp-apc.md).

# Frontier

Best validated **v002 short-code** warm median decode rate per model family.
Keep this section minimal; put full methodology, caveats, and per-run data in
the linked result files.

## 7900 XTX, 24GB gpu 64GB sys

| Family | Best config | Warm tok/s | Cold tok/s | Peak VRAM | Source |
| --- | --- | ---: | ---: | ---: | --- |
| Qwen4 35B-A3B | `abiray-q3k-maximum` | 196.1 | 190.5 | 21.38 GiB | [short-code-sweep.md](v002/results/short-code-sweep.md) |
| Muse-Glimmer 1.5 30B | Abiray `IQ3_S` + `dflash-q8_0`, K=15 (greedy) | 87.9 | 96.4 | 19.95 GiB | [APC draft sweep](v002/results/2026-12-29-glimmer-draft-apc.md) |
| NemoChonk Nano | `nemochonk-maximum` | 65.4 | 63.3 | 23.63 GiB | [short-code-sweep.md](v002/results/short-code-sweep.md) |
| Qwen3.8 Flash-Next | `qwen38-maximum` | 53.2 | 53.3 | 23.78 GiB | [short-code-sweep.md](v002/results/short-code-sweep.md) |

## Quadro P5000, 16GB gpu 64GB sys

| Family | Best config | Warm tok/s | Cold tok/s | Peak VRAM | Source |
| --- | --- | ---: | ---: | ---: | --- |
| Qwen4 35B-A3B | `ista-iq3xxs-maximum` / `unsloth-iq4xs-maximum` | 49.5 | 50.5 / 48.8 | 14.81 GiB | [short-code-sweep.md](v002/results/short-code-sweep.md) |
| Qwen3.8 Flash-Next | `qwen38-maximum` | 18.4 | 18.2 | 15.07 GiB | [short-code-sweep.md](v002/results/short-code-sweep.md) |
| Muse-Glimmer 1.5 30B | `strata-glimmer-cuda` `IQ3_XXS` `no-dflash`, `kv=q4_0` (greedy) | 10.2 | 10.1 | 15.24 GiB | [muse-glimmer-armatus.md](v002/results/muse-glimmer-armatus.md) |
