# inferenix

Package the fastest *validated* stack for a model and host. Choose the backend
when launching a runner. Do not add runtime routing.

## Layout and configuration

- Put backend recipes in `pkgs/<platform>/default.nix`, with an owner suffix only for
  forks. Keep source pins, build flags and
  ordered source patches in the recipe. Prefer upstream interfaces and
  submit broadly useful HIP fixes upstream. When upstream replaces a local
  fix, remove its patch, tests and docs together unless a runner still needs
  them. When updating a pin, review its patch series and companion pins.
- Name runners for the model family, including version and variant where
  needed, such as `qwen38` and `qwenimage21`. Put runner
  wiring under `nix/runners/<family>/`, with a `default.nix` module listed in
  `nix/runners/default.nix`. A runner owns backend selection, tuning,
  preparation and service policy. Use a backend package override when only
  one runner needs a build flag or patch.
- Read one versioned TOML config: `--config`, then `INFERENIX_CONFIG`, then
  `inferenix.toml`. Never layer or commit local configs. Name local presets
  `inferenix-<preset>.toml`. Keep settings in `runner/inferenix/schema.py` and
  regenerate `inferenix.toml.example` and `docs/config.md` with
  `nix run .#mkdocs`.
- When changing config keys, types, defaults, or semantics, update
  `docs/config-changelog.md` in the same change and bump `CONFIG_VERSION` in
  `runner/inferenix/__init__.py` according to semver. Record migration steps
  for breaking changes so users can update old configs; keep the changelog
  current even when generated reference docs are refreshed.
- Settings resolve from CLI flags to `[<family>]`, then `[shared]`, then runner
  defaults; image settings use `[<family>.images]`, then `[images]`. Accept
  host-local and Nix-store model paths without fetching missing weights.

- Keep non-Nix build scripts and their user guide in `native/`. Reuse pins
  and patch order from `pkgs/` and Python runner policy from `runner/inferenix/`.
  The native fetch step verifies pinned Git commits; build, prepare, and serve
  use local inputs. Check for host dependencies without installing them.

## Trust boundaries and validation

- Review the upstream code the package actually builds and runs. Do not invoke
  upstream installers, updaters or download-and-execute paths.
- Keep Linux Nix sandboxing on, with fallback off. Separate hashed
  acquisition from compilation and serving. Fixed-output fetchers have
  network access; a hash checks bytes, not trustworthiness. Leave model
  acquisition to the user. Runners and pack preparation use local inputs.
- The build sandbox does not follow the running server. An offline flag
  is not an egress restriction. Bind to loopback by default and use a
  runtime sandbox when network or filesystem isolation is required.
- Run `nix flake check --offline` after packaging or runner changes.
  Benchmark pin or tuning changes on the target GPU before changing
  defaults. Use the latest versioned protocol referenced by
  `docs/benchmark-methodology.md` (currently `benchmarks/v002/methodology.md`) — including its context window,
  output cap, prompts, sampling policy, and repetition rules — and retain
  per-run results. Exploratory or ad-hoc probes that deviate from that
  methodology may be used for local comparison, but must not be committed as
  benchmark metrics. Keep the `# Frontier` summary in `benchmarks/README.md`
  fresh and minimal when new validated benchmark results are recorded. Compare
  the same quant, context and prompts; include
  sampled workloads and independent repetitions before claiming a stable
  winner. Check output quality, latency, decode rate and peak memory. Say what
  was not tested.
