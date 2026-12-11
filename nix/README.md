# Nix integration

Layout conventions and security boundaries for InfereNix's Nix packages,
runners, and NixOS modules. For day-to-day launcher configuration and NixOS
deployment, see [nix/USAGE.md](USAGE.md).

## Layout & conventions

- **Backend recipes:** Live in `pkgs/<platform>/default.nix` (owner suffix only
  for forks, e.g. `pkgs/strata-unbiased/`). Keep source pins, build flags, and
  ordered patches in the recipe; use a package override if only one runner
  needs a build flag or patch.
- **Runners:** Named for the model family (`qwen4`, `qwen38`, `qwen36`,
  `inkling2mini`). Each lives under `runners/<family>/`, is imported in
  [`runners/default.nix`](runners/default.nix), and owns backend selection,
  tuning, pack preparation, and service policy. Keep shared shell helpers in
  `runners/`.
- **Settings:** Use `INFERENIX_<SETTING>` for shared values and
  `INFERENIX_<SETTING>_<FAMILY>` for family overrides (named after the runner
  family, regardless of backend). Source one trusted config file; a shared name
  does not require every backend to support that option.
- **NixOS modules:** Live in `nixos/` for boot-time or supervised service
  management. Keep host paths and secrets out of engine derivations.

## Build & runtime trust

- **Sandboxed builds:** On Linux, keep `sandbox = true` and
  `sandbox-fallback = false`. Ordinary build jobs have no network access;
  fixed-output fetchers do, and their hashes verify bytes—not trustworthiness.
- **Pinned sources only:** Build backend binaries directly from reviewed,
  pinned sources. Never invoke upstream installers, updaters, or
  download-and-execute paths, and never add unsigned binary caches:
  - **Maya:** builds `maya-ik2` + CPU `maya-vision`, served via Maya's Python
    HTTP server with `MAYA_UPDATE_CHECK=0`.
  - **Strata:** builds standalone engine targets (`strata-inkling`,
    `strata-q4lite` + CPU `strata-vision`), not upstream Strata's full app.
- **Local model inputs:** Users supply weights, vision projectors, and draft
  tensors via host or Nix-store paths; model acquisition stays outside this
  flake.
- **Runtime isolation:** The Nix build sandbox does not apply to a running
  server, and offline flags do not block egress. Bind to loopback by default,
  use a runtime service sandbox if egress isolation is required, and only
  source `.env` files you trust (they execute as Bash).
