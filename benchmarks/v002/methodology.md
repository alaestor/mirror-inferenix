# v002 methodology (draft)

This protocol targets agentic text models, not image or audio-specific models.
The short-code preview below is implemented; the full protocol, including
long-context and other workloads, remains a draft and is not yet validated.

Use the runner's selected backend for model, quantization, and tuning runs.
Compare backends only when backend selection is under test, for example when
adopting a model family or explicitly evaluating an alternative backend. For
such comparisons, keep the model and workload fixed where supported, and report
any differences in prompt rendering, sampling, or backend capabilities.

## Sampled use and repeatability

The [v001 baselines](../v001/methodology.md) are **greedy throughput probes**, not estimates of
typical interactive use. Do not reinterpret them as sampled results or change
their payloads in place. Before the next tuning decision, specify the exact requests in the v002 harness. Run both a greedy control and
a sampled arm using each model family's published sampling guidance where
available. Record the chosen `temperature`, `top_p`, `top_k`, `min_p`, thinking
mode, and any seed explicitly in every request; do not rely on an undocumented
server default. Include a separate omitted-sampling-fields smoke test to
verify configured defaults, but do not mix it with explicit-policy scores.

For the sampled arm, prefer the quant publisher's model card, falling back to
the upstream model card when it provides no applicable settings. Use guidance
for coding and reasoning, not instant, roleplay, or chatbot-specific settings.
Record the source, revision or access date, exact settings and any unsupported
or unspecified fields; do not claim a backend honored settings without checking.
Compare different model-specific sampling policies as practical workloads, not
as controlled sampling-policy comparisons. NemoChonk's [Unsloth card](https://huggingface.co/unsloth/NemoChonk-Nano-95B-A7B-Preview-GGUF)
recommends temperature 1.0, top-p 1.0 and min-p 0.005; its default reasoning
effort is high. Record any deviations.

When comparing quantizations, include a same-host control: comparing one quant
on APC with a different quant on Armatus cannot separate quant effects from
hardware effects. These measurements compare inference performance, not the
quality cost of quantization.

Use at least three fixed, representative prompts per family: a code task, a
reasoning task, and a longer-context retrieval task. The code task should
include the user's Rust producer-consumer example with an explanation of at
most three paragraphs. Keep prompt bytes,
context, output cap, and request order identical across candidates on a host.
Sampled text need not match; report actual output length and stop reason so a
short answer is not mistaken for a faster model. Check for obvious output
failures and the requested format; these are validity checks, not quality
or capability scores. Include time to first token and end-to-end
latency alongside decode and prefill rates, expert hit rate, draft acceptance,
and peak RAM/VRAM. Separate warm-cache and cold-start measurements.

For each candidate, workload, and sampling policy, use at least three
independent server starts. After each start, run the same request **three times
in succession: cold, warm, warm**. The cold request is the first inference
request after the server becomes ready; do not precede it with an inference
warm-up. Run both warm requests in the same process, preserving its caches.
Record any health checks and startup-time expert preloading. Restart before
each workload and policy so another workload does not warm the cold request.
This is a cold *server-request* measurement, not necessarily cold storage or
OS page cache: record their state where observable and do not drop system caches.
Report prompt-cache reuse and expert-cache state where available. Balance
candidate order across starts to reduce drift from thermals, page cache, and
background activity. If the API supports reproducible seeds,
pair the same seeds across candidates; otherwise record that sampling variance
is uncontrolled. Publish every run, including failures and early stops, plus
per-start medians and the overall median, interquartile range, and full range.
Report cold and warm distributions separately. Treat requests within one server
process as correlated; do not present them as nine independent trials or claim
a winner from overlapping spreads. Record
system load and GPU clocks/temperature when available. A new default should
also survive a longer interactive smoke test at its intended sampling policy.

## Planned speculation ablations

Where supported, compare speculation disabled, native MTP, and a compatible
DFlash2 or DSpark drafter as separate arms. DSpark and DFlash2 are distinct
architectures; do not assume their checkpoints or execution paths are
interchangeable. Hold the target model and quant, host, resource profile,
context, prompt, sampling, output limit, and request sequence fixed. Record
draft identity, depth, thresholds, acceptance, throughput, latency, and total
memory use. A missing compatible draft or backend is an unavailable arm, not
a zero-speed result. These ablations are not part of the short-code model
sweep unless explicitly identified in its results.

## APC resource profiles

Measure two separate profiles on APC's 24 GiB GPU:

- **Maximum:** use as much GPU and host memory as practical for inference
  while keeping the system stable. Record the limits and any unused headroom;
  this is not a promise of desktop or gaming capacity.
- **Comfortable:** target at most **18.5 GiB total GPU usage**, including the
  desktop, inference, KV cache, and other GPU allocations. This aims to leave
  approximately 5.5 GiB free for desktop growth and other workloads, not a
  guarantee that a particular game or browser workload will fit.

Measure both profiles with the same model, workloads, context, output budget,
and sampling policies. Record the resource settings, idle and peak total GPU
usage, peak host memory, and background GPU activity. Sample GPU usage throughout
startup and each request; report the sampling interval and any missed telemetry.
An engine's configured reserve is not a measurement of total usage. If the
comfortable run exceeds the target, retain and label it as exceeding the profile
rather than counting it as a compliant result. Establish headroom and test the
full context and output budget before selecting a comfortable configuration;
do not assume an idle or short-request measurement establishes peak usage.

Benchmark without games or other variable GPU work, and record the desktop
state. A separate coexistence test is needed to validate interactive use under
load. The maximum profile should not cause swapping or exhaust memory needed
for basic system operation; record pressure or failures instead of hiding them.
Armatus has only the maximum profile: its 16 GiB GPU is not intended to retain
desktop headroom during inference. Record the resource policy independently for
each host; do not use the APC limit on Armatus.

### Planned long-context workload

For v002, target a 131,072-token context window and a 16,384-token
maximum output budget. The limit is a ceiling, not a required output length.
Measure both short-prompt and near-full-context workloads separately. For the
latter, the complete prompt, including template and special tokens, must fit
within 114,688 tokens when reserving the full output budget. Record actual
token counts, stop reasons, and any truncation; a configured window alone is
not evidence that it was filled. Adjust request timeouts for long prefills and
generations. These are design targets, not an implemented or validated protocol.

Consider the [N5050 C++ working draft](https://www.open-std.org/jtc1/sc22/wg21/docs/papers/2026/n5050.pdf)
as a long-context source. Do not commit the PDF or extracted text. Obtain the
PDF separately, then generate a local text artifact with Poppler:

```sh
pdftotext -enc UTF-8 /path/to/n5050.pdf /path/to/n5050.txt
```

A future protocol must fix and record the PDF checksum, Poppler version and
command, selection and truncation rules, resulting artifact checksum, prompt
construction and tokenizer counts. Check the extracted text for suitability;
if it is too short, select and document additional sources rather than assume
it fills the window. A seeded needle can provide a retrieval check, but its
exact insertion, query and scoring must be specified in the new protocol.

## Agentic-code preview

The fixed prompt is `Write an efficient producer-consumer example in Rust and
explain it in three paragraphs at most.` The sampled preview uses seed 42 and
one fresh server per candidate and resource profile, then captures cold, warm,
warm requests with identical payloads. This is an exploratory subset, not a
complete v002 run: it omits the greedy arm, independent restarts, other
workloads, and long-context fill. Do not use it to select a stable winner.

- NemoChonk Q4: Unsloth card recommends temperature 1, top-p 1, min-p 0.005;
  use high reasoning, top-k 0 (disabled), and record that choice.
- Abiray Qwen4 IQ3_S and Q3_K: [quant card](https://huggingface.co/Abiray/Qwen4-35B-A3B-GSQ-RCO-Uncensored-abliterated-GGUF)
  recommends temperature 1, top-p 0.95, top-k 20, min-p 0 and presence penalty
  0 for coding and reasoning; use high reasoning and repetition penalty 1.
- ISTA-DASLab Qwen4 IQ3_S and IQ3_XXS: the [quant card](https://huggingface.co/ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF)
  reports temperature 1, top-p 0.95 and top-k 20 for thinking, and uses xhigh
  reasoning for its coding evaluations. Use min-p 0, presence penalty 0 and
  repetition penalty 1 as in the upstream thinking settings.
- Unsloth Qwen4 on Armatus: the [quant card](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF)
  specifies temperature 1, top-p 0.95, top-k 20, min-p 0, presence penalty 0,
  repetition penalty 1, and high reasoning by default for thinking mode.
- Swift 1.5 Qwen3.8 IQ3_S: its [model card](https://huggingface.co/tomngdev/Swift1.5-Qwen3.8-Flash-Next-GGUF)
  reports temperature 1, top-p 0.95, top-k 20, min-p 0, presence penalty 0,
  repetition penalty 1, and xhigh thinking in its coding evaluations.

For this preview, the Qwen4 runner uses its configured DFlash2 rather than the
quant card's example MTP setup; NemoChonk uses no MTP. Treat those as measured
backend configurations, not matched speculation policies. The Qwen server also
reports a 12,288-token thinking budget within the 16,384-token total.

The prompt and request settings are fixed in `sequence.py`. Start the server
separately and record the full configuration, startup telemetry, and build. Run:

```sh
python3 benchmarks/v002/sequence.py --family FAMILY --model MODEL_NAME \
  --gpu-vram-used /sys/class/drm/card1/device/mem_info_vram_used \
  --output-dir /path/to/new-result-directory
```

The current capture script does not enforce profile limits or monitor server
startup. Record deviations and failures rather than reporting them as compliant.

## Short-prompt development pilot

`pilot.py` captures one streamed NemoChonk coding request with the card's
sampling settings, token ceiling, raw events, first reasoning or content latency,
and sampled total AMD VRAM and available host memory. Start the server separately
and preserve its command, build ID, model identity, and startup telemetry alongside
the output. This is a development pilot, not a complete v002 run: it does not
orchestrate server starts, monitor startup, implement the other workloads, or
validate quality. Review the final event and output manually.

```sh
python3 benchmarks/v002/pilot.py --model MODEL_NAME \
  --gpu-vram-used /sys/class/drm/card1/device/mem_info_vram_used \
  --output /path/to/new-result.json
```

Select the sysfs device for the GPU being tested rather than assuming `card1`.
The script does not enforce the comfortable limit. Keep private outputs out of
version control, and retain failed and interrupted runs.
