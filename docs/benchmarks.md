---
include_toc: true
---

# Benchmarks

Validated local inference measurements on `apc` and `armatus` (recorded 2026-12-04, updated 2026-12-21). The reproducible protocols are in [benchmark methodology](benchmark-methodology.md); results from different protocols should not be ranked together. Historical Inkling results are in [defunct benchmarks](benchmarks-defunct.md).

## SOV-Omni-1-Mini pilot (APC, 2026-12-21)

The RX 7900 XTX ran the UD-IQ3_S decoder and F16 audio projector on
patched llama.cpp `e0c4891` (HIP). Both independent starts followed the
[v1 pilot protocol](benchmark-methodology.md#sov-omni-1-mini-pilot-v1) at
8192 context, F16 KV and temperature 0, with thinking disabled per request.

| Start | Startup | Text decode (tok/s) | Text TTFT | Audio decode (tok/s) | Audio TTFT | Audio elapsed | Peak VRAM |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 9.51 s | 38.21 | 0.25 s | 38.10 | 0.93 s | 4.76 s | 19.91 GiB |
| 2 | 7.21 s | 38.08 | 0.24 s | 36.68 | 0.90 s | 4.88 s | 19.44 GiB |

Both text requests reached their 512-token limit. The 20.459-second audio
clip produced 147 completion tokens in each run and stopped normally.
All requests reported zero cached prompt tokens.
VRAM is total system GPU usage sampled every 200 ms, including desktop
overhead. The [per-run summaries](../benchmarks/results/2026-12-21-sovomni1mini.json)
include verified weight hashes, request timings and peak server RSS.
The private audio and responses remain in ignored local artifacts. This
confirms the configuration fits and serves audio; output quality, sampled
workloads, other quants and alternative backends remain untested.

## Strata v0.2.33 pin check (APC, 2026-12-16)

On the RX 7900 XTX, we replayed the [v1 workloads](benchmark-methodology.md)
with the new [Strata pin](../pkgs/strata/q4lite-source.json) and packaged
offline server. Each model used a fresh process, the same prepared IQ3_S
and MTP packs, verified first-shard hashes and engine settings as on Dec. 15.
No other inference service, build or checksum ran during measurement.

| Model | v0.2.29 decode tok/s | v0.2.33 decode tok/s | v0.2.33 needle prefill tok/s | Highest observed VRAM |
|---|---:|---:|---:|---:|
| Qwen4 ISTA | 151.2, 152.5 | 201.9, 208.0 | 1,977 | 20.95 GiB |
| Qwen3.8 Swift | 50.1, 47.0 | 62.7, 60.7 | 427 | 21.28 GiB |

All four scored decodes reached 1,024 tokens. Both needle responses matched
exactly. [Per-run results](../benchmarks/results/2026-12-16-strata-0.2.33.json)
include request duration and memory sampled after each request, not continuous
peak memory. Two greedy runs per model in one process show no obvious regression;
they do not establish a repeatable speedup or validate sampled output quality.

## Controlled baseline (Qwen4 v1, 2026-12-15)

All runs used the [fixed Qwen4 protocol](benchmark-methodology.md#qwen4-35b-a3b-baseline-v1): Strata `q4_lite` `v0.2.29`, per-model `Q4_K` MTP, BF16 n-gram, `ctx=180224`, `prefill=4096`, int8 KV, `spec=3`, cost-aware speculation, and a fresh server per model. Each decode cell gives the **two scored requests**, not a best-of result. The unscored 128-token warm-up preceded them. The fixed ~4K-token needle check passed for every row. APC used 4 GiB and armatus 1 GiB VRAM reserve; `RDNA23=1` applied only to APC. All scored MTP requests generated 1,024 tokens.

The [Qwen4 machine-readable summaries](../benchmarks/results/2026-12-15-qwen4.json) retain each request's rate, token count, expert cache metrics, telemetry, and exact engine configuration for both MTP and DFlash2 arms.
The first-shard SHA-256 values verified after the runs were: ISTA IQ3_XXS `6c9edd5ee7913f23bb57160408b0f9c7acf9d92354b84dcaba7bdbc0a0e5b033`, ISTA IQ3_S `4177fa7433d4f4d98a079d2520ae85316151ed883b2a2f2fd1ab05d18c2d73c6`, Swift IQ3_XXS `f16bc2bd2fec98d1b9157920e7d02cd7aa7aa5f6d7fa950d97e5a02ca3ec1a8c`, and Swift IQ3_S `b1e11fac9c155611f1815ef5e7c1e5fc375a7864184326e544e711fa6b310de3`. The shared BF16 n-gram shard was previously verified as `7acac59cc1bc60d702b85cb99bee81f9912a011b91e6051f836af5d45f70ad49`.

| Host | Model | Decode (tok/s) | Needle prefill (tok/s) | Expert slots / 10,240 | Decode expert hit | VRAM free after decode |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| APC | ISTA IQ3_XXS | 143.1, 156.7 | 1,752 | 10,240 | all resident | 3.40 GiB |
| APC | ISTA IQ3_S | 151.2, 152.5 | 1,772 | 10,240 | all resident | 2.33 GiB |
| APC | Swift IQ3_XXS | 150.2, 141.6 | 1,767 | 10,240 | all resident | 3.29 GiB |
| APC | Swift IQ3_S | 152.5, 134.4 | 1,275 | 10,240 | all resident | 2.22 GiB |
| armatus | ISTA IQ3_XXS | 49.7, 49.2 | 256 | 8,246 | 98.5%, 99.3% | 1.19 GiB |
| armatus | ISTA IQ3_S | 48.3, 51.0 | 260 | 7,562 | 98.0%, 98.9% | 1.19 GiB |

The APC pairs overlap substantially; no quant or fine-tune wins reliably from two runs. Swift IQ3_S's prefill result is notably lower and should be repeated before attributing it to the model. The 1.1 GiB smaller IQ3_XXS first shard leaves more APC VRAM free and lets armatus cache 684 additional experts, even when decode speed is similar.

### DFlash2 arm (Qwen4 v1-dflash2)

The same workload and host memory policy used a shared RadixArk `q4_0-selq4` DFlash2 pack, `spec=5`, and confidence 0.5 in place of MTP. Token counts appear where a request stopped before the 1,024-token cap. All needle checks passed. This is **not** an MTP-versus-DFlash speed-tuning sweep.

| Host | Model | Decode run 1 (tok/s; tokens) | Decode run 2 (tok/s; tokens) | Expert slots / 10,240 | Decode expert hit |
| --- | --- | ---: | ---: | ---: | ---: |
| APC | ISTA IQ3_XXS | 150.5; 1,024 | 161.6; 971 | 10,240 | all resident |
| APC | ISTA IQ3_S | 168.2; 1,024 | 171.3; 1,024 | 10,240 | all resident |
| APC | Swift IQ3_XXS | 151.5; 999 | 163.6; 952 | 10,240 | all resident |
| APC | Swift IQ3_S | 124.4; 1,024 | 174.4; 1,024 | 10,240 | all resident |
| armatus | ISTA IQ3_XXS | 46.6; 1,024 | 49.3; 1,024 | 8,512 | 98.8%, 99.4% |
| armatus | ISTA IQ3_S | 49.7; 1,024 | 48.5; 1,024 | 7,809 | 98.4%, 99.1% |

Swift IQ3_S's APC DFlash2 spread is large (draft acceptance rose from 71% to 80%). Neither this arm nor the MTP baseline reproduced the historical 212.9 tok/s figure. Keep per-run rates and output lengths visible rather than ranking the models by a single peak. ISTA IQ3_S with DFlash2 was the strongest *greedy-decode* APC arm in this small sample; ISTA IQ3_XXS trades some speed for about 1.1 GiB more free VRAM. On armatus, DFlash2 did not clearly beat XXS MTP, so retain the simpler MTP policy until sampled, repeated testing justifies a change. The [next protocol](benchmark-methodology.md#next-protocol-sampled-use-and-repeatability) will measure that variance before revising defaults again.

## Controlled baseline (Qwen3.8 Flash-Next v1, 2026-12-15)

The [Qwen3.8 protocol](benchmark-methodology.md#qwen38-flash-next-baseline-v1) uses the same capture sequence but a longer, fixed Rust prompt, Strata `flash_next` `v0.2.29`, the Swift-1.5 IQ3_S model, and its `Q2_0` MTP pack. An initial pilot with the Qwen4 prompt ended early; its figures are excluded. These rates are not comparable to the Qwen4 table because model, prompt, and memory policy differ. All scored requests generated 1,024 tokens; both needle checks passed.

The [Qwen3.8 machine-readable summaries](../benchmarks/results/2026-12-15-qwen38.json) retain per-request metrics and exact engine configurations.

| Host | Decode (tok/s) | Tokens | Needle prefill (tok/s) | Expert slots | Decode expert hit | VRAM free after decode |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| APC | 50.1, 47.0 | 1,024, 1,024 | 147.9 | 6,923 | 86.7%, 85.1% | 2.54 GiB |
| armatus | 19.5, 19.6 | 1,024, 1,024 | 154.3 | 4,549 | 89.2%, 88.8% | 0.94 GiB |

APC's needle prefill fell from 444 tok/s in the excluded pilot to 148 tok/s in the scored run despite the same needle payload. Treat prefill as unstable here; the controlled result is a decode baseline, not evidence of a prefill regression.

## Historical validated defaults (different protocols)

| Host | Model | Backend | Quant & Policy | Decode (`tok/s`) | Prefill (`tok/s`) | VRAM / Free RAM |
| --- | --- | --- | --- | ---: | ---: | --- |
| `apc` | Swift-Qwen4-35B-A3B | Strata `q4_lite` `v0.2.29` (HIP, `RDNA23=1`) | `GSQ-RCO-IQ3_S`, `q4_0-selq4` DFlash2 (213 MiB, `spec=5`, `conf=0.5`, `SPEC_COST=1`), `prefill=8192`, `ctx=163840`, `kv=int8`, `vram_reserve=4096` (all-resident), CPU vision | **212.9** | **2,848.4** (5.4K) | 20.0 / 42 GiB |
| `apc` | Qwen4-35B-A3B | Strata `q4_lite` `v0.2.29` (HIP, `RDNA23=1`) | `UD-IQ4_XS`, `q4_0-selq4` DFlash2 (213 MiB, `spec=5`, `conf=0.5`, `SPEC_COST=1`), `prefill=8192`, `ctx=163840`, `kv=int8`, `vram_reserve=6144`, CPU vision | **135.7–153.8** | **3,638.6** (5.4K) | 19.4 / 38 GiB |
| `apc` | Swift-1.5 Qwen3.8-Flash-Next | Strata `flash_next` `v0.2.29` (HIP) | `GSQ-RCO-IQ3_S`, `Q2_0` MTP (`spec=4`, `SPEC_COST=1`, `Q6_PACKED=0`), `ctx=163840`, `kv=k8v4` (`20480` resident), `vram_reserve=5120`, `conv_cache=512`, CPU vision | **53.3–54.7** | **821.8** (6.2K) | 21.1 / 7.8 GiB |
| `armatus` | Swift-Qwen4-35B-A3B | Strata `q4_lite` `v0.2.29` (CUDA `sm_61`) | `GSQ-RCO-IQ3_S`, `q4_0-selq4` DFlash2 (213 MiB, `spec=4`, `conf=0.5`, `SPEC_COST=1`), `prefill=4096`, `ctx=180224`, `kv=int8`, `vram_reserve=1024`, CPU vision | **49.3–50.7** | 261.2 (5.4K) | 14.7–15.2 / 42 GiB |
| `armatus` | Qwen4-35B-A3B | Strata `q4_lite` `v0.2.29` (CUDA `sm_61`) | `UD-IQ4_XS`, `q4_0-selq4` DFlash2 (213 MiB, `spec=4`, `conf=0.5`, `SPEC_COST=1`), `prefill=4096`, `ctx=180224`, `kv=int8`, `vram_reserve=1024`, CPU vision | **46.8–48.1** | **326.6** (5.4K) | 14.7–15.2 / 38 GiB |
| `armatus` | Swift-1.5 Qwen3.8-Flash-Next | Strata `flash_next` `v0.2.29` (CUDA `sm_61`) | `GSQ-RCO-IQ3_S`, `Q2_0` MTP (`spec=4`, `SPEC_COST=1`, `Q6_PACKED=0`, `ADAPT_MID=0`, `DENSE_F32=1`), `ctx=180224`, `kv=k8v4` (`20480` resident), `vram_reserve=1024`, `conv_cache=512`, CPU vision | **20.5–20.8** | 233.1 (6.2K) | 15.1–15.5 / 11.0 GiB |

## Hosts & Engine Pins

| Host | CPU / RAM | GPU / PCIe | Kernel & Stack |
| --- | --- | --- | --- |
| `apc` | Ryzen 7 5800X3D (8C/16T), 62 GiB (18 GiB swap) | RX 7900 XTX 24 GiB (`gfx1100`, ~2.3 GiB desktop VRAM), PCIe 4.0 x16 | Linux 7.3.7, ROCm 7.2.3 |
| `armatus` | Core i7-7820HQ (4C/8T), 62 GiB (0 swap) | Quadro P5000 16 GiB (`sm_61`, ~10 MiB idle VRAM), PCIe 3.0 x16 | Linux 6.18.66, NVIDIA 580.196.07, CUDA 12.8 |

- **Strata `q4_lite` / `flash_next` + `strata-vision`:** `Niko1221/Strata` measured at `v0.2.29` (`3f72fa28`; prior `apc` Qwen4 runs measured on `v0.2.26` `119f81f2`). Built with `STRATA_Q6K_EXPERTS=ON` (and `STRATA_EXPERIMENTAL_SM60=ON` on `armatus`); `strata-vision` is CPU-only.
- **UnbiasedStrata `0.1.45-poly.1`:** `robertkarl/UnbiasedStrata` @ `9f751922` + `robertkarl/llama.cpp` @ `db1f382b`, `STRATA_DENSE_F32=1` on `sm_61`.
- **`stable-diffusion.cpp` (`sd-cli`):** `leejet/stable-diffusion.cpp` @ `2988060` + `leejet/ggml` @ `d25b121c` ([pkgs/stable-diffusion-cpp/sources.json](../pkgs/stable-diffusion-cpp/sources.json)), `SD_HIPBLAS=ON` (`gfx1100`) on `apc` and `SD_CUDA=ON` (`sm_61`, CUDA 12.8) on `armatus`.
- **Upstream `llama.cpp` (comparison only):** `ggml-org/llama.cpp` @ `66f43d51`, CUDA 12.8 `sm_61`.

## Methodology

- **4K Prefill + Needle:** Repeated-prose prompt (~4.4–5.1K tokens) embedding needle `AMBER-7741`, `enable_thinking = false`, `temperature = 0.0`, `max_tokens = 32`.
- **Vision (Qwen4):** 128×128 RGBY four-quadrant PNG via CPU `strata-vision` (`mmproj-BF16.gguf`, 0 VRAM), expecting `Red, Green, Blue, Yellow`.
- Rates are engine-reported `timings.predicted_per_second` and `timings.prompt_per_second`.

### ISTA Qwen4 GSQ-RCO IQ3_XXS vs IQ3_S (2026-12-15)

Both quantizations are from the same [ISTA-DASLab Qwen4 GSQ-RCO release](https://huggingface.co/ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF), paired with its existing BF16 n-gram file. Strata `q4_lite` `v0.2.29` used MTP packed from each model's embedded draft, `ctx=180224`, `int8` KV, `prefill=4096`, `spec=3`, `spec_min_p=0.5`, cost-aware speculation, and `ple_io=direct`. The prompt was “Write an efficient producer-consumer example in Rust, with a two-paragraph explainer,” at temperature 0 and a 1,024-token limit. Each cell shows two runs of the same prompt. These are decode measurements only, not a quality or prefill comparison.

| Host | Quant | Decode (tok/s) | Decode expert hit | Expert slots / 10,240 |
| --- | --- | ---: | ---: | ---: |
| `apc` (4 GiB VRAM reserve) | IQ3_XXS | 150.8, 143.5 | — | — |
| `apc` (4 GiB VRAM reserve) | IQ3_S | 152.7, 145.2 | — | — |
| `armatus` (1 GiB VRAM reserve) | IQ3_XXS | 48.4, 46.6 | 98.0%, 99.4% | 8,246 |
| `armatus` (1 GiB VRAM reserve) | IQ3_S | 45.2, 47.6 | 97.4%, 98.9% | 7,562 |

On `armatus`, the smaller quant fits 684 additional experts within the same GPU budget; both left about 1.1 GiB VRAM free because automatic caching consumed the saved space. Decode differences are small relative to run-to-run variation. The repeated requests reused 36 prompt tokens, but decode was measured over 1,024 generated tokens in every run.

**Additional `apc` XXS check (same prompt, `STRATA_RDNA23=1`):** With all 10,240 experts resident and a 4 GiB VRAM reserve, MTP decoded 1,024 tokens at **143.2 tok/s**. Reusing the existing Qwen4 DFlash2 pack instead of MTP (`spec=5`, confidence 0.5) decoded 1,024 tokens at **170.5 tok/s** and 2,000 tokens at **166.0 tok/s**. The earlier **212.9 tok/s** result below was for the now-removed ukisai Swift IQ3_S model, not ISTA XXS; it has not been reproduced with ISTA XXS.

**Swift IQ3_XXS retest on `apc`:** The newly downloaded ukisai Swift IQ3_XXS shards were prepared separately and tested with the same prompt, Strata binary, `RDNA23=1`, `ctx=180224`, `prefill=4096`, int8 KV, 4 GiB reserve, and all-resident experts. MTP (`spec=3`) decoded 1,024 / 2,000 tokens at **142.0 / 151.4 tok/s**. With the same DFlash2 pack and `spec=5`, it decoded 1,022 / 2,000 tokens at **143.3 / 145.6 tok/s**, versus ISTA IQ3_XXS's **170.5 / 166.0 tok/s**. DFlash2 accepted 537/747 and 1,089/1,484 Swift draft tokens (71.9% / 73.4%), versus 680/844 and 1,247/1,574 for ISTA (80.6% / 79.2%). The old 212.9 tok/s result used **Swift IQ3_S**, not this IQ3_XXS; its different quant, context/prefill settings, and prompt make it a historical result rather than a controlled comparison. No quality or vision testing was done for the new Swift IQ3_XXS.

## Qwen4-35B-A3B on `armatus` (Quadro P5000 16 GiB, CUDA 12.8)

All arms ran at `ctx = 180224` (`int8`/`q8_0` KV, 1 GiB VRAM reserve). Strata used `--ple-io direct`, `--spec 4`, `--vram-reserve-mib 1024`, and CPU `strata-vision` (`4` threads). All arms returned `AMBER-7741`; CPU vision returned `Red, green, blue, yellow` in ~1 s.

| Engine | Quant | Mode | Decode (`tok/s`) | 4K Prefill (`tok/s`) | Expert Hit (Decode) | VRAM / RAM Used | Temp / Power |
| --- | --- | --- | ---: | ---: | --- | --- | --- |
| **Strata `v0.2.29`** | **`Swift IQ3_S`** | **+ `Q4_K` MTP (`spec=3`, `min-p=0.5`, `SPEC_COST=1`, `pf=2048`)** | **55.0** (2000 tok / 36.4 s, `length`) | 312.3 (14.5 s) | **98.2%** (+0.7% PCIe) | **14.8 / 21.0 GiB** | 60 °C / 49.4 W |
| **Strata `v0.2.29`** | **`Swift IQ3_S`** | **+ `Q4_K` MTP (`spec=3`, `min-p=0.5`, `SPEC_COST=1`, `pf=4096`)** | **54.1** (1995 tok / 36.9 s, `stop`) | 342.8 (13.2 s) | **98.1%** (+0.8% PCIe) | **14.8 / 21.1 GiB** | 59 °C / 44.9 W |
| Strata `v0.2.29` | `Swift IQ3_S` | No MTP (`pf=4096`) | 41.4 (1728 tok / 41.7 s, `stop`) | 345.0 (13.1 s) | 98.2% (+0.4% PCIe) | 14.8 / 21.1 GiB | 59 °C / 45.9 W |
| Strata `v0.2.29` | `Swift IQ3_S` | No MTP (`pf=2048`) | 40.7 (1805 tok / 44.3 s, `stop`) | 320.8 (14.1 s) | **98.3%** (+0.4% PCIe) | 14.8 / 21.1 GiB | 60 °C / 46.2 W |
| **Strata `v0.2.29`** | **`UD-IQ4_XS`** | **+ `IQ4_NL` MTP (497 MiB, `spec=3`, `min-p=0.5`, `SPEC_COST=1`, `pf=4096`)** | **46.2** (2000 tok / 44.0 s, `length`) | 324.0 (5.4K, 16.8 s) | 94.2% (+0.6% PCIe) | **14.8 / 24.0 GiB** | 48 °C / 65.5 W |
| Strata `v0.2.26` | `UD-IQ4_XS` | No MTP | 41.5 (2000 tok / 48.6 s) | **445.7** (10.4 s) | 95.6% (+0.2% PCIe) | 15.3 / 24.8 GiB | 59 °C / 44.9 W |
| Strata `v0.2.29` | `UD-IQ4_XS` | No MTP | 38.6 (1882 tok / 49.5 s, `stop`) | 439.3 (10.6 s) | **95.6%** (+0.2% PCIe) | 15.3 / 24.9 GiB | 61 °C / 44.0 W |
| **Strata `v0.2.26`** | **`UD-Q6_K_XL`** | **No MTP (warm / cold)** | **38.2 / 32.3** (2000 tok) | **411.3 / 404.6** | 89.8% (+1.0% PCIe) | 15.3 / 32–37 GiB | 57–65 °C / 32–45 W |
| Strata `v0.2.29` | `UD-Q6_K_XL` | No MTP | 36.4 (2000 tok / 55.7 s) | 408.2 (11.4 s) | 89.9% (+1.1% PCIe) | 15.3 / 33.6 GiB | 59 °C / 43.9 W |
| Strata `v0.2.26` | `UD-Q6_K_XL` | + MTP | 27.3 (1633 tok / 59.9 s, `stop`) | 376.3 (11.8 s) | 87.6% (+2.8% PCIe) | 15.3 / 32 GiB | 62 °C / 31.7 W |
| `llama.cpp` `66f43d51` | `UD-Q6_K_XL` | No MTP (`--fit on`) | 19.2 (2000 tok / 103.9 s) | 256.7 (17.3 s) | Layers 13–40 on CPU | 15.2 / 3.7 GiB RSS | 56 °C / 33.7 W |
| `llama.cpp` `66f43d51` | `UD-Q6_K_XL` | + MTP (`draft-mtp`) | 16.9–19.1 | 235.8 (18.9 s) | `blk.40` on CPU | 15.2 / 3.7 GiB RSS | 56 °C / 33.7 W |

- **Quant choice:** `Swift GSQ-RCO-IQ3_S` with its in-file 497 MiB `Q4_K` MTP head hits **54.1–55.0 tok/s** decode on 16 GiB Pascal (+42% over `UD-IQ4_XS`, +51% over `UD-Q6_K_XL`), keeps **98.1–98.2%** of experts VRAM-resident, and trims host RAM to `21.1 GiB` (vs `33.6 GiB` for `UD-Q6_K_XL`). The trade-off on `sm_61` is ~16–22% slower 4.5K prefill (`342.8 tok/s` at `--prefill 4096` vs `408.2`/`439.3 tok/s` for `UD-Q6_K_XL`/`UD-IQ4_XS`). Between the two Unsloth quants without MTP, `UD-IQ4_XS` lifts decode and 4K prefill by ~8.5% (`41.5` vs `38.2 tok/s`) and saves ~10–12 GiB RAM.
- **MTP & `v0.2.29` on Pascal:** On `UD-Q6_K_XL`, the old 2.0 GiB `Q8_0` MTP sidecar pack evicted hot experts on 16 GiB VRAM and regressed decode (`32.3 → 27.3 tok/s`); leave `USE_MTP=0` with `--spec 4` for `UD-Q6_K_XL`. Re-packing Unsloth's `Q8_0` sidecar with `v0.2.29` and `INFERENIX_MTP_EXPERTS_QWEN4=iq4_nl` (`497 MiB` total + `draft_vocab.bin`, dropping the old `1.08 GiB` duplicated `token_embd`/`output` weights) lifts `UD-IQ4_XS` decode by **+19.7%** (`38.6 → 46.2 tok/s`, `94.2%` expert hit, `14.8 GiB` VRAM, RGBY vision in `2.14 s`). On `Swift IQ3_S`, the 497 MiB `Q4_K` MTP pack costs only ~0.1% expert hit rate (`98.3% → 98.2%`) and boosts decode by **+35%** (`40.7 → 55.0 tok/s`, 72–74% draft acceptance). Strata `v0.2.29`'s `Q4LITE_BW_Q4` and SealKV fast paths require `sm_70..sm_120a`, while **DFlash2** runs natively on `sm_61` via non-Tensor-Core CUDA kernels when `"drafting": "manual"` is passed.
- **vs `llama.cpp`:** Strata's hot-expert VRAM cache + RAM-resident overflow beats `llama.cpp`'s static per-layer CPU split by **1.7–2.0× on decode** and **1.6× on 4K prefill**.

### DFlash2 on `armatus` (`v0.2.29` CUDA `sm_61`)

Measured on `armatus` (`ctx=180224`, `--kv int8`, `--prefill 4096`, `--ple-io direct`, `--vram-reserve-mib 1024`, `STRATA_SPEC_COST=1`, CPU `strata-vision`) using the same `q4_0-selq4` DFlash2 pack (213 MiB disk / 409 MiB VRAM, `5998c272...`). All arms passed `AMBER-7741`, identified all four RGBY vision quadrants accurately, and produced coherent Rust output.

| Quant | Drafter | Sampled Decode (`temp=0.2`, 2K tok) | Greedy Decode (`temp=0.0`, 1024 tok) | 5.4K Prefill (`tok/s`) | RGBY Vision (wall) | Expert Hit (Greedy / Sampled) | VRAM (Greedy / Post-Bench) |
| --- | --- | ---: | ---: | ---: | ---: | --- | --- |
| `UD-IQ4_XS` | `IQ4_NL` MTP (`spec=3`, `min-p=0.5`) | 42.4 (1471 tok) | 42.2 (baseline) | 330.2 | 2.05 s | 93.6% / — | 15,164 / 15,162 MiB |
| `UD-IQ4_XS` | DFlash2 (`spec=3`, `conf=0.5`) | — | 46.6 (+10.4%) | — | — | 94.2% / — | 15,040 MiB |
| **`UD-IQ4_XS`** | **DFlash2 (`spec=4`, `conf=0.5`)** | **46.8 (+10.4%)** | **48.1 (+14.0%)** | **326.6** | **2.00 s** | **94.6% / 95.0%** | **15,054 / 15,192 MiB** |
| `UD-IQ4_XS` | DFlash2 (`spec=5`, `conf=0.5`) | 46.3 (+9.2%) | 48.4 (+14.7%) | 324.7 | 2.39 s | 94.6% / 95.2% | 15,074 / 15,210 MiB |
| `Swift IQ3_S` | `Q4_K` MTP (`spec=3`, `min-p=0.5`) | 46.2 | 47.7 (baseline) | 263.1 | 2.61 s | 97.3% / 98.0% | 15,164 / 15,292 MiB |
| `Swift IQ3_S` | DFlash2 (`spec=3`, `conf=0.5`) | — | 48.3 (+1.3%) | — | — | 97.6% / — | 15,036 MiB |
| **`Swift IQ3_S`** | **DFlash2 (`spec=4`, `conf=0.5`)** | **50.7 (+9.7%)** | **49.3 (+3.4%)** | **261.2** | **2.52 s** | **97.7% / 98.2%** | **15,052 / 15,180 MiB** |
| `Swift IQ3_S` | DFlash2 (`spec=5`, `conf=0.5`) | 46.1 (-0.2%) | 45.1 (-5.5%) | 260.0 | 2.62 s | 97.8% / 98.4% | 15,070 / 15,198 MiB |

- **Pascal sweet spot (`spec=4`):** Without Tensor Cores on `sm_61`, verifying 5 tokens (`spec=5`) barely ties `spec=4` on `UD-IQ4_XS` and regresses on `Swift IQ3_S` (`49.3 → 45.1 tok/s` greedy). At `spec=4`, DFlash2 lifts `UD-IQ4_XS` by **+14.0% greedy / +10.4% sampled** while saving ~110 MiB VRAM and raising expert hit rate by **+1.0%** (`93.6% → 94.6%`), nearly matching `Swift IQ3_S` decode while keeping `UD-IQ4_XS`'s +25% faster prefill (`326.6` vs `261.2 tok/s`) and 4-bit quant quality.

## Qwen4-35B-A3B on `apc` (RX 7900 XTX 24 GiB, HIP)

Measured on Strata `v0.2.26` `q4_lite` (`--kv int8`, `--ple-io direct`, `--spec 4`, `--resident-budget-gib 44`, CPU vision enabled). All arms returned `AMBER-7741`; CPU vision answered in 1.59 s (67.1 tok/s). Thermals: 63–69 °C, 73–76 W.

| Quant | MTP | Context | `VRAM_RESERVE_MIB` | VRAM Used / Free | RAM Used (Avail) | Decode (`tok/s`) | 4K–5K Prefill (`tok/s`) | Expert Hit |
| --- | --- | ---: | ---: | --- | --- | ---: | ---: | ---: |
| **`UD-IQ4_XS` (`v0.2.29`)** | **On (`IQ4_NL` 497 MiB, `spec=3`, `SPEC_COST=1`, `pf=8192`)** | **163,840** | **6144** | **21.4 / 2.6 GiB** | **26 GiB (35 GiB)** | **109.0** | **2,186.7** (5.4K) | **96.5%** |
| `UD-IQ4_XS` (`v0.2.26`) | On (`Q8_0` 2.0 GiB) | 180,224 | 4096 | 22.8 / 1.2 GiB | 18 GiB (43 GiB) | 102.2 | 1,570.8 | 97.4% |
| `UD-IQ4_XS` (`v0.2.26`) | On (`Q8_0` 2.0 GiB) | 163,840 | 6144 | 20.8 / 3.2 GiB | 21 GiB (41 GiB) | 95.1 | 1,527.8 | 95.9% |
| `UD-IQ4_XS` | Off | 180,224 | 3072 | 23.7 / 0.3 GiB | 16 GiB (46 GiB) | 88.4 | **1,606.5** | **99.3%** |
| `UD-Q6_K_XL` | Off | 180,224 | 4096 | 22.8 / 1.2 GiB | 26 GiB (36 GiB) | **64.4** | 1,442.9 | 93.1% |
| `UD-Q6_K_XL` | On | 180,224 | 4096 | 22.8 / 1.2 GiB | 28 GiB (33 GiB) | 56.8 | 1,228.2 | 89.9% |

- **MTP trade-off:** `UD-IQ4_XS` fits almost entirely in 24 GiB alongside the 2.0 GiB `Q8_0` MTP head (`88.4 → 95–102 tok/s`), whereas `UD-Q6_K_XL` already overflows VRAM so MTP evicts experts (`64.4 → 56.8 tok/s`).
- **ROCm `VRAM_RESERVE_MIB`:** `hipMemGetInfo` ignores desktop VRAM (~2.3 GiB), so `--vram-reserve-mib` acts as `desktop_vram + free_headroom`. `6144` leaves ~2.8–3.2 GiB truly free VRAM while holding full decode speed.
- **KV cache precision (`int8` / `q8_0`):** Keep `--kv int8` on Qwen4 quants. Independent KLD evaluation on `GSQ-RCO-IQ3_S` at 256K context ([ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF#35](https://huggingface.co/ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF/discussions/35)) shows `q8_0/q8_0` preserves **99.55%** precision vs the BF16 floor (`+0.000159` mean KLD excess), whereas `q4_0/q4_0` degrades sharply (**80.7%**) and `q8_0/q4_0` (`k8v4`) drops to **88.8%**. Because Qwen4 only has 10 full-attention layers (2 KV heads × 256), `int8` KV stays small even at 164K–180K context.

### DFlash2 & `STRATA_RDNA23=1` on `apc` (`UD-IQ4_XS`, `v0.2.29` HIP)

Measured on `UD-IQ4_XS` (`ctx=163840`, `--kv int8`, `--prefill 8192`, `--ple-io direct`, `--vram-reserve-mib 6144`, `--resident-budget-gib 44`, `STRATA_SPEC_COST=1`, CPU `strata-vision`). `STRATA_RDNA23=1` on RX 7900 XTX uses [`0003-rdna23-allow-7900-xtx.patch`](../pkgs/strata/patches/0003-rdna23-allow-7900-xtx.patch) widening the `gfx1100` card guard (`mp == 48 || 96`, `vram <= 26 GiB`, dropping the `"7900 XTX"` exclusion), and is enabled by default on HIP (`INFERENIX_RDNA23_QWEN4=1`). All arms passed `AMBER-7741` needle recall, identified all four RGBY vision quadrants accurately, and generated coherent Rust code.

| Configuration | Decode (Rust ~2K tok, `tok/s`) | 5.4K Prefill (`tok/s`) | RGBY Vision (wall) | Expert Hit | VRAM Used | Draft Pack (disk) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Stock `v0.2.29` + `IQ4_NL` MTP (baseline) | 109.0 | 2,186.7 | 1.39 s | 96.5% | 21.40 GiB | 497 MiB |
| Stock `v0.2.29` + DFlash2 (`spec=6`, `conf=0.35`) | 112.7 (+3.4%) | 2,223.9 | 1.44 s | 97.0% | 20.15 GiB | 213 MiB |
| Stock `v0.2.29` + DFlash2 (`spec=5`, `conf=0.5`) | 113.3 (+3.9%) | 2,225.3 | 1.33 s | 96.7% | 20.10 GiB | 213 MiB |
| Patched `RDNA23=1` (`EXACT=1`) + `IQ4_NL` MTP | 122.9 (+12.8%) | 2,201.1 | 1.46 s | 96.7% | 19.68 GiB | 497 MiB |
| Patched `RDNA23=1` (`FAST`) + `IQ4_NL` MTP | 124.8 (+14.5%) | 3,612.2 (+65.2%) | 1.10 s | 96.8% | 19.68 GiB | 497 MiB |
| Patched `RDNA23=1` (`FAST` + `KEEP_PCIE=1`) + `IQ4_NL` MTP | 129.5 (+18.8%) | 3,604.7 (+64.8%) | 1.16 s | 96.8% | 20.24 GiB | 497 MiB |
| **Patched `RDNA23=1` (`FAST`) + DFlash2 (`spec=5`, `conf=0.5`)** | **135.7** (+24.5%) | **3,638.6** (+66.4%) | **1.02 s** | 96.8% | **19.44 GiB** | **213 MiB** |
| Patched `RDNA23=1` (`FAST` + `KEEP_PCIE=1`, warm) + DFlash2 | 141.2 (+29.5%) | 3,635.1 (+66.2%) | 0.98 s | 96.9% | 20.00 GiB | 213 MiB |
| Patched `RDNA23=1` (`FAST` + `ADAPT_OVERLAP=0`) + DFlash2 | 153.8 (+41.1%) | 3,603.5 (+64.8%) | 0.79 s | 96.5% | 19.99 GiB | 213 MiB |
| Patched `RDNA23=1` (`EXACT=1`) + DFlash2 (`spec=5`, `conf=0.5`) | 148.1 (+35.9%) | 2,227.1 | 1.34 s | 96.8% | 19.41 GiB | 213 MiB |

- **Deterministic greedy A/B (`temperature=0.0`, 1024 tok):** Eliminating `temp=0.2` thinking-vs-code length variance shows all `STRATA_RDNA23=1` + DFlash2 arms tie in the answering phase at **~166 tok/s** (vs **107.4 tok/s** stock MTP): stock MTP `96.0 tok/s` overall (`107.4` answering); `EXACT=1` + DFlash2 `132.4 tok/s` (`165.7` answering, 77.4% accept); `FAST` + DFlash2 `126.7 tok/s` (`166.2` answering, 77.0% accept); `FAST + ADAPT_OVERLAP=0` + DFlash2 `126.2 tok/s` (`165.8` answering, 77.0% accept); `FAST + KEEP_PCIE=1` + DFlash2 `121.5 tok/s` (`120.5` with `ADAPT_OVERLAP=0`, 74.9% accept). Neither `STRATA_RDNA23_KEEP_PCIE=1` (PCIe only served 2–8 experts out of >500k routed at 96.8% VRAM hit rate) nor `STRATA_ADAPT_OVERLAP=0` improves decode over plain `STRATA_RDNA23=1`.
- **DFlash2 on HIP (`gfx1100`):** Runs natively on stock `v0.2.29` HIP with `STRATA_DFLASH_WMMA` already enabled by default, requiring only `"drafting": "manual"` in the server JSON config so `serve.server` does not strip `--draft dflash2` on non-CUDA backends. Packing `RadixArk/Qwen4-35B-A3B-Dflash2` with `dflash2_pack.py --q4_0 --q4_0-selector` takes **213 MiB** on disk / **409 MiB** VRAM (including the 170.3 MiB reduced draft head), reclaiming ~170 expert cache slots (`7,237` vs `7,067`) over the 497 MiB `IQ4_NL` MTP pack.
- **Why `STRATA_RDNA23=1` wins on 7900 XTX:** Enables `STRATA_Q4_OPT` on HIP (including the `Q4_K` down fastpath used by `UD-IQ4_XS`, 2048-wide BF16/GDN reads, tile-8 expert kernels, `STRATA_I8_DEFER=1`, `STRATA_GU_NT512=1`, `STRATA_ONE_TOKEN_COMMIT=1`), while safely staying on AVX2 on `apc`'s Zen 3 (`5800X3D`) CPU via `cpu_avx512_ok()`. `FAST` mode additionally enables `STRATA_GDN_CHUNKED=1`, `STRATA_PF_HCDOWN=1`, and `STRATA_GR_FUSED=1` (+65–66% 5.4K prefill), whereas `STRATA_RDNA23_EXACT=1` keeps 2.2K prefill. Note: a cold-page-cache `FAST + KEEP_PCIE=1` run hit 3.87 s of Linux KFD GPU memory-eviction pauses (`107.3 tok/s`), disappearing on warm runs (`141.2 tok/s`).

### Swift-Qwen4-35B-A3B (`GSQ-RCO-IQ3_S`) on `apc` (Strata `v0.2.29`, HIP)

Measured with `ctx=163840`, `--kv int8`, `--ple-io direct`, `--vram-reserve-mib 6144`, `--resident-budget-gib 44`, BF16 n-gram PLE (`Qwen4-35B-A3B-ngram-BF16.gguf`), in-file `blk.40` `Q4_K` MTP pack (497 MiB + `draft_vocab.bin`), and CPU `strata-vision`. All arms recalled `AMBER-7741` (6,180 tok); the `4096`/`8192` prefill arms also recalled `COBALT-9182` (15,901 tok), and the four `2048` arms identified the RGBY vision quadrants in `0.76–0.94 s`.

| MTP & Spec Tuning | `--prefill` | Ready (`s`) | Decode (`tok/s`) | Draft Accept | 6.2K Prefill (`tok/s`) | 16K Prefill (`tok/s`) | Expert Hit | VRAM Used / Free |
| --- | ---: | ---: | ---: | --- | ---: | ---: | ---: | --- |
| **MTP on, `spec=3`, `min-p=0.5`, `SPEC_COST=1`** | **8192** | 23 | **116.3** (1,443 tok, `stop`) | 766/1,121 (68.3%) | **2,537.7** | **3,075.3** | **99.8%** | 21.1 / 2.8 GiB |
| MTP on, `spec=3`, `min-p=0.5`, `SPEC_COST=1` | 4096 | 18 | 112.8 (2,000 tok, `length`) | 1,177/1,564 (75.3%) | 2,093.2 | 2,620.4 | 99.7% | 21.1 / 2.9 GiB |
| MTP on, `spec=3`, `min-p=0.5`, `SPEC_COST=1` | 2048 | 21 | 111.9 (1,912 tok, `stop`) | 1,163/1,554 (74.8%) | 1,273.9 | — | 99.8% | 21.1 / 2.9 GiB |
| MTP on, `spec=3`, `min-p=0.5`, `SPEC_COST=0` | 2048 | 19 | 106.7 (1,768 tok, `stop`) | 1,009/1,335 (75.6%) | 1,308.4 | — | 99.7% | 21.1 / 2.9 GiB |
| MTP on, `spec=4` (default) | 2048 | 18 | 102.7 (1,195 tok, `stop`) | 754/1,371 (55.0%) | 1,380.6 | — | 99.8% | 21.2 / 2.8 GiB |
| MTP off, `spec=4` (suffix only) | 2048 | 21 | 101.6 (2,000 tok, `length`) | 524/745 (70.3%) | 1,540.3 | — | — | 20.4 / 3.5 GiB |

- **Why `IQ3_S` + in-file `Q4_K` MTP shines on 24 GiB:** Packing `blk.40` natively in `Q4_K` takes only 497 MiB (vs 2.0 GiB for the `Q8_0` sidecar), keeping **99.8%** of routed experts VRAM-resident alongside `~2.8 GiB` free VRAM headroom. Pairing `--spec 3 --spec-min-p 0.5` with `STRATA_SPEC_COST=1` lifts decode from `102.7 → 111.9–116.3 tok/s`.
- **Prefill chunk (`--prefill`):** Raising `INFERENIX_PREFILL_QWEN4` from `2048` to `4096` (+64%) and `8192` (**2.0×**) lifts 6.2K prefill from `1,273.9 → 2,537.7 tok/s` and 16K prefill to `3,075.3 tok/s` with no steady-state VRAM penalty. Note upstream cautions `--prefill 8192` can differ slightly in floating-point chunking order on very long prompts.

#### `Swift-Qwen4-35B-A3B` (`GSQ-RCO-IQ3_S`) + DFlash2 & `STRATA_RDNA23=1` on `apc`

Measured on the same standardized Rust / 5.4K `AMBER-7741` / RGBY vision harness (`ctx=163840`, `--kv int8`, `--prefill 8192`, `STRATA_SPEC_COST=1`, CPU vision), reusing the 213 MiB `q4_0-selq4` DFlash2 pack and patched `rdna23_opt.hpp`. All arms passed `AMBER-7741` and RGBY vision.

| Configuration | `VRAM_RESERVE_MIB` | VRAM Slots | Decode (Rust ~2K tok, `tok/s`) | 5.4K Prefill (`tok/s`) | RGBY Vision (wall) | VRAM Used |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Stock `v0.2.29` + `Q4_K` MTP (baseline) | 6144 | 9,948 / 10,240 (99.8% hit) | 129.0 | 2,415.9 | 1.08 s | 20.84 GiB |
| Stock `v0.2.29` + DFlash2 (`spec=5`, `conf=0.5`) | 6144 | 10,182 / 10,240 (100.0% hit) | 150.2 (+16.4%) | 2,422.2 | 1.04 s | 20.65 GiB |
| Patched `RDNA23=1` (`FAST`) + `Q4_K` MTP | 6144 | 9,955 / 10,240 (99.8% hit) | 163.6 (+26.8%) | 2,804.1 (+16.1%) | 1.02 s | 20.22 GiB |
| Patched `RDNA23=1` (`EXACT=1`) + DFlash2 (`spec=5`, `conf=0.5`) | 6144 | 10,182 / 10,240 (100.0% hit) | 168.3 (+30.5%) | 2,433.1 | 1.01 s | 19.96 GiB |
| Patched `RDNA23=1` (`FAST`) + DFlash2 (`spec=5`, `conf=0.5`) | 6144 | 10,182 / 10,240 (100.0% hit) | 180.3 (+39.8%) | **2,855.2** (+18.2%) | 1.01 s | 19.96 GiB |
| **Patched `RDNA23=1` (`FAST`) + DFlash2 (all-resident)** | **4096** | **10,240 / 10,240 (100%)** | **212.9** (+65.0%) | **2,848.4** (+17.9%) | **0.93 s** (244 tok/s) | **20.03 GiB** |

- **All-resident cliff (+32.6 tok/s for +70 MiB VRAM):** With DFlash2 (`409 MiB` VRAM), `Swift IQ3_S` at `vram_reserve=6144` falls just **58 experts short** of fitting all `10,240` experts (`10,182 / 10,240`, `12.15 GiB`), keeping the hybrid CPU/VRAM miss-check path active. Lowering `vram_reserve` (to `4096`, or even `~5632`) allocates the final 58 slots (**+70 MiB**, `12.22 GiB` expert cache, `20.03 GiB` total sysfs VRAM with **~4.0 GiB truly free**), unlocking Strata's all-resident GPU-only decode path and jumping decode from `180.3 → 212.9 tok/s` (**+65.0%** over stock MTP; vision decode hits `244.0 tok/s`).

**Later reproduction attempt on `apc`:** The redownloaded IQ3_S first shard matched the checksum below. Using Strata `v0.2.29`, the same DFlash2 pack, `STRATA_RDNA23=1`, `STRATA_SPEC_COST=1`, `ctx=163840`, `prefill=8192`, int8 KV, `spec=5`, confidence 0.5, and a 4 GiB VRAM reserve, two warm 2,000-token Rust requests at temperature 0 decoded at **156.3 / 157.5 tok/s**. With the historical harness's temperature 0.2 and `reasoning_effort=low`, two more 2,000-token requests decoded at **151.5 / 151.1 tok/s**. Metrics confirmed **10,240 / 10,240 experts resident**, and sysfs showed **20.72–20.73 GiB VRAM used** (~3.26 GiB free). Removing the current runner's `STRATA_NO_ARENA_THP=1` did not recover the old speed: two temperature-0, 2,000-token requests decoded at **148.4 / 144.8 tok/s**. Two earlier runs at 102.5 / 114.2 tok/s overlapped with hashing the 41 GB n-gram shards and are excluded from the warm comparison. The historical **212.9 tok/s remains unreproduced**; a different system/runtime state or an incompletely recorded setting is possible, not established. This retest did not measure quality, prefill, or vision.

## Swift-1.5 Qwen3.8-Flash-Next on `apc` (RX 7900 XTX 24 GiB, HIP)

Measured with `Swift-Qwen3.8-Flash-Next-GSQ-RCO-IQ3_S` (83.74 GB across 2 shards), existing `Q2_0` MTP pack (no re-packing required between `0.1.45` and `v0.2.29`), `ctx=163840`, and CPU-only BF16 vision (`0 VRAM`). Every arm recalled `AMBER-7741` (6,169 tok) and identified the RGBY vision quadrants except Arm 2b (see note below).

| Arm / Engine | Key Settings | Cold / Warm Decode (`tok/s`) | MTP Accept | VRAM Slots (Hit / PCIe) | 6.2K Prefill (`tok/s`) | Sysfs VRAM / RAM Avail |
| --- | --- | ---: | --- | --- | ---: | --- |
| Baseline (`UnbiasedStrata 0.1.45-poly.1`) | `kv=q4_0`, `spec=4`, `ple=mmap`, `res=3072`, `ram_cap=48` | 41.8 / 39.1 | 51.4% / 49.5% | 6,212 (77.5% / +2.8%) | 535.7 | 21.20 GiB / 6.6 GiB |
| Engine only (`Strata v0.2.29` / `0.1.77`) | Matched flags (`kv=q4_0`, `spec=4`, `ple=mmap`, `res=3072`) | 45.4 / 46.0 | 50.6% / 48.8% | — (79.6→81.3% / +0.7%) | 844.6 | 23.36 GiB (over cap) / 6.9 GiB |
| `kv=int8` 32K + `SPEC_COST=1` (over cap) | `kv=int8`, `kv_res=32768`, `SPEC_COST=1`, `ple=direct`, `res=3072`, `ram_cap=44` | 55.2 / 54.2 | 72.4% / 71.6% | 7,622 (79.2→80.3% / +0.7%) | 917.2 | 23.30 GiB / 5.3 GiB (`earlyoom` on vision) |
| **Winner (`Strata v0.2.29`, 21.1 GiB cap)** | **`res=5120`, `kv=k8v4`, `kv_res=20480`, `Q6_PACKED=0`, `SPEC_COST=1`, `spec=4`, `ple=direct`, `conv_cache=512`, `ram_cap=44`** | **54.7 / 53.3** (**+30.9% / +36.3%**) | **68.1% / 73.4%** | **6,922** (+710) (78.1→77.2% / +0.8%) | **821.8** (**+53.4%**) | **21.10 GiB** (2.89 free) / **7.8 GiB** |
| A/B: `STRATA_Q6_PACKED=1` (default) | Same as winner with `Q6_PACKED=1` | 50.0 / 50.2 | 69.4% / 68.3% | 6,666 (77.4→79.1% / +0.7%) | 801.5 | 21.34 GiB / 7.4 GiB |
| A/B: `--spec 5` | Same as winner with `--spec 5` | 49.8 / 49.7 | 64.5% / 67.5% | 6,921 (78.9→79.9% / +0.7%) | 820.4 | 21.13 GiB / 7.2 GiB |
| A/B: `STRATA_SH_STREAM=1` | Same as winner + `SH_STREAM=1` | 46.9 / 49.2 | 74.1% / 71.7% | 6,922 (78.0→79.8% / +0.7%) | 841.5 | 21.08 GiB / 7.8 GiB |
| A/B: `VERIFY_DEVICE_HITS=1 --pcie-frac 0` | Same as winner + `VERIFY_DEVICE_HITS=1`, `pcie_frac=0` | 51.8 / 50.1 | 74.6% / 73.9% | 6,917 (78.3→78.0% / 0%) | 811.6 | 21.10 GiB / 7.8 GiB |
| A/B: `--mtp-q4 all` | `res=5120`, `kv=k8v4`, `kv_res=20480`, `mtp-q4=all`, `SPEC_COST=1` | 45.4 / 47.8 | 63.8% / 61.8% | 6,627 (77.0→78.3% / +1.7%) | 811.7 | 21.10 GiB / 6.1 GiB |

- **Why the winner gains +36.3% warm decode & +53.4% prefill inside lower VRAM and higher free RAM:** `Strata v0.2.29` brings discrete RDNA 3 (`gfx1100`) WMMA/expert defaults and rewritten AVX2 CPU expert kernels; `STRATA_SPEC_COST=1` avoids the `T=5` verify latency cliff (`47 → 58 ms`) and lifts MTP acceptance from ~49% to ~70–73%; `--kv k8v4 --kv-resident 20480` upgrades K attention from `q4_0` to exact INT8 while keeping only 20K cells (~190 MiB) in VRAM; and `STRATA_Q6_PACKED=0` avoids duplicating ~710 MiB of packed Q6_K LM/draft heads, reclaiming +256 VRAM expert slots (`+6–9%` faster decode and `-240 MiB` sysfs VRAM).
- **Memory & `earlyoom` safety:** Pairing `--vram-reserve-mib 5120` (accounting for ROCm's ~2 GiB allocator pool) with `--conversation-cache-mib 512` and `--resident-budget-gib 44` holds real sysfs VRAM at `21.10 GiB` (100 MiB below baseline) and keeps host `MemAvailable` at `7.8–8.1 GiB` (~15%), clear of `earlyoom -m10 -s10` (which killed the unbounded `kv=int8` 32K arm at 9.85% free RAM). `--kv-grow` is CUDA VMM-only and disables itself on HIP.

## Swift-1.5 Qwen3.8-Flash-Next on `armatus` (Quadro P5000 16 GiB, CUDA 12.8)

### Strata `flash_next` `v0.2.29` (`IQ3_S` + `Q2_0` MTP, `ctx=180224`)

Measured on `Swift-Qwen3.8-Flash-Next-GSQ-RCO-IQ3_S` + existing `Q2_0` MTP pack with `STRATA_DENSE_F32=1`, `--ple-io direct`, `--resident-budget-gib 44`, `--conversation-cache-mib 512`, and CPU `strata-vision` (`4` threads, `0 VRAM`). Every arm recalled `AMBER-7741` (6,169 tok) and passed RGBY vision (`3.96–4.38 s`, matching GPU vision's `4.34 s`); GPU thermals stayed at `47–60 °C` (`35–42 W`).

| Arm / Engine | Key Settings | Cold / Warm Decode (`tok/s`) | MTP Accept | VRAM Slots (Hit / PCIe) | 6.2K Prefill (`tok/s`) | VRAM / RAM Avail |
| --- | --- | ---: | --- | --- | ---: | --- |
| Baseline (`UnbiasedStrata 0.1.45-poly.1`) | `kv=q4_0`, `res=2048`, `ram_cap=46`, GPU vision, `ROUTE_TAIL_SKIP=7` (default, lossy) | 19.7 / 19.9 | 48.6% / 50.4% | 3,629 (77.8→77.4% / +8.2%) | **249.2** | 14.3–14.7 GiB / 11.9 GiB |
| `Strata v0.2.29` (`kv_res=20480`, default adapt) | `kv=k8v4`, `kv_res=20480`, `res=1024`, `Q6=0`, `SPEC_COST=1`, `spec=4` | 17.9 / 19.0 | 72.5% / 73.6% | **4,531** (82.9→84.2% / +13.4%) | 233.9 | 15.1–15.5 GiB / 10.7 GiB |
| `Strata v0.2.29` (full VRAM `k8v4`, `SPEC_COST=1`) | `kv=k8v4` (`--kv-grow` declined), `res=1024`, `Q6=0`, `SPEC_COST=1`, `spec=4` | 19.5 / 19.6 | 77.4% / 82.6% | 3,674 (74.2→75.1% / +20.4%) | 234.3 | 15.1–15.5 GiB / 11.3 GiB |
| `Strata v0.2.29` (full VRAM `k8v4`, `SPEC_COST=0`) | Same as above with `STRATA_SPEC_COST=0` | 16.9 / 17.4 | 50.1% / 52.0% | 3,674 (75.2→76.7% / +18.7%) | 234.7 | 15.1–15.5 GiB / 11.4 GiB |
| **Winner (`Strata v0.2.29`, exact)** | **`kv=k8v4`, `kv_res=20480`, `res=1024`, `Q6=0`, `SPEC_COST=1`, `ADAPT_MID=0`, `spec=4`** | **20.5 / 20.8** | **82.5% / 81.0%** | **4,531** (+902) (76.2→78.5% / +17.9%) | 233.1 | 15.1–15.5 GiB / 11.0 GiB |
| A/B: `--spec 3 --spec-min-p 0.5` | Same as winner with `spec=3`, `spec-min-p=0.5` | 20.1 / 19.5 | 81.7% / 78.1% | 4,531 (79.8→80.5% / +18.0%) | 232.9 | 15.1–15.5 GiB / 11.0 GiB |

- **Exactness vs `UnbiasedStrata 0.1.45-poly.1`:** `UnbiasedStrata` silently enabled `STRATA_ROUTE_TAIL_SKIP=7` on CUDA (skipping `176,808` missed experts across the 4 probes—upstream `docs/NVFP4.md` measures `KLD 0.118`, larger than dropping a full quant tier, which is why Strata disabled it by default in `0.1.63+`). The `v0.2.29` winner beats `UnbiasedStrata` (`20.5–20.8` vs `19.7–19.9 tok/s`) while computing **100% of routed experts**, upgrading KV from `q4_0` to `k8v4`, adding `+902` VRAM expert slots, and moving vision to CPU (`0 VRAM`, `4.38 s` vs `4.34 s` GPU).
- **Two key Pascal + PCIe 3.0 x16 levers:**
  - `STRATA_SPEC_COST=1` lifts decode **+12.6% to +15.4%** (`16.9/17.4 → 19.5/19.6 tok/s`) by cutting wasted routed experts on rejected drafts (`756 → 533` routed/tok).
  - `STRATA_ADAPT_MID=0` lifts the `4,531`-slot (`18.4%` coverage) arm **+9.5% to +14.5%** (`17.9/19.0 → 20.5/20.8 tok/s`): Strata's `#4870` mid-coverage heuristic (`every 2, 192 swaps` above 15% coverage) is off on HIP but on for CUDA, and tripled VRAM↔RAM swap churn (`26.7k` vs `12.8k`) over PCIe 3.0 x16.
- **`--kv-grow`:** Mutually exclusive with `--resident-experts` in `v0.2.29` (`generate.cpp`), so it falls back to full VRAM KV.

### Prior UnbiasedStrata `0.1.45-poly.1` Quant Comparison (`STRATA_DENSE_F32=1`, `kv=q4_0`)

- **Initial validation (`ctx=32768`, `IQ3_XXS` + Q2_0 MTP):** 51.8 s cold load, 14.7 GiB VRAM, 41 GiB RAM (0 SSD spills); 74-tok prompt → **25.5 tok/s** decode (71% MTP); 3,718-tok prompt → **229.7 tok/s** prefill, **20.7 tok/s** decode.

| Quant (`ctx=180224`) | MTP | Decode (`tok/s`) | 70-tok Prompt (`tok/s`) | Drafts Accepted | VRAM Slots (Hit + PCIe) | Resident RAM (Avail) | Temp / Power |
| --- | --- | ---: | ---: | --- | --- | --- | --- |
| **`IQ3_XXS`** | **On** | **19.8** (947 tok) | 52.9 | 556/1,188 + 97/120 suffix | 4,500 (85.2% + 9.1%) | 36.0 GiB (19 GiB) | 62 °C / 38 W |
| `IQ3_XXS` | Off | 17.5 (649 tok) | 51.9 | 102/174 suffix | 5,178 (86.6% + 7.3%) | 34.9 GiB (20 GiB) | 62 °C / 38 W |
| `IQ3_S` | **On** | **16.4** (978 tok) | 32.1 | 575/1,214 + 137/173 suffix | 3,629 (80.9% + 12.3%) | 43.3 GiB (12 GiB) | 55 °C / 33 W |
| `IQ3_S` | Off | 10.4 (956 tok) | 32.8 | 127/221 suffix | 4,224 (81.9% + 7.0%) | 42.2 GiB (13 GiB) | 60 °C / 35 W |

The 824 MiB `Q2_0` MTP pack costs few VRAM slots while amortizing heavier PCIe misses (+13% on `IQ3_XXS`, +58% on `IQ3_S`).


## Qwen-Image-2.1-Turbo (Strata / `sd-cli`)

Measured through `qwen4` (`Strata v0.2.29`, `gpu_policy = auto`, `reload = lazy`, `--diffusion-fa --offload-to-cpu`) and direct `sd-cli` (`2988060`) with `unsloth/Qwen-Image-2.1-FP8` `qwen_image_2.1_vae_bf16.safetensors` (644 MiB), `8` Turbo steps (`euler`, `cfg = 1.0`, Turbo sigmas), `seed = 42`, and prompt `"A small brass owl figurine sitting next to a glowing amber glass lantern on a dark wooden bookshelf, warm studio lighting"` (except the proxy `apc` run, which used a teacup prompt and `seed = 123`). `apc` ran `AtomicChat` `AD-Q6_K` denoiser (`6.25 GiB`) + `Uncensored-AD-Q6_K` text encoder (`6.98 GiB`); `armatus` ran `AD-Q4_K` (`3.91 GiB`) + `Uncensored-AD-Q4_K` (`4.92 GiB`).

| Host | Quant (Backend) | Size & Mode | Total (`s`) | Text / Sample / VAE (`s`) | Peak VRAM / Min Free RAM | Temp / Power |
| --- | --- | --- | ---: | --- | --- | --- |
| `apc` | `AD-Q6_K` (HIP) | `1024×1024`, cold (`unload` Qwen4) | 55.83 (56.80 wall) | 6.73 / 45.37 / 1.83 | 21.5 GiB (pre-unload) / 33.3 GiB | — |
| **`apc`** | **`AD-Q6_K` (HIP)** | **`1024×1024`, warm (`keep`)** | **22.43** (22.63 wall) | **2.35 / 15.51 / 3.08** | **12.1 GiB** (~9.8 GiB delta) / 33.5 GiB | 66 °C (88 °C junc) / 445 W |
| `apc` | `AD-Q6_K` (HIP) | `1024×1024`, warm via proxy (`apc/...`) | 27.22 (27.83 wall) | 4.20 / 19.25 / 2.27 | 12.0 GiB / 33.5 GiB | — |
| `apc` | `AD-Q6_K` (HIP) | `512×512`, `unload` Qwen4 | **11.22** (12.31 wall) | 3.75 / 5.34 / 0.87 | 21.5 GiB (pre-unload) / 33.6 GiB | 61 °C (81 °C junc) / 423 W |
| `armatus` | `AD-Q4_K` (CUDA `sm_61`) | `512×512`, warm via proxy (default) | **37.63** (38.54 proxy) | 2.42 / 28.80 / 4.05 | — | — |
| `armatus` | `AD-Q4_K` (CUDA `sm_61`) | `1024×1024`, untiled (`unload` Qwen4) | **OOM** (154.3 s) | Failed in `wan_vae` `cuMemCreate` | >16 GiB / 41.8 GiB | 52 °C / 127 W |
| `armatus` | `AD-Q4_K` (CUDA `sm_61`) | `1024×1024`, Strata `qwen4` (`unload`, `--vae-tiling`) | **162.7** (164.62 wall) | — | **5.2 GiB** (`5,336 MiB`) / 41.6 GiB | 52 °C / 120 W |
| `armatus` | `AD-Q4_K` (CUDA `sm_61`) | `1024×1024`, via proxy (default, `unload`, `--vae-tiling`) | **163.1** (165.97 proxy) | — | — | — |
| **`armatus`** | **`AD-Q4_K` (CUDA `sm_61`)** | **`1024×1024`, Strata `qwen4` (`shrink`, `--vae-tiling`)** | **163.5** (164.67 wall) | — | **14.8 GiB** (`15,164 MiB` shared) / 31.9 GiB | 54 °C / 78 W |
| `armatus` | `AD-Q4_K` (CUDA `sm_61`) | `1024×1024`, Strata `qwen38` (`unload`, `--vae-tiling`) | **166.7** (173.01 wall) | — | **5.2 GiB** (`5,336 MiB`) / 49.9 GiB (11.5 GiB pre-unload) | 54 °C / 82 W |
| `armatus` | `AD-Q4_K` (CUDA `sm_61`) | `1024×1024`, direct `sd-cli --vae-tiling` (offload) | 160.82 (163.28 wall) | 2.44 / 136.68 / 21.67 | 5.2 GiB (`5,336 MiB`) / 50.0 GiB | 56 °C / 81 W |
| `armatus` | `AD-Q4_K` (CUDA `sm_61`) | `1024×1024`, direct `sd-cli --vae-tiling` (no offload) | 157.65 (159.06 wall) | 1.18 / 134.85 / 21.60 | 10.1 GiB (`10,316 MiB`) / 58.5 GiB | 55 °C / 82 W |
| **`armatus`** | **`AD-Q4_K` (CUDA `sm_61`)** | **`1024×1024`, direct `sd-cli --vae-tiling --mmap` (offload, warm)** | **157.52** (159.07 wall) | **1.12 / 134.51 / 21.85** | **5.2 GiB** (`5,320 MiB`) / **58.4 GiB** | — |
| `armatus` | `AD-Q4_K` (CUDA `sm_61`) | `1024×1024`, direct `sd-cli --vae-tiling --mmap` (offload, cold) | 163.08 (164.84 wall) | 3.49 / 137.11 / 22.45 | 5.2 GiB (`5,320 MiB`) / 58.4 GiB | — |

- **GPU handoff, `shrink` (`--vram-elastic`), & lazy reload:** With `gpu_policy = auto`, both hosts unload `Swift-Qwen4` cleanly before spawning `sd-cli` (saving an active conversation session when present) and lazily reload on the next chat request (`20.5 s` end-to-end on `apc`, `11.07 s` on `armatus`). On `armatus` (CUDA), `INFERENIX_IMAGE_GPU_POLICY=shrink` (`--vram-elastic`) shrinks `Swift-Qwen4`'s VRAM expert cache from `15,164 MiB` to `6,440 MiB` (`9,826 MiB` free), runs `sd-cli` (`5.2 GiB` peak with offload + tiling) in `163.5 s` without OOM, restores VRAM automatically, and serves the next chat turn in **`2.33 s`** (`36.8 tok/s`, `96.1%` expert cache hit) — eliminating the `11.07 s` lazy reload penalty while preserving conversation state.
- **16 GiB CUDA `wan_vae` OOM at `1024×1024`:** On `armatus` (Quadro P5000 16 GiB, `sm_61`), untiled `1024×1024` `wan_vae` decode fails with `CUDA error: out of memory` in `cuMemCreate` (`ggml-cuda.cu:591`), even with `--offload-to-cpu` and `--fa`. Enabling `INFERENIX_IMAGE_VAE_TILING=1` (`--vae-tiling --vae-tile-overlap 0.25`, default `256×256` tiles, `486 MiB` VAE compute buffer) holds peak VRAM at `5.2 GiB` and decodes `1024×1024` cleanly in `21.7 s` with no visible tile seams, validated end-to-end through both `inferenix-qwen4.service` and `inferenix-qwen38.service`. On 1-step probes, `--vae-tile-size 512` was slower (`32.0 s`, `1,944 MiB` VAE buffer) and untiled `--vae-conv-direct` avoided OOM (`~4.5 GiB` VRAM) but exceeded `40 s` in VAE decode.
- **Offload & `--mmap` on `armatus` (CUDA):** Dropping `--offload-to-cpu` (`INFERENIX_IMAGE_OFFLOAD=0`) with VAE tiling fits cleanly in 16 GiB (`10.1 GiB` peak VRAM) but only shaves `3.1 s` (`157.65 s` vs `160.82 s`) because Pascal `sm_61` is compute-bound during sampling. By contrast, `--mmap` with `--offload-to-cpu` matches no-offload wall time (`159.07 s` warm, `164.84 s` cold) at half the VRAM (`5.2 GiB`) and avoids `~8.6 GiB` of anonymous RAM allocation: on 1-step cold-cache probes (`POSIX_FADV_DONTNEED`), `--mmap` cut tensor load from `4.81 s` to `1.80 s` (`48.11 s` vs `49.74 s` wall) and under `qwen38`-equivalent RAM pressure (`~11 GiB` `MemAvailable`), `--mmap` held `MemAvailable` at `10.41 GiB` (`-1.06 GiB`, `48.70 s` wall) vs `1.91 GiB` (`-9.17 GiB`, `51.45 s` wall) without `--mmap`.
- **Output quality & latency gap:** Visual inspection of `512×512`, `1024×1024`, and `1536×1024` outputs on `apc` (`AD-Q6_K` and `AD-Q4_K`) and `armatus` (`AD-Q4_K`, including tiled `1024×1024`) showed crisp detail and no artifacts or tile boundaries. At warm `1024×1024`, `apc` (`AD-Q6_K`) is **7.2× faster** overall (`22.4 s` vs `160.8 s` on `armatus` `AD-Q4_K`), and **3.4× faster** at `512×512` (`11.2 s` vs `37.6 s`).

### Direct `sd-cli` Tuning Sweep on `apc` (RX 7900 XTX 24 GiB, HIP)

Warm-cache `sd-cli` (`2988060`) runs using the same brass-owl prompt, `8` Turbo steps, and `seed = 42`. Baseline flags: `--diffusion-fa --offload-to-cpu` (`qwen_image_2_1_prefix_cache` defaults on).

| Quant | Size & Flags | `generate_image` / Wall (`s`) | Text / Sample / VAE (`s`) | `wan_vae` Buf (`MiB`) | Peak VRAM / Min Free RAM | Temp / Power |
| --- | --- | ---: | --- | ---: | --- | --- |
| **`AD-Q6_K`** | **`1024×1024`, baseline (`--diffusion-fa --offload-to-cpu`)** | **19.66** / 20.99 | **2.35 / 15.47 / 1.83** | 7,777 | **11.9 GiB** / 34.3 GiB | 66 °C (89 °C junc) / 448 W |
| `AD-Q6_K` | `1024×1024`, `--mmap` + baseline | **18.83** / 20.52 | 1.95 / 15.04 / 1.83 | 7,777 | 11.1 GiB / — | — |
| `AD-Q6_K` | `1024×1024`, no offload (`--diffusion-fa`) | 18.01 / 19.34 | 1.49 / 14.66 / 1.85 | 7,777 | **23.7 GiB** (280 MiB left) / 46.4 GiB | 68 °C (90 °C junc) / 433 W |
| `AD-Q6_K` | `1024×1024`, `--fa --offload-to-cpu` | 22.62 / 23.97 | 2.23 / 16.96 / 3.41 | 7,777 | 11.1 GiB / 34.0 GiB | 65 °C (87 °C junc) / 469 W |
| `AD-Q6_K` | `1024×1024`, `--vae-tiling` (`256×256`, `0.25` overlap) | 21.34 / 22.70 | 2.35 / 15.48 / 3.49 | **486** | **9.5 GiB** / 33.9 GiB | 65 °C (87 °C junc) / 448 W |
| `AD-Q6_K` | `1024×1024`, `--vae-tiling --vae-tile-size 512` (`0.25`) | 21.70 / 23.06 | 2.35 / 15.64 / 3.69 | 1,944 | 9.5 GiB / 34.0 GiB | 65 °C (88 °C junc) / 437 W |
| `AD-Q6_K` | `1024×1024`, `--vae-conv-direct` | 21.44 / 22.78 | 2.34 / 16.37 / 2.71 | 3,745 | 9.4 GiB / — | — |
| `AD-Q4_K` | `1024×1024`, baseline (`--diffusion-fa --offload-to-cpu`) | 20.75 / 22.07 | 3.11 / 15.75 / 1.87 | 7,777 | 11.0 GiB / 38.1 GiB | 65 °C (89 °C junc) / 403 W |
| `AD-Q4_K` | `1024×1024`, no offload (`--diffusion-fa`) | 16.86 / 18.16 | 1.07 / 14.02 / 1.76 | 7,777 | 19.4 GiB / 46.6 GiB | 65 °C (90 °C junc) / 381 W |
| `AD-Q6_K` | `1536×1024`, baseline (untiled) | 35.81 / 37.46 | 2.35 / 30.27 / 3.17 | 11,666 | 15.5 GiB / 34.1 GiB | 64 °C (90 °C junc) / 477 W |
| `AD-Q6_K` | `1536×1024`, `--vae-tiling --vae-tile-size 512` (`0.25`) | 34.35 / 35.88 | 2.35 / 27.08 / 4.90 | 1,944 | 10.1 GiB / 34.2 GiB | 66 °C (90 °C junc) / 524 W |

- **Defaults validated:** Keep `--diffusion-fa` (full `--fa` slows both sampling and VAE decode, `19.66 → 22.62 s`), keep `--offload-to-cpu` on 24 GiB (`AD-Q6_K` without offload spikes to `23.7 GiB` peak VRAM—within 280 MiB of OOM—for only `1.65 s` gain), keep `AD-Q6_K` on `apc` (matches or beats `AD-Q4_K` with offload, `19.66 s` vs `20.75 s`), and keep default `256×256` tile size when `INFERENIX_IMAGE_VAE_TILING=1` is enabled (faster and 4× smaller VAE buffer than `512×512` on both HIP and CUDA). `--diffusion-conv-direct` was a no-op (`20.08 s`), and disabling `qwen_image_2_1_prefix_cache` regressed sampling (`15.47 → 15.89 s`). `--mmap` shaved `0.47 s` wall on warm HIP page cache (`0.20 s` vs `0.61 s` per tensor load), cut CUDA cold/warm load times, and saved `~8.1 GiB` of `MemAvailable` under RAM pressure, so `INFERENIX_IMAGE_MMAP=1` (`--mmap`) is now enabled by default.

<details>
<summary>Model Sources & Verified SHA-256 Checksums</summary>

- **Qwen4-35B-A3B** (`unsloth/Qwen4-35B-A3B-GGUF` @ `85a51187d937d87d799be9a10fa30732ee31432c`):
  - `UD-IQ4_XS-00001-of-00002.gguf` (20,516,282,464 B): `513d029c8c267ee07c9d6742dd9958629bb73d4046604524ce3a6734b813120c`
  - `UD-IQ4_XS-00002-of-00002.gguf` (11,520,258,240 B): `419b93856e79a6f2338160d98d3b6b75042c57786af92c3010405b7b808dc4b4`
  - `UD-Q6_K_XL-00001-of-00002.gguf` (30,450,999,392 B): `078773c03d4bbedf5461189204de507bb064c3b6e4cfab6b5b3a24a6d53e7b8d`
  - `UD-Q6_K_XL-00002-of-00002.gguf` (21,760,487,616 B): `537fac733dd303202d4d13e517fd27eb0726b4e6452a45ae6540fa5db067ba0e`
  - `MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf` (2,006,805,984 B): `397b01d27efe1fc0f3f53bafb33f9d4f065cb1c22d7e4b5d042823e03b571f89`
  - `mmproj-BF16.gguf` (902,822,144 B): `db3ccef727493272bd338ca87a3e186caaf5fe442118de1c561f7e07ac15a70e`
  - **DFlash2** (`RadixArk/Qwen4-35B-A3B-Dflash2` @ `e2d573467f835d61d460885e34eb2b0fdd52f187`, packed `--q4_0 --q4_0-selector`, 213 MiB): `5998c27230a728413d0011a3f9522ea9f856b1ccd8d7f078c4a3335b62ff008b`
- **Swift-Qwen4-35B-A3B** (`ukisai/Swift-Qwen4-35B-A3B-GSQ-RCO-GGUF` @ `a8525bde2c99870b6a82ea348268cd88faad8403`, PLE from `ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF` @ `5ad37d0645bfce69cab202c1077fad1243e25bed`):
  - `Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_S-00001-of-00002.gguf` (16,613,949,664 B): `b1e11fac9c155611f1815ef5e7c1e5fc375a7864184326e544e711fa6b310de3`
  - `mmproj-Qwen4-35B-A3B-BF16.gguf` (902,822,048 B): `93d26db1c905ea7fe0635cd85ff7622c477b94dc5d6fbe3f9926a14ad123d69a`
  - `ngram/Qwen4-35B-A3B-ngram-BF16.gguf` (40,960,917,696 B): `7acac59cc1bc60d702b85cb99bee81f9912a011b91e6051f836af5d45f70ad49`
- **Swift-1.5 Qwen3.8-Flash-Next** (`ukisai/Swift-1.5-Qwen3.8-Flash-Next-GSQ-RCO-GGUF` @ `8bfdd064e2e6ef207e4dea58a56a57a9f9f7e2ff`; MTP from `robertkarl/UnbiasedStrataPacks` @ `cb35f7b7`):
  - `IQ3_XXS` shards: `3bddaa667c750f63baca766df9433e1afd35a139f401c5ca5e7ff560ceff3d23` / `b0b15f782af71eb471909d2f3313b2927c324962f86c084325c247cd411a0160`
  - `IQ3_S` shards: `46cb3996cd1a17fe8bc5ae1f9bb16869480de5a03f17f868d6047a20a46edd3b` / `70ce6fb48a94fe34bd7e9a53a526be68066c64b5a5077cdc82fb31350b66b608`
  - `mmproj-Swift-Qwen3.8-Flash-Next-BF16.gguf`: `cd1140f4abba943ce8d9fa92fed8407e389954d26907efde7b72153c75bd8a60`

</details>

## Not Tested

- `apc` GPU temperature/power telemetry for the `v0.2.29` Swift runs, and `--prefill 8192` on `armatus`.
- `STRATA_DENSE_F32=0`, `STRATA_Q6_PACKED=1`, and optional lossy `STRATA_ROUTE_TAIL_SKIP=7` for `strata-flash` `v0.2.29` on `armatus`.
- Deep context fill (64K–180K actual prompt tokens) latency and needle recall, and multi-turn `qwen38` decode past the 20K VRAM-resident KV window.
- Broad quality comparisons between `Swift IQ3_S`, `UD-IQ4_XS`, and `UD-Q6_K_XL` beyond the Rust, 6K/16K needle, and vision probes.
- Long-context (>5.4K) prefill/decode stability under `STRATA_RDNA23=1` (`FAST` or `EXACT`) on `apc` and under DFlash2 on `armatus`, plus `INFERENIX_IMAGE_GPU_POLICY_QWEN4=shrink` handoff and non-`0.5` `draft_conf` values with DFlash2 on `armatus` (`sm_61`).
- Qwen-Image-2.1-Turbo `Q8_0` / Unsloth denoiser quants, `n > 1` batching, and `background = "transparent"`.
