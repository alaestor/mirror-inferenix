# Benchmarks

Validated inference measurements on local hosts, recorded on **2026-12-04**. Each
section lists the exact hardware, engine pins, model sources, SHA-256 checksums,
and launch parameters used to choose runner defaults.

## Hosts

| Host | CPU | System RAM | GPU | PCIe Link | OS Kernel | GPU Stack |
| --- | --- | --- | --- | --- | --- | --- |
| `apc` | AMD Ryzen 7 5800X3D (8C/16T) | 62 GiB (18 GiB swap) | AMD Radeon RX 7900 XTX 24 GiB (`gfx1100`, PCI `1002:744c`, desktop ~2.2–2.4 GiB VRAM) | PCIe 4.0 x16 (16.0 GT/s) | Linux 7.3.7 | ROCm 7.2.3 (HIP) |
| `armatus` | Intel Core i7-7820HQ (4C/8T) | 62 GiB (0 swap) | NVIDIA Quadro P5000 16 GiB (`sm_61`, headless / ~10 MiB idle VRAM) | PCIe 3.0 x16 (Gen1 idle) | Linux 6.18.66 | NVIDIA driver 580.196.07, CUDA 12.8.93 |

## Engine Pins

| Engine | Repository & Commit | Build Flags / Notes |
| --- | --- | --- |
| Strata `v0.2.26` (`q4_lite` + `strata-vision`) | `Niko1221/Strata` @ `119f81f2eff98c9a4516fe563c90cb51ff9fd9f3` ([`pkgs/strata/q4lite-source.json`](../pkgs/strata/q4lite-source.json)) | `apc`: HIP `gfx1100`, `STRATA_Q6K_EXPERTS=ON`. `armatus`: CUDA 12.8 `sm_61`, `STRATA_EXPERIMENTAL_SM60=ON`, `STRATA_Q6K_EXPERTS=ON`, AVX2-safe (`-march=x86-64-v3`). `strata-vision` built CPU-only (`-DGGML_CUDA=OFF -DGGML_HIP=OFF`). |
| Niko Strata `0.1.67` (`strata-inkling`) | `Niko1221/Strata` @ `d46f5f268f8ed797e83a5c63a69bffbd7a581cf6` ([`pkgs/strata/source.json`](../pkgs/strata/source.json)) | `apc`: HIP `gfx1100`, served through the UnbiasedStrata `0.1.45-poly.1` HTTP frontend. |
| `maya-ik2` PR #25 (experimental) | [`alesha-pro/maya-inkling-mini` PR #25](https://github.com/alesha-pro/maya-inkling-mini/pull/25) @ `4c55368e55dde4cbc8ae2da167a1f92466b8baed` + `ggml-org/llama.cpp` @ `3cf03257f219afbe7334045ff7c6a06ac68c627d` | `apc`: HIP `gfx1100`, `STRATA_HIP_IK2_SPIKE=ON`, `STRATA_NATIVE_EXPERTS=ON`, `STRATA_PREFILL_MMQ=ON`, plus `inkling2_loop` GGUF schema & `row_w` patch backported from `main` [`262540e4`](https://github.com/alesha-pro/maya-inkling-mini/commit/262540e42ddc3523ee8b0e1cb94fa3cd9d879210). Served through Maya's `serve/server.py`. |
| UnbiasedStrata `0.1.45-poly.1` | `robertkarl/UnbiasedStrata` @ `9f75192287c2abf88c77da3b4b6f54ccee01db83` + `robertkarl/llama.cpp` @ `db1f382bb25f9cc481893105dbead09c86a52f01` ([`pkgs/strata-unbiased/sources.json`](../pkgs/strata-unbiased/sources.json)) | `armatus`: CUDA 12.8 `sm_61`, `experimentalSm60 = true`, `STRATA_DENSE_F32=1`. |
| Upstream `llama.cpp` (comparison only) | `ggml-org/llama.cpp` @ `66f43d51f11f5e5300e3195a4e96add8fd359e2e` | `armatus`: CUDA 12.8 `sm_61`, `GGML_NATIVE=OFF`, `GGML_AVX2=ON`, `GGML_FMA=ON`, `GGML_F16C=ON`. |

## Model Sources and Checksums

### Qwen4-35B-A3B (`unsloth/Qwen4-35B-A3B-GGUF`)

Source: `https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF` at revision `85a51187d937d87d799be9a10fa30732ee31432c`.
All local SHA-256 digests were verified on disk and match HuggingFace LFS digests.

| File | Bytes | SHA-256 |
| --- | ---: | --- |
| `UD-IQ4_XS/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf` | 20,516,282,464 | `513d029c8c267ee07c9d6742dd9958629bb73d4046604524ce3a6734b813120c` |
| `UD-IQ4_XS/Qwen4-35B-A3B-UD-IQ4_XS-00002-of-00002.gguf` | 11,520,258,240 | `419b93856e79a6f2338160d98d3b6b75042c57786af92c3010405b7b808dc4b4` |
| `UD-Q6_K_XL/Qwen4-35B-A3B-UD-Q6_K_XL-00001-of-00002.gguf` | 30,450,999,392 | `078773c03d4bbedf5461189204de507bb064c3b6e4cfab6b5b3a24a6d53e7b8d` |
| `UD-Q6_K_XL/Qwen4-35B-A3B-UD-Q6_K_XL-00002-of-00002.gguf` | 21,760,487,616 | `537fac733dd303202d4d13e517fd27eb0726b4e6452a45ae6540fa5db067ba0e` |
| `MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf` | 2,006,805,984 | `397b01d27efe1fc0f3f53bafb33f9d4f065cb1c22d7e4b5d042823e03b571f89` |
| `mmproj-BF16.gguf` | 902,822,144 | `db3ccef727493272bd338ca87a3e186caaf5fe442118de1c561f7e07ac15a70e` |

### Swift-1.5 Qwen3.8-Flash-Next (`ukisai/Swift-1.5-Qwen3.8-Flash-Next-GSQ-RCO-GGUF`)

Source: `https://huggingface.co/ukisai/Swift-1.5-Qwen3.8-Flash-Next-GSQ-RCO-GGUF` at revision `8bfdd064e2e6ef207e4dea58a56a57a9f9f7e2ff`.
Local file byte lengths on `armatus` match HuggingFace LFS metadata below.

| File | Bytes | HuggingFace LFS SHA-256 |
| --- | ---: | --- |
| `Swift-Qwen3.8-Flash-Next-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf` | 39,785,790,560 | `3bddaa667c750f63baca766df9433e1afd35a139f401c5ca5e7ff560ceff3d23` |
| `Swift-Qwen3.8-Flash-Next-GSQ-RCO-IQ3_XXS-00002-of-00002.gguf` | 36,180,282,560 | `b0b15f782af71eb471909d2f3313b2927c324962f86c084325c247cd411a0160` |
| `Swift-Qwen3.8-Flash-Next-GSQ-RCO-IQ3_S-00001-of-00002.gguf` | 44,900,816,736 | `46cb3996cd1a17fe8bc5ae1f9bb16869480de5a03f17f868d6047a20a46edd3b` |
| `Swift-Qwen3.8-Flash-Next-GSQ-RCO-IQ3_S-00002-of-00002.gguf` | 38,842,920,384 | `70ce6fb48a94fe34bd7e9a53a526be68066c64b5a5077cdc82fb31350b66b608` |
| `mmproj-Swift-Qwen3.8-Flash-Next-BF16.gguf` | 907,543,520 | `cd1140f4abba943ce8d9fa92fed8407e389954d26907efde7b72153c75bd8a60` |

Qwen3.8 Q2_0 MTP draft pack: `https://huggingface.co/robertkarl/UnbiasedStrataPacks` at revision `cb35f7b721ce2ec4825463cde341209feab15370` (`mtp/qwen3.8-flash-next-q2_0/dense.bin` SHA-256 `c724dc0b0822ada5d2977bf5bde821605feabaa64ea2e0045b67ca656329070a`, `experts.bin` SHA-256 `09398406be61f1f54c93861f449e48b8df0bfccbc9ec9b2b7636775a6ea9244f`).

### Inkling-2-Mini (`unsloth/Inkling-2-Mini-GGUF`, `ukisai/Swift-Inkling-2-Mini-GGUF`, `thinkingmachines/Inkling-2-Mini`)

All Unsloth and Thinking Machines SHA-256 digests were verified locally on `apc` and match HuggingFace LFS digests. Swift GGUFs were benchmarked from local copies matching HuggingFace LFS metadata below.

- **Unsloth GGUFs:** `https://huggingface.co/unsloth/Inkling-2-Mini-GGUF` at revision `8078d149286eec7193795413b9e0643da6d11fa1`
- **Swift GGUFs:** `https://huggingface.co/ukisai/Swift-Inkling-2-Mini-GGUF` at revision `9200a6d7c23bbc6f9c4438788855b07ec7a645eb`
- **Official BF16 DSpark drafter:** `https://huggingface.co/thinkingmachines/Inkling-2-Mini` at revision `fcd43a4241eb71e9f56f5f4d4bb125438cc613d9`

| File | Bytes | SHA-256 | Expert Quant Layout / Notes |
| --- | ---: | --- | --- |
| `Inkling-2-Mini-UD-Q4_K_M.gguf` | 16,610,544,608 | `78fcedcf93c5d1bfe83e225513b71392bb52259be0eaa5f8899c856a2e5834ae` | `inkling2_loop`: 40 `NVFP4`, 4 `Q8_0` (`down`), 4 `Q5_K` (`gate_up`) |
| `Inkling-2-Mini-UD-Q4_K_XL.gguf` | 17,629,760,736 | `e64276656f072e9b2197a61723667cbdb71da66a716ffd966e572c21088f3cd3` | `inkling2_loop`: 40 `NVFP4`, 8 `Q8_0` (pure `NVFP4`+`Q8_0`) |
| `dspark-Inkling-2-Mini-Q8_0.gguf` | 503,889,952 | `3da00cf7c31bbe5662b3c0d373ecf782d74d32ef43990acc158ce60c2add72e0` | `dflash` GGUF ([`llama.cpp` PR #32218](https://github.com/ggml-org/llama.cpp/pull/32218)); unsupported by Strata `0.1.67` and `maya-ik2` PR #25 |
| `Swift-Inkling-2-Mini-Q4_1.gguf` | 16,587,036,096 | `5c061eb5c95f4f3bd5227b8cf4074f3bfe5f819c116c16c96fb9c107b558582c` | `inkling2_loop`: 48 `Q4_1` (Strata `0.1.67` only; not decoded by `maya-ik2` PR #25) |
| `Swift-Inkling-2-Mini-Q4_K_M.gguf` | 18,658,095,936 | `6b426776d230df8dadde11c8f241a1351f31520b43746e34aff8a0a3a2c74e0d` | `inkling2_loop`: 12 `Q8_0`, 1 `Q6_K`, 4 `Q5_K`, 12 `Q5_0`, 19 `Q4_K` (Strata `0.1.67` only) |
| `mtp.safetensors` (`Inkling-2-Mini-mtp.safetensors`) | 635,801,416 | `7c3b651317f01f73bcf4e1dceba66ef8b7e1a1eac6bc171e882e690a4b10a1d2` | Thinking Machines BF16 DSpark drafter (used by `maya-ik2` `--draft`) |

## Methodology

- **Decode workload:** `"Write an efficient producer-consumer example in Rust, with a two-paragraph explainer."` at `temperature = 0.2`. For Qwen4: `max_tokens = 2000`, `chat_template_kwargs = {"reasoning_effort": "low"}` (40 prompt tokens across both Strata and `llama.cpp`). For Qwen3.8 180K sweep: `max_tokens = 1500` (70 prompt tokens). For Inkling-2-Mini: `max_tokens = 2000` (33 prompt tokens across both Strata `0.1.67` and `maya-ik2` PR #25).
- **4K prefill + needle workload:** Repeated-prose prompt embedding needle `AMBER-7741`, `enable_thinking = false`, `temperature = 0.0`, `max_tokens = 32` (4,444 prompt tokens / 8 completion tokens on Qwen4; 5,094 prompt tokens / 7 completion tokens on Inkling-2-Mini).
- **Vision probe (Qwen4):** 128×128 four-quadrant RGBY PNG sent via OpenAI `image_url` data URI through CPU `strata-vision` (`mmproj-BF16.gguf`, 0 VRAM), expecting `Red, Green, Blue, Yellow`.
- Unless labeled `(wall)`, `tok/s` figures below are the engine-reported `timings.predicted_per_second` (decode) and `timings.prompt_per_second` (prefill).

## Qwen4-35B-A3B on `apc` (RX 7900 XTX 24 GiB, HIP)

Engine: Strata `v0.2.26` `q4_lite` via [`nix/runners/qwen4/qwen4-serve.sh`](../nix/runners/qwen4/qwen4-serve.sh) with `--kv int8`, `--ple-io direct`, `--spec 4`, `--resident-budget-gib 44`, and CPU `strata-vision` enabled (`images: true`). Desktop baseline before launch was `2.2–2.4 GiB` VRAM and `9.0–9.6 GiB` RAM.

| Quant | MTP | Context | `VRAM_RESERVE_MIB` | VRAM Used / Free | RAM Used (Avail) | Decode (`tok/s`) | 4K Prefill (`tok/s`) | Expert Hit (Decode) | Drafts Accepted |
| --- | --- | ---: | ---: | --- | --- | ---: | ---: | ---: | --- |
| `UD-IQ4_XS` | On | 180,224 | 4096 | 22.78 / 1.20 GiB | 18 GiB (43 GiB) | **102.2** (2000 tok / 19.57 s) | 1,570.8 (2.83 s) | 97.4% | 1,219 / 2,343 (52.0%) |
| `UD-IQ4_XS` | On | **163,840** | **6144** | **20.81 / 3.17 GiB** | 21 GiB (41 GiB) | **95.1** (2000 tok / 20.83 s) | 1,527.8 (2.91 s) | 95.9% | 1,231 / 2,384 (51.6%) |
| `UD-IQ4_XS` | On | **163,840** | **5120** | 21.82 / 2.16 GiB | 20 GiB (42 GiB) | **93.6** (1543 tok / 16.49 s, `stop`) | 1,535.5 (2.89 s) | 96.5% | 913 / 1,902 (48.0%) |
| `UD-IQ4_XS` | Off | 180,224 | 3072 | 23.67 / 0.31 GiB | 16 GiB (46 GiB) | 88.4 (2000 tok / 22.42 s) | **1,606.5** (2.77 s) | **99.3%** | 519 / 1,005 suffix (51.6%) |
| `UD-Q6_K_XL` | Off | 180,224 | 4096 | 22.82 / 1.16 GiB | 26 GiB (36 GiB) | **64.4** (2000 tok / 30.77 s) | 1,442.9 (3.08 s) | 93.1% | 464 / 745 suffix (62.3%) |
| `UD-Q6_K_XL` | Off | **163,840** | **5120** | 21.83 / 2.15 GiB | 27 GiB (34 GiB) | 58.0 (1953 tok / 33.67 s, `stop`) | 1,334.7 (3.33 s) | 91.3% | 404 / 571 suffix (70.8%) |
| `UD-Q6_K_XL` | On | 180,224 | 4096 | 22.82 / 1.16 GiB | 28 GiB (33 GiB) | 56.8 (2000 tok / 35.22 s) | 1,228.2 (3.62 s) | 89.9% | 1,212 / 2,360 (51.4%) |

- **Needle & vision:** All 7 arms returned `AMBER-7741`. CPU vision on `UD-IQ4_XS` answered `Red, Green, Blue, Yellow` in **1.59 s** (60 tokens, 67.1 tok/s).
- **Thermals & power:** 63–69 °C, 73–76 W across all runs. Cold pack preparation (`strata-prepare-qwen4`) for `UD-IQ4_XS` + MTP took 72.7 s (`trunk40.gguf` = 19 GB).
- **ROCm `VRAM_RESERVE_MIB` behavior:** On Linux ROCm, `hipMemGetInfo` reports `total_vram - current_process_only` and ignores desktop VRAM (~2.2–2.4 GiB). Strata's `--expert-cache auto` fills up to `hipMemGetInfo_free - vram_reserve`, so `--vram-reserve-mib` acts as `desktop_vram + free_headroom`. Setting `INFERENIX_VRAM_RESERVE_MIB_QWEN4=6144` leaves ~3.2 GiB truly free VRAM while preserving 95.1 tok/s on `UD-IQ4_XS` + MTP.
- **Context vs headroom:** Dropping `ctx` from `180224` to `163840` saves ~160 MiB of `int8` KV cache (Qwen4 has 10 full-attention layers), which `--expert-cache auto` immediately returns to the expert cache; `VRAM_RESERVE_MIB` is the actual lever for desktop VRAM headroom.

## Qwen4-35B-A3B on `armatus` (Quadro P5000 16 GiB, CUDA 12.8)

All 4 arms ran `UD-Q6_K_XL` at `ctx = 180224` (`int8`/`q8_0` KV, 1 GiB VRAM reserve). Strata used `--ple-io direct`, `--spec 4`, `--resident-budget-gib 46`, `--vram-reserve-mib 1024`. `llama.cpp` used `--fit on`, `-ctk q8_0 -ctv q8_0`, `-fa on`.

| Engine | Mode | Decode (`tok/s`) | 4K Prefill (`tok/s`) | VRAM / RAM (Avail) | GPU Temp / Power | Notes |
| --- | --- | ---: | ---: | --- | --- | --- |
| **Strata `v0.2.26` `q4_lite`** | **No MTP (`--spec 4`)** | **32.3** (2000 tok / 61.31 s) | **404.6** (10.98 s) | 15.3 GiB / 32 GiB (30 GiB avail) | 65 °C / 32.0 W | 89.8% VRAM hit (+1.0% PCIe); 341/580 (58.8%) free suffix drafts; 0 SSD spills |
| Strata `v0.2.26` `q4_lite` | + MTP (`--spec 4`) | 27.3 (1633 tok / 59.91 s, `stop`) | 376.3 (11.81 s) | 15.3 GiB / 32 GiB (30 GiB avail) | 62 °C / 31.7 W | 87.6% VRAM hit (+2.8% PCIe); 988/2006 (49.3%) MTP accepted |
| `llama.cpp` `66f43d51f1` | No MTP (`--fit on`) | 19.2 (2000 tok / 103.93 s) | 256.7 (17.31 s) | 15.2 GiB / 3.7 GiB RSS + page cache (58 GiB avail) | 56 °C / 33.7 W | Layers 13–40 MoE offloaded to CPU |
| `llama.cpp` `66f43d51f1` | + MTP (`draft-mtp`) | 16.9–19.1 (2000 tok / 104.7–118.3 s) | 235.8 (18.85 s) | 15.2 GiB / 3.7 GiB RSS + page cache (58 GiB avail) | 56 °C / 33.7 W | 1,157/2,521–1,179/2,458 MTP accepted; `blk.40` on CPU slowed verify |

- **Needle & vision:** All 4 arms returned `AMBER-7741`. CPU `strata-vision` (`mmproj-BF16.gguf`) validated on `armatus` (`images: true`, 0 VRAM) and returned `Red, green, blue, yellow` in ~1 s.
- **Why Strata wins on Pascal 16 GiB:** Hot-expert VRAM caching (`89.8%` hit rate) plus RAM-resident overflow beats `llama.cpp`'s static per-layer CPU split by **1.68× on decode** and **1.58× on 4K prefill**.

## Swift-1.5 Qwen3.8-Flash-Next on `armatus` (Quadro P5000 16 GiB, CUDA 12.8)

Engine: UnbiasedStrata `0.1.45-poly.1` (`strata` CUDA 12.8 `sm_61`, `STRATA_DENSE_F32=1`, `kv = q4_0`, `pleIo = direct`, `ramCapGib = 46`, `memoryMax = 54G`, `vramReserveMib = 2048`, BF16 `mmproj`).

### Initial Validation (`ctx = 32768`, `IQ3_XXS` + Q2_0 MTP)

- Cold load: **51.8 s**; VRAM: **14.68 / 16.0 GiB** (5,307 expert slots = 8.61 GiB + 824 MiB MTP); RAM: **41 / 62 GiB** (34.73 GiB resident experts, 20 GiB avail, 0 swap, 0 SSD spills); 57–62 °C, 42–43 W.
- Short prompt (74 tok → 287 tok): **60.3 tok/s** prompt, **25.5 tok/s** decode (196/276 = 71% MTP accepted).
- Medium prompt (3,718 tok → 250 tok): **229.7 tok/s** prompt (16.2 s), **20.7 tok/s** decode (82.7% GPU hit + 8.0% PCIe, 144/318 MTP accepted).

### 4-Arm Sweep (`ctx = 180224`, Rust prompt, 70 prompt tok, `max_tokens = 1500`)

| Quant | MTP | Decode (`tok/s`) | Prompt 70 tok (`tok/s`) | Drafts Accepted | VRAM Slots (Hit + PCIe) | Resident RAM (Avail) | SSD Spills | GPU Temp / Power |
| --- | --- | ---: | ---: | --- | --- | --- | ---: | --- |
| `IQ3_XXS` | **On** | **19.8** (947 tok / 47.7 s) | 52.9 | 556/1,188 + 97/120 suffix | 4,500 (85.2% + 9.1%) | 36.02 GiB (19 GiB) | 0 | 62 °C / 38 W |
| `IQ3_XXS` | Off (`--spec 4`) | 17.5 (649 tok / 37.0 s) | 51.9 | 102/174 suffix | 5,178 (86.6% + 7.3%) | 34.94 GiB (20 GiB) | 0 | 62 °C / 38 W |
| `IQ3_S` | **On** | **16.4** (978 tok / 59.5 s) | 32.1 | 575/1,214 + 137/173 suffix | 3,629 (80.9% + 12.3%) | 43.30 GiB (12 GiB) | 0 | 55 °C / 33 W |
| `IQ3_S` | Off (`--spec 4`) | 10.4 (956 tok / 92.1 s) | 32.8 | 127/221 suffix | 4,224 (81.9% + 7.0%) | 42.18 GiB (13 GiB) | 0 | 60 °C / 35 W |

## Inkling-2-Mini on `apc` (RX 7900 XTX 24 GiB, HIP)

Comparison between Niko Strata `0.1.67` (via [`nix/runners/inkling2mini/launch.sh`](../nix/runners/inkling2mini/launch.sh)) and experimental `maya-ik2` ([`alesha-pro/maya-inkling-mini` PR #25](https://github.com/alesha-pro/maya-inkling-mini/pull/25) + `inkling2_loop` loader backport from [`262540e4`](https://github.com/alesha-pro/maya-inkling-mini/commit/262540e42ddc3523ee8b0e1cb94fa3cd9d879210)). Desktop baseline before launch was ~2.2 GiB VRAM and ~9.0 GiB RAM. All arms returned `AMBER-7741` on the 5,094-token needle prompt.

All `maya-ik2` arms below ran with `IK2_FUSE_MASK=0xf14f`, `IK2_GRAPH=1`, and `IK2_MEMTRIM=0x13` (and `IK2_HBPF=183` unless noted).

| Engine | Quant | KV | Context | Draft / Flags | Ready (`s`) | VRAM Used / Free | Decode (`tok/s`) | 4K Prefill (`tok/s`) |
| --- | --- | --- | ---: | --- | ---: | --- | ---: | ---: |
| Strata `0.1.67` | `Swift-Q4_1` | `fp8` | 163,840 | Off | 34.11 | 17.49 / 6.49 GiB | 68.3 (717 tok / 10.48 s) | 1,848.9 (2.75 s) |
| Strata `0.1.67` | `Swift-Q4_K_M` | `fp8` | 163,840 | Off | 31.08 | 21.43 / 2.56 GiB | 65.8 (613 tok / 9.31 s) | 1,770.9 (2.88 s) |
| Strata `0.1.67` | `UD-Q4_K_M` | `fp8` | 163,840 | Off | 18.96 | 20.20 / 3.78 GiB | 73.3 | 2,167.0 |
| Strata `0.1.67` | `UD-Q4_K_XL` | `fp8` | 163,840 | Off | 16.55 | 20.27 / 3.71 GiB | 79.0 (783 tok / 9.90 s) | 2,162.1 (2.35 s) |
| **`maya-ik2` PR #25** | **`UD-Q4_K_M`** | **`fp8`** | **163,840** | Off, `IK2_HBPF=183` | **4.04** | **19.41 / 4.57 GiB** | **105.6** (796 tok / 7.54 s; 111.58 CLI) | 2,115.4 (2.41 s) |
| `maya-ik2` PR #25 | `UD-Q4_K_M` | `fp8` | 163,840 | Off, `IK2_HBPF=0` | 4.52 | 19.43 / 4.55 GiB | 105.4 (796 tok / 7.55 s) | 781.7 (6.52 s) |
| **`maya-ik2` PR #25** | **`UD-Q4_K_XL`** | **`fp8`** | **163,840** | Off, `IK2_HBPF=183` | **4.52** | **20.28 / 3.70 GiB** | **101.1** (941 tok / 9.30 s) | 2,445.2 (2.08 s) |
| **`maya-ik2` PR #25** | **`UD-Q4_K_XL`** | **`fp16`** | **131,072** | Off, `IK2_HBPF=183` | **4.52** | **20.41 / 3.58 GiB** | 96.0 (782 tok / 8.14 s) | **4,178.8** (1.22 s) |
| `maya-ik2` PR #25 | `UD-Q4_K_XL` | `fp16` | 131,072 | DSpark (`IK2_DSC=7`, `w=5`) | 5.02 | 21.58 / 2.41 GiB | 103.6 (892 tok / 8.61 s) | 4,099.8 (1.24 s) |
| `maya-ik2` PR #25 | `UD-Q4_K_XL` | `fp16` | 131,072 | DSpark (`IK2_DSC=7`, `w=8`) | 5.02 | 21.55 / 2.43 GiB | 91.9 (777 tok / 8.45 s) | 4,120.7 (1.24 s) |
| `maya-ik2` PR #25 | `UD-Q4_K_XL` | `fp16` | 131,072 | DSpark (`IK2_DSC=7`, `w=4`) | 5.02 | 21.54 / 2.44 GiB | 90.0 (749 tok / 8.32 s) | 4,114.0 (1.24 s) |
| `maya-ik2` PR #25 | `UD-Q4_K_XL` | `fp16` | 131,072 | DSpark (`IK2_DSC=7`, `w=4`, noadapt) | 5.02 | 21.57 / 2.41 GiB | 83.4 (744 tok / 8.93 s) | 4,110.1 (1.24 s) |

- **Why `maya-ik2` PR #25 wins on Unsloth `UD-Q4_K_M`/`UD-Q4_K_XL`:** Compared to Strata `0.1.67`, `maya-ik2` starts **3.7–4.7× faster** (`4.0–4.5 s` vs `16.6–19.0 s`), decodes **1.28–1.44× faster** (`105.6` vs `73.3 tok/s` on `UD-Q4_K_M`; `101.1` vs `79.0 tok/s` on `UD-Q4_K_XL`), and hits **4,178.8 tok/s** 4K prefill with `IK2_KV=fp16` (`1.93×` faster than Strata) while keeping RAM usage around `9.3–9.7 GiB` (essentially desktop baseline).
- **Explicit `gfx1100` tuning flags:** Upstream PR #25 only auto-enables its tuned AMD defaults on `gfx1151` (Strix Halo). On discrete `gfx1100` (RX 7900 XTX), passing `IK2_FUSE_MASK=0xf14f`, `IK2_GRAPH=1`, `IK2_HBPF=183`, and `IK2_MEMTRIM=0x13` explicitly is required:
  - `IK2_GRAPH=1` adds **+6.7 tok/s** on discrete `gfx1100` (`111.58` vs `104.87 tok/s` CLI), unlike Strix Halo's `IK2_GRAPH=0` default.
  - `IK2_HBPF=183` gives a **2.71×** prefill speedup on `fp8` (`781.7 → 2,115.4 tok/s`) and **4,178.8 tok/s** on `fp16` (RDNA 3 WMMA prefill).
  - `IK2_MEMTRIM=0x13` enables VMM lazy KV backing cleanly on ROCm 7.2.3 (starts at 32 MiB KV and grows on demand).
  - Leave `IK2_GATE_BF16` off on AMD: enabling it regresses decode (`111.51 → 77.71 tok/s`) because the fused loop-gate kernels run in FP32.
- **Why DSpark (`IK2_DSC=7`) is only break-even on RX 7900 XTX:** PR #25's AMD verify window (`ik2_dsc.inc`) runs scalar non-WMMA kernels without HIP Graph (`28–44 ms/window` vs `~9.5 ms` plain decode step on the 960 GB/s 7900 XTX). [`alesha-pro/maya-inkling-mini` PR #39](https://github.com/alesha-pro/maya-inkling-mini/pull/39) adds WMMA verify for `gfx12`; no `gfx11` WMMA verify path exists upstream yet. Leave DSpark off by default on `gfx1100`.
- **Model and drafter compatibility limits:** `maya-ik2` PR #25 decodes only `NVFP4`, `Q8_0`, `Q5_K`, `Q6_K`, `IQ3_XXS`, and `IQ4_XS` expert tensors (so it cannot load `Swift-Inkling-2-Mini-Q4_1` or `Q4_K_M`, which use `Q4_1`/`Q4_K`/`Q5_0`), and accepts only Thinking Machines' BF16 `mtp.safetensors` drafter (not Unsloth's `dspark-Inkling-2-Mini-Q8_0.gguf` `dflash` layout from [`llama.cpp` PR #32218](https://github.com/ggml-org/llama.cpp/pull/32218)). Keep Niko Strata `0.1.67` (`inkling2mini-strata` / `native/strata/`) for Swift and mixed-quant compatibility.

## Cross-Host Takeaways and Defaults

1. **MTP / speculative decoding helps only when verify overhead and VRAM footprint stay below the trunk's bottleneck:**
   - **Qwen4 `UD-IQ4_XS` on `apc` (24 GiB):** Trunk fits almost entirely in VRAM even alongside the 2.0 GiB `Q8_0` MTP head (95.9–97.4% hit rate), so MTP lifts decode from **88.4 → 95–102 tok/s**.
   - **Qwen4 `UD-Q6_K_XL` on both `apc` (24 GiB) and `armatus` (16 GiB):** Trunk already overflows VRAM, so the 2.0 GiB MTP head evicts hot experts and reduces throughput (`64.4 → 56.8 tok/s` on `apc`; `32.3 → 27.3 tok/s` on `armatus`). Leave `INFERENIX_USE_MTP_QWEN4=0` and keep free suffix drafting (`--spec 4`).
   - **Qwen3.8 `IQ3_XXS`/`IQ3_S` on `armatus` (16 GiB):** The smaller 824 MiB `Q2_0` MTP pack costs fewer VRAM slots while amortizing heavier PCIe/CPU misses, lifting decode by +13% (`IQ3_XXS`) and +58% (`IQ3_S`).
   - **Inkling-2-Mini `UD-Q4_K_XL` on `apc` (24 GiB, `maya-ik2` PR #25):** Scalar non-WMMA verify windows cost ~28–44 ms against a ~9.5 ms plain token, making DSpark roughly break-even (`103.6` vs `101.1 tok/s`) while consuming ~1.2 GiB extra VRAM. Leave DSpark off by default until `gfx11` WMMA verify lands.
2. **Validated per-host configurations:**
   - **`apc` Qwen4 (desktop RX 7900 XTX):** `UD-IQ4_XS` + MTP, `ctx = 163840`, `kv = int8`, `vram_reserve_mib = 6144` (~95 tok/s decode, ~1,528 tok/s 4K prefill, ~3.2 GiB free VRAM, ~41 GiB free RAM, CPU vision).
   - **`apc` Inkling-2-Mini (desktop RX 7900 XTX):** Experimental `maya-ik2` PR #25 on `UD-Q4_K_M` (`fp8`, `ctx = 163840`: 105.6 tok/s decode, 2,115 tok/s 4K prefill, 4.57 GiB free VRAM) or `UD-Q4_K_XL` (`fp8`, `ctx = 163840`: 101.1 tok/s decode, 2,445 tok/s 4K prefill; or `fp16`, `ctx = 131072`: 96.0 tok/s decode, 4,179 tok/s 4K prefill). Use Niko Strata `0.1.67` for Swift GGUFs.
   - **`armatus` Qwen4 (headless Quadro P5000):** `UD-Q6_K_XL`, no MTP (`--spec 4`), `ctx = 180224`, `kv = int8`, `vram_reserve_mib = 1024`, `ram_cap_gib = 46`, `memory_max = 54G`, CPU vision (~32.3 tok/s decode, ~405 tok/s 4K prefill, ~30 GiB free RAM).

## Not Tested

- Deep context fill (64K–180K actual prompt tokens) latency and needle retrieval; KV is preallocated (Strata) or lazily VMM-backed (`maya-ik2` `IK2_MEMTRIM=0x13`), so attention cost and VMM residency grow with filled length.
- Broad coding/reasoning quality comparisons between `UD-IQ4_XS` and `UD-Q6_K_XL` (Qwen4) or `UD-Q4_K_M`, `UD-Q4_K_XL`, and `Swift` (Inkling-2-Mini) beyond the Rust producer-consumer, 4K needle, and 4-quadrant vision probes.
- Alternative Qwen4 KV modes (`q4_0`, `k8v4`), `--kv-grow`, or `--ple-io ram`.
- `maya-ik2` PR #25 on `gfx1201` (RDNA 4; `IK2_HBPF` WMMA prefill is `gfx11`-only) or Inkling-2-Mini vision (`mmproj-Inkling-2-Mini-UD-BF16.gguf`).
