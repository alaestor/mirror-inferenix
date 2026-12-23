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

The [methodology index](../docs/benchmark-methodology.md) links each protocol
version to its requests, harnesses, and results. The [v002 methodology](v002/methodology.md)
is in development; its [APC short-code preview](v002/results/apc-preview.md)
is not the complete protocol.
