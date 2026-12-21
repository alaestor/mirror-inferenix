# Benchmark methodology

Results in [benchmarks](benchmarks.md) are comparable only within the same
protocol. Historical measurements used different prompts, sampling, model
builds, and runtime settings; do not rank them against the baseline below.

## Qwen4-35B-A3B baseline (v1)

Run each quant with its own prepared pack and embedded `Q4_K` MTP layer. Use
the BF16 n-gram table, Strata `q4_lite` `v0.2.29`, `ple_io=direct`, `ctx=180224`,
`prefill=4096`, `kv=int8`, `spec=3`, `spec_min_p=0.5`, and
`STRATA_SPEC_COST=1`. Do not use DFlash2, vision, image generation, other
services on the benchmark GPU, or an expert-profile trace learned from another
model. Keep `STRATA_NO_ARENA_THP=1`; enable `STRATA_RDNA23=1` on APC HIP only.
Use automatic expert caching with a 4 GiB VRAM reserve on APC and 1 GiB on
armatus. Record actual expert slots and sysfs/NVIDIA VRAM use; never infer full
residency from the reserve alone. These host limits are fixed across models,
not comparable measures of GPU efficiency across hosts.

For each model, start a fresh server and wait for `/health`. Run one unscored
128-token warm-up, then **two scored** identical decode requests in the same
server process. Use the exact Rust producer-consumer prompt in
[`benchmarks/strata_baseline.py`](../benchmarks/strata_baseline.py), `temperature=0`,
`reasoning_effort=low`, and `max_tokens=1024`. Report each run's generated
tokens, engine-reported decode tok/s, draft offered/accepted, expert hit rate
when available, expert slots, VRAM used/free, and prompt-cache reuse. Do not
average away runs with different output lengths or failed requests. If a
request stops before 1,024 tokens, keep its rate and actual token count visible
but treat large length differences as a comparison caveat.

After decode, run the harness's fixed ~4K-token needle prompt once with
`temperature=0`, `reasoning_effort=off`, and `max_tokens=32`. Record prompt
tokens, engine-reported prefill tok/s, and whether the answer contains
`AMBER-7741`. This is a smoke check, not a broad quality evaluation. Do not
run checksum or other bulk I/O work concurrently: the BF16 n-gram table is
read from disk during inference. Restart the server between models, not
between scored repetitions; the second request may reuse prompt tokens.

Save raw response and `/metrics` JSON alongside the report. Record the exact
first-shard SHA-256, backend binary store path/build ID, draft-pack source,
host GPU, runner arguments and environment, service state, and any background
work. Never copy secrets from a local configuration into a public report.
The committed harness is the authority for prompt bytes and API payloads;
tables in `benchmarks.md` are summaries. Treat a new backend, model revision,
prompt, sampling policy, or memory policy as a new protocol version.

With the server already listening on loopback, capture a run with:

```sh
python3 benchmarks/strata_baseline.py \
  --protocol qwen4-v1 --gpu amd --model MODEL_NAME \
  --engine-config /path/to/server-config.json \
  --output-dir /tmp/inferenix-baseline-RUN_ID
```

Use `--protocol qwen38-v1` for Qwen3.8 and `--gpu nvidia` on armatus.
`--output-dir` must not exist yet. Each directory contains the exact request,
response, metrics, and host telemetry for every phase plus `summary.json`.
The curated machine-readable summaries are in [`benchmarks/results`](../benchmarks/results/).

The common-model cross-host set is ISTA GSQ-RCO IQ3_XXS and IQ3_S. Swift
IQ3_XXS and IQ3_S are APC-only comparison arms because their weights were
downloaded for APC, not armatus. Compare Swift and ISTA within a quant on APC;
do not treat unlike quant/fine-tune pairs as a quantization-only comparison.

### Qwen4 DFlash2 arm (v1-dflash2)

Repeat the same Qwen4 workload and host resource policy in a fresh server for
each model, replacing MTP with the **same** RadixArk Qwen4 DFlash2
`q4_0-selq4` pack (SHA-256
`5998c27230a728413d0011a3f9522ea9f856b1ccd8d7f078c4a3335b62ff008b`),
`draft_tap=block-input`, `draft_fallback=none`, `spec=5`, and
`draft_conf=0.5`. Use each model's prepared `mtp/draft_vocab.bin` for token
mapping. Do not merge these figures with the MTP baseline: changing the draft
mechanism and spec window changes both throughput and acceptance.

## Qwen3.8 Flash-Next baseline (v1)

Use the same warm-up, two scored decode requests, needle prompt, capture format,
and no-background-I/O rule as Qwen4, but start a fresh `strata-flash` `v0.2.29`
server. Qwen3.8 uses its own longer Rust decode prompt in the harness: the
Qwen4 prompt stopped naturally after ~700 tokens during the pilot, making
comparisons sensitive to output length. The common model is ukisai Swift-1.5 GSQ-RCO IQ3_S on both hosts,
with its two source shards and prepared `Q2_0` MTP pack. Fix
`ctx=163840`, `prefill=4096`, `kv=k8v4`, `kv_resident=20480`, `ple_io=direct`,
`spec=4`, `STRATA_SPEC_COST=1`, `STRATA_Q6_PACKED=0`,
`STRATA_NO_ARENA_THP=1`, `conversation_cache_mib=512`, and
`resident_budget_gib=44`. Use automatic expert caching and the same
host-specific VRAM reserves as the validated local policy: 5 GiB on APC and
1 GiB on armatus. Do not add `STRATA_DENSE_F32` or lossy routing shortcuts.
The Qwen3.8 results are a separate family protocol, not a speed comparison
against Qwen4.

## Next protocol: sampled use and repeatability

The v1 baselines above are **greedy throughput probes**, not estimates of
typical interactive use. Do not reinterpret them as sampled results or change
their payloads in place. Before the next tuning decision, version a new
protocol and its exact requests in the harness. Run both a greedy control and
a sampled arm using each model family's published sampling guidance where
available. Record the chosen `temperature`, `top_p`, `top_k`, `min_p`, thinking
mode, and any seed explicitly in every request; do not rely on an undocumented
server default. Include a separate omitted-sampling-fields smoke test to
verify configured defaults, but do not mix it with explicit-policy scores.

Use at least three fixed, representative prompts per family: a code task, a
conversational answer, and a longer-context retrieval task. Keep prompt bytes,
context, output cap, and request order identical across candidates on a host.
Sampled text need not match; report actual output length and stop reason so a
short answer is not mistaken for a faster model. Check answer quality and
format, not just needle recall. Include time to first token and end-to-end
latency alongside decode and prefill rates, expert hit rate, draft acceptance,
and peak RAM/VRAM. Separate warm-cache and cold-start measurements.

For each candidate, use at least three independent server starts and three
scored requests per workload and sampling policy per start, after an unscored
warm-up. Balance candidate order across starts to reduce drift from thermals,
page cache, and background activity. If the API supports reproducible seeds,
pair the same seeds across candidates; otherwise record that sampling variance
is uncontrolled. Publish every run, including failures and early stops, plus
per-start medians and the overall median, interquartile range, and full range.
Treat requests within one server process as correlated; do not present them as
nine independent trials or claim a winner from overlapping spreads. Record
system load and GPU clocks/temperature when available. A new default should
also survive a longer interactive smoke test at its intended sampling policy.

## SOV-Omni-1-Mini pilot (v1)

Use the patched llama.cpp runner and [GGUF publisher's settings](https://huggingface.co/lavendercomputing/SOV-Omni-1-Mini-GGUF):
F16 projector, 8192 context, Jinja templates, flash attention, all decoder
layers offloaded, F16 KV, one slot and greedy sampling. The card recommends
direct replies with thinking disabled when extended reasoning is unnecessary.
Use a dedicated loopback-only config; the original checkpoint's reasoning
router is not included in the GGUF.

Run two independent server starts on APC with the same decoder, projector and
local 16 kHz mono WAV. Each start runs an unscored warm-up with sampling fields
omitted, a 512-token code workload, and a 1024-token-capped audio analysis.
Scored requests specify greedy sampling, disable prompt reuse, fix the seed
and record the server's other sampling defaults. The audio instruction asks for
transcription, possible source and tone. Capture raw responses and timing
statistics, time to first content token, startup and end-to-end latency, and
sample system VRAM and server RSS every 200 ms. This is a single-quant pilot,
not a comparison with the Strata baselines or a claim of a stable winner.

```sh
runner=$(nix build --offline .#sovomni1mini --no-link --print-out-paths)
python3 benchmarks/sovomni1mini.py \
  --runner "$runner/bin/inferenix-sovomni1mini" \
  --config inferenix-sovomni1mini.toml --audio /path/to/16k-mono.wav \
  --output-dir .benchmarks/sovomni1mini-RUN_ID
```

Keep private audio requests, transcripts and server logs in the ignored output
directory. Retain the decoder and projector hashes with the result. Do not
publish a transcript without the user's permission.
