# NemoChonk Q2 MTP on APC — failed load, 2026-12-23

The attempted [v002 short-code](../methodology.md#agentic-code-preview)
benchmark produced **no performance results**. All six starts exited before
readiness: three with comfortable settings and three with maximum settings.
The engine reported `unsupported GGUF expert quant pair (UNKNOWN, Q2_K) in
blk.3` for each. No inference requests ran, so neither profile's runtime VRAM,
output quality, or throughput was validated. The failed starts and their
settings are recorded in [the per-start JSON](2026-12-23-nemochonk-q2-mtp-apc.json);
raw logs and startup GPU telemetry remain under the ignored local
`.benchmarks/nemochonk-q2-mtp/apc/` directory.

APC has an RX 7900 XTX (24 GiB) and 64 GiB system RAM. The candidate was the
local Unsloth `UD-Q2_K_XL` GGUF with the separate Q8_0 MTP GGUF, using the
Strata NemoChonk HIP 0.2.38 pilot at source revision
`91eb3c22e7e3986030e2304a5d6c77d7672c3494`. Both profiles requested MTP
(depth 3, adaptive), a 131,072-token context, Q8_0 KV, no expert profile,
a 48 GiB cgroup memory limit, and no service swap. Comfortable requested a
6 GiB GPU expert target and 8.5 GiB reserve; maximum requested automatic
expert allocation and a 1.5 GiB reserve. These are settings, not evidence
that the 18.5 GiB comfortable target or a maximum profile was achieved.

The loader's rejected pair concerns the up and down expert tensors, before
MTP or request performance could be tested. Supporting this quant requires a
compatible backend or an upstream engine change; the failure alone does not
establish whether the downloaded file is defective.
