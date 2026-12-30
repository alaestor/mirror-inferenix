# Muse-Glimmer 1.5: DFlash length 7 vs. 15 on APC

**Keep 15 as the default.** On the RX 7900 XTX, 7 won the first greedy
request on AtomicChat IQ4_XS but lost on repeated requests. On Abiray IQ3_S,
7 helped sampled decode but not greedy decode. This is one short Rust task
with one seed, not evidence of a universal optimum.

## v002 short-code results, 2026-12-29

Each row covers three fresh engine starts. Pairs are cold / warm. Decode
rates use the median of three cold requests and the median of three
within-start warm medians. Other pairs use medians over three cold and
six warm requests. The [per-request records](2026-12-29-glimmer-draft-apc.json) include
timings, token counts, cache hits, per-start memory samples summarized as
peaks and minima, and decode-rate ranges and interquartile ranges.

| Target | Policy | K | Decode (tok/s) | Tokens | Elapsed (s) | TTFT (ms) | Peak VRAM (GiB) |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| AtomicChat IQ4_XS | greedy | 15 | 83.79 / 87.54 | 1,408 / 1,370 | 16.85 / 15.65 | 60.5 / 23.0 | 20.51 |
| AtomicChat IQ4_XS | greedy | 7 | 89.90 / 83.42 | 1,060 / 1,317 | 11.84 / 15.80 | 60.8 / 22.9 | 20.51 |
| AtomicChat IQ4_XS | sampled | 15 | 74.54 / 80.43 | 1,254 / 1,255 | 16.87 / 15.62 | 62.6 / 24.4 | 20.50 |
| AtomicChat IQ4_XS | sampled | 7 | 70.16 / 67.14 | 1,176 / 1,820 | 16.81 / 27.12 | 63.5 / 24.4 | 20.51 |
| Abiray IQ3_S | greedy | 15 | 96.38 / 87.94 | 1,365 / 948 | 14.21 / 10.79 | 54.5 / 22.9 | 19.95 |
| Abiray IQ3_S | greedy | 7 | 83.81 / 85.33 | 1,399 / 948 | 16.73 / 11.12 | 54.4 / 22.9 | 19.94 |
| Abiray IQ3_S | sampled | 15 | 71.02 / 69.46 | 1,425 / 1,296 | 20.11 / 18.67 | 56.1 / 24.9 | 19.97 |
| Abiray IQ3_S | sampled | 7 | 71.50 / 76.62 | 1,009 / 841 | 14.15 / 10.99 | 55.9 / 24.9 | 20.09 |

On Abiray IQ3_S, 7 improved warm sampled throughput by 10.3% but cold
sampled throughput by only 0.7%. The warm answer was also 455 tokens shorter.
On AtomicChat IQ4_XS, 7 reduced warm sampled throughput by 16.5%.

The engine can produce different answers at different draft lengths, even
when greedy. For example, the IQ4_XS sampled warm answer grew from 1,255
tokens at 15 to 1,820 at 7. Both the lower decode rate and the extra tokens
contributed to the longer wait. Compare rates and response lengths together.
The two GGUFs also come from different publishers: differences between rows
are not purely quantization effects.

## Reproduction and limits

- APC: Radeon RX 7900 XTX (24 GiB), 64 GiB host RAM, HIP `gfx1100`,
  [Strata v0.2.46](https://github.com/Niko1221/Strata/tree/d339af10f7739b49ffcf49349250d7aef39a45a3/engine/src/glimmer)
  via `nix build .#strata-glimmer`. Run the JSON command with the recorded
  target and draft filenames resolved locally and `K` set to 7 or 15.
- Both models used AtomicChat DFlash Q8_0, Q8_0 global KV, automatic
  sliding-window KV (FP16), 131,072 context, 1,024 prefill chunk, one slot,
  suffix off and no projector. The engine reported GPU embedding enabled
  only for IQ3_S, with 160 matrices repacked (+1.50 GiB). These are
  benchmark settings, not a replay of the local service configuration.
- [v002 short-code prompt](../methodology.md#agentic-code-preview), 16,384
  output cap. Reuse the [earlier Glimmer](muse-glimmer-apc.md) 25-token
  rendering without a system or effort header. Send the recorded JSON line
  over `--serve-stdio` three times after readiness, consuming all streamed
  deltas and the final result each time. No inference warm-up or OS cache
  flush. Run order is chronological in the JSON. Separate omitted-sampling
  smoke tests at 7 do not count toward the scores.
- Greedy: temperature 0, top-p 1, top-k 0. Sampled: temperature 1, top-p
  0.95, top-k 64 per the [model card](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B/blob/4bc2b4050e6e7ea0d989131dbe55d7eb5b1a72aa/README.md)
  and [Abiray](https://huggingface.co/Abiray/Muse-Glimmer-1.5-30B-GSQ-RCO-Uncensored-abliterated-GGUF).
  Both use min-p 0 and seed 42. This build parses `temperature`, not `temp`.
- Decode rate excludes the first token. TTFT is time to first nonempty
  delta; elapsed time includes receipt of the final result. Prefill rate
  uses uncached tokens divided by engine prefill seconds; warm requests
  process just one uncached token. Stdio reports rounds, not draft acceptance.
  Memory sampling covers startup through exit every 0.5 s, including desktop
  VRAM. These runs exceed the 18.5 GiB comfortable target.
- All 72 scored requests and both smoke tests ended at EOT. Streamed
  IDs matched the final IDs. All distinct answers had fenced Rust code
  and at most three explanation paragraphs. We did not compile the code.
  No long-context fill, image encoding, CUDA or interactive quality testing.
