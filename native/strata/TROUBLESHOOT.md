# Native troubleshooting (ROCm & Strata)

ROCm path, library, and `/dev/kfd` notes apply to both `native/strata/` and
`native/maya/` (build logs live under `native/<backend>/.work/build/<gpu>/`).

## Dependency check or build failure

- **"Trying the build anyway" warning:** Let the build continue; the lightweight
  probe does not recognize every ROCm layout.
- **Inspecting logs:** Check `native/strata/.work/build/<gpu>/<model>/` (or
  `native/maya/.work/build/<gpu>/maya/`): `dependencies.log` records the
  compiler probe and `configure-*.log` records CMake output.
- **Custom ROCm path:** Scripts check `ROCM_PATH` (or `/opt/rocm`) automatically.
  For another location, export `ROCM_PATH`.
- **HIP compiler overrides:** If CMake cannot locate the HIP compiler, set
  `HIPCXX` to ROCm's `clang++` (`qwen4`, `qwen38`, `images`) or
  `INFERENIX_NATIVE_HIPCC` to `hipcc` / `clang++` (`inkling2mini`).

## Missing library or inaccessible GPU

- **Shared libraries:** Use a ROCm runtime matching your build. `run.sh`
  automatically retries with `${ROCM_PATH:-/opt/rocm}/lib` on `LD_LIBRARY_PATH`;
  export `LD_LIBRARY_PATH` manually for other paths.
- **Target mismatch:** Confirm the built target matches your card (see
  [GPU targets](../README.md#gpu-targets)).
- **Device permissions:** Check `ls -l /dev/kfd /dev/dri/renderD*`. Your user
  needs read/write access to `/dev/kfd` and your render node. Missing nodes
  point to the `amdgpu` driver; permission denied means adding your user to your
  distro's GPU groups and signing back in.

## Qwen service or memory error

- **User manager unreachable:** Run `systemctl --user status` as your regular
  user. Sign in directly rather than through `sudo` or `su`.
- **Missing cgroup memory files:** Confirm cgroup v2 memory accounting and
  delegation are enabled for user services.
- **Memory cap / `FileExpertSource` clamping:** Qwen4 and Qwen3.8 run inside a
  user service even in the foreground so the default cgroup cap
  (`MemoryMax=48G`) and `MemorySwapMax=0` apply. Strata's `FileExpertSource`
  checks `min(MemAvailable, cgroup memory.max)` and then reserves 4 GiB of
  safety headroom (`STRATA_RESIDENT_HEADROOM_GIB`), so a 64 GiB+ host still
  reports ~46.6 GiB available unless `INFERENIX_MEMORY_MAX_<FAMILY>` is raised
  (e.g. `60G`) or disabled (`infinity`, `none`, or `off`). On headless hosts,
  you can also lower or disable the 4 GiB headroom with
  `INFERENIX_RAM_HEADROOM_GIB_<FAMILY>` (e.g. `1` or `0`/`none`), and unset
  `--resident-budget-gib` with `INFERENIX_RAM_CAP_GIB_<FAMILY>=0` (or `none`).
  On hosts with less RAM, lower `INFERENIX_MEMORY_MAX_<FAMILY>` (with suffix,
  e.g. `32G`) and `INFERENIX_RAM_CAP_GIB_<FAMILY>` (integer GiB, kept below the
  service cap) together.
