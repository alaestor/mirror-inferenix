# Defunct benchmarks and backends

## Qwen3.6-35B-A3B

The `qwen36` runner and its `strata-poly` build target were removed because this project no longer maintains or validates that stack. There was no formal Qwen3.6 benchmark sweep to archive. For historical context, it used [UnbiasedStrata](https://github.com/robertkarl/UnbiasedStrata) and its pinned [llama.cpp](https://github.com/ggml-org/llama.cpp) frontend; the model family comes from [Qwen](https://huggingface.co/Qwen). This is not a supported launch recipe.

## Inkling 2 Mini

Inkling support was removed from InfereNix because it is no longer maintained here. These historical measurements and checksums are retained for comparison, not as supported launch instructions. The old backends were [Maya `maya-ik2` PR #25](https://github.com/alesha-pro/maya-inkling-mini/pull/25) (with [llama.cpp](https://github.com/ggml-org/llama.cpp)) and [Niko Strata](https://github.com/Niko1221/Strata) through the [UnbiasedStrata frontend](https://github.com/robertkarl/UnbiasedStrata). Model sources: [Unsloth GGUF](https://huggingface.co/unsloth/Inkling-2-Mini-GGUF), [Swift GGUF](https://huggingface.co/ukisai/Swift-Inkling-2-Mini-GGUF), and [Thinking Machines](https://huggingface.co/thinkingmachines/Inkling-2-Mini).

## Historical pins and methodology

- Niko Strata `0.1.67` (`strata-inkling`): `d46f5f26`.
- Maya `maya-ik2` PR #25: `4c55368e`; llama.cpp `3cf03257`; HIP `gfx1100`, `STRATA_HIP_IK2_SPIKE=ON`, `STRATA_PREFILL_MMQ=ON`, with `inkling2_loop` loader backport.
- Decode: Rust producer-consumer prompt, `temperature=0.2`, `max_tokens=2000`. Prefill/needle: 5,094-token `AMBER-7741` prompt.

## Inkling-2-Mini on `apc` (RX 7900 XTX 24 GiB, HIP)

All arms returned `AMBER-7741` on the 5,094-token needle prompt. All `maya-ik2` arms used `IK2_FUSE_MASK=0xf14f`, `IK2_GRAPH=1`, `IK2_MEMTRIM=0x13` (VMM lazy KV), and `IK2_HBPF=183` (RDNA 3 WMMA prefill) unless noted.

| Engine | Quant | KV / Context | Draft / Notes | Ready (`s`) | VRAM Used / Free | Decode (`tok/s`) | 4K Prefill (`tok/s`) |
| --- | --- | --- | --- | ---: | --- | ---: | ---: |
| Strata `0.1.67` | `Swift-Q4_1` | `fp8` / 163,840 | Off | 34.1 | 17.5 / 6.5 GiB | 68.3 | 1,848.9 |
| Strata `0.1.67` | `UD-Q4_K_M` | `fp8` / 163,840 | Off | 19.0 | 20.2 / 3.8 GiB | 73.3 | 2,167.0 |
| Strata `0.1.67` | `UD-Q4_K_XL` | `fp8` / 163,840 | Off | 16.6 | 20.3 / 3.7 GiB | 79.0 | 2,162.1 |
| **`maya-ik2` PR #25** | **`UD-Q4_K_M`** | **`fp8` / 163,840** | Off | **4.0** | **19.4 / 4.6 GiB** | **105.6** (111.6 CLI) | 2,115.4 |
| `maya-ik2` PR #25 | `UD-Q4_K_M` | `fp8` / 163,840 | `IK2_HBPF=0` | 4.5 | 19.4 / 4.6 GiB | 105.4 | 781.7 |
| **`maya-ik2` PR #25** | **`UD-Q4_K_XL`** | **`fp8` / 163,840** | Off | **4.5** | **20.3 / 3.7 GiB** | **101.1** | 2,445.2 |
| `maya-ik2` PR #25 | `UD-Q4_K_XL` | `fp16` / 131,072 | Off | 4.5 | 20.4 / 3.6 GiB | 96.0 | **4,178.8** |
| `maya-ik2` PR #25 | `UD-Q4_K_XL` | `fp16` / 131,072 | DSpark (`IK2_DSC=7`, `w=5`) | 5.0 | 21.6 / 2.4 GiB | 103.6 | 4,099.8 |

- **`maya-ik2` on `gfx1100`:** Starts 3.7–4.7× faster, decodes 1.28–1.44× faster, and hits 4,179 tok/s 4K prefill (`fp16`) vs Strata `0.1.67`. Explicit flags are required on discrete `gfx1100` (`IK2_GRAPH=1` adds +6.7 tok/s; `IK2_HBPF=183` gives 2.7× `fp8` prefill; leave `IK2_GATE_BF16` off as it regresses decode to 77.7 tok/s).
- **DSpark & quant limits:** Scalar non-WMMA verify windows (`28–44 ms`) make DSpark break-even on 7900 XTX; leave it off until `gfx11` WMMA verify lands. `maya-ik2` decodes only `NVFP4`/`Q8_0`/`Q5_K`/`Q6_K`/`IQ3_XXS`/`IQ4_XS` experts and Thinking Machines' BF16 `mtp.safetensors`—keep Niko Strata `0.1.67` for Swift GGUFs (`Q4_1`/`Q4_K`/`Q5_0`).

## Verified model SHA-256 checksums

- **Inkling-2-Mini** (`unsloth/Inkling-2-Mini-GGUF` @ `8078d149`, `ukisai/Swift-Inkling-2-Mini-GGUF` @ `9200a6d7`, `thinkingmachines/Inkling-2-Mini` @ `fcd43a42`):
  - `Inkling-2-Mini-UD-Q4_K_M.gguf`: `78fcedcf93c5d1bfe83e225513b71392bb52259be0eaa5f8899c856a2e5834ae`
  - `Inkling-2-Mini-UD-Q4_K_XL.gguf`: `e64276656f072e9b2197a61723667cbdb71da66a716ffd966e572c21088f3cd3`
  - `Swift-Inkling-2-Mini-Q4_1.gguf`: `5c061eb5c95f4f3bd5227b8cf4074f3bfe5f819c116c16c96fb9c107b558582c`
  - `Swift-Inkling-2-Mini-Q4_K_M.gguf`: `6b426776d230df8dadde11c8f241a1351f31520b43746e34aff8a0a3a2c74e0d`
  - `mtp.safetensors`: `7c3b651317f01f73bcf4e1dceba66ef8b7e1a1eac6bc171e882e690a4b10a1d2`
