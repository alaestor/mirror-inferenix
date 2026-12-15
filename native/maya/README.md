# Native Linux (Maya `maya-ik2`)

Default **Inkling 2 Mini** backend on AMD ROCm without Nix
([`maya-ik2` PR #25](https://github.com/alesha-pro/maya-inkling-mini/pull/25) +
CPU `maya-vision`). Validated on Unsloth `UD-Q4_K_M` and `UD-Q4_K_XL`; for
`Swift` GGUFs (`Q4_1`/`Q4_K_M`) or Qwen3.8 Flash-Next, see
[`native/strata/`](../strata/README.md).

`run.sh` requires Python 3.11+ for TOML configuration parsing.

## 1. Clone and install dependencies

Example on openSUSE (see [Usage](USAGE.md#dependencies) for the full package list):

```bash
git clone https://git.0x04.cc/alaestor/inferenix.git
cd inferenix

sudo zypper refresh
sudo zypper install \
  git cmake ninja gcc-c++ jq patch \
  hipcc rocm-hip-devel hipblas-devel rocblas-devel \
  python3 python3-pip
```

Create `.venv` if your system Python 3.11+ lacks `jinja2` and `regex`:

```bash
python3 -m venv .venv
.venv/bin/python -m pip install jinja2 regex psutil pillow
```

## 2. Fetch and build

`build.sh` auto-detects your GPU and always builds fresh. Use `--gpu TARGET` to
override and `--jobs N` to change parallelism (default: physical cores minus 1):

```bash
./native/maya/fetch-sources.sh
./native/maya/build.sh
```

## 3. Launch and check readiness

Pass a compatible Unsloth GGUF directly (add `--mmproj PATH` for CPU vision),
or set `inkling2mini.model` in `inferenix.toml` and run `./native/maya/run.sh`:

```bash
./native/maya/run.sh --model /path/to/Inkling-2-Mini-UD-Q4_K_M.gguf
```

Check readiness from another terminal:

```bash
curl --fail http://127.0.0.1:8080/health
```

---

- [Usage](USAGE.md): full dependencies, quant/drafter limits, vision, reasoning effort, `gfx1100` `IK2_*` tuning, and GPU overrides.
- [Troubleshooting](../strata/TROUBLESHOOT.md): ROCm paths, library resolution, and `/dev/kfd` permissions.
