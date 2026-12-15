# Native troubleshooting (ROCm & Strata)

ROCm path, library, and `/dev/kfd` notes apply to `native/strata/`.

## Dependency check or build failure

- **"Trying the build anyway" warning:** Let the build continue; the lightweight
  probe does not recognize every ROCm layout.
- **Inspecting logs:** Check `native/strata/.work/build/<gpu>/<model>/`; the
  compiler probe and `configure-*.log` records CMake output.
- **Custom ROCm path:** Scripts check `ROCM_PATH` (or `/opt/rocm`) automatically.
  For another location, export `ROCM_PATH`.
- **HIP compiler overrides:** If CMake cannot locate the HIP compiler, set
  `HIPCXX` to ROCm's `clang++`.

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
  checks `min(MemAvailable, remaining cgroup memory allowance)` and then reserves
  4 GiB of safety headroom (`STRATA_RESIDENT_HEADROOM_GIB`), so a 64 GiB+ host
  can still report ~46.6 GiB available unless `<family>.memory_max` is raised
  (e.g. `60G`) or disabled (`infinity`, `none`, or `off`). On headless hosts,
  you can also lower or disable the 4 GiB headroom with
  `<family>.ram_headroom_gib` (e.g. `1.0` or `0.0`), and unset
  `--resident-budget-gib` with `<family>.ram_cap_gib = 0`.
  On hosts with less RAM, lower `<family>.memory_max` (with suffix,
  e.g. `32G`) and `<family>.ram_cap_gib` (integer GiB, kept below the
  service cap) together.

To remove all three configurable RAM restrictions for Qwen3.8, add this to
your trusted local TOML config (the same keys also work under `[qwen4]`):

```toml
[qwen38]
memory_max = "infinity"
ram_cap_gib = 0
ram_headroom_gib = 0.0
```

`free -h` shows host memory, not the service's remaining cgroup allowance.
Strata uses `MemAvailable`, not `MemFree`; dropping the kernel page cache is
unnecessary. The settings above do not remove Strata's 0.25 GiB internal
margin or any cap inherited from a parent cgroup. Removing the service cap and
headroom increases out-of-memory risk; choose a bounded budget on shared hosts.
