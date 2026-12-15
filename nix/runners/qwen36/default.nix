{ inputs, ... }:
{
  perSystem =
    {
      config,
      pkgs,
      system,
      ...
    }:
    let
      strata = config.packages.strata-unbiased;
      runnerPkg = import ../runner-pkg.nix { inherit pkgs; };
      mkServiceLauncher = import ../service-launcher.nix { inherit inputs pkgs system; };
      localLauncher = mkServiceLauncher {
        modelName = "qwen36";
        foregroundService = false;
      };
      serveLocal = pkgs.writeShellApplication {
        name = "strata-qwen36";
        runtimeInputs = [ pkgs.systemd ];
        text = ''
          export INFERENIX_RT_UNBIASED_STRATA=${strata}/bin/unbiased-strata
          export INFERENIX_RT_SYSTEMD_MODE=nix
          exec ${runnerPkg}/bin/inferenix-runner qwen36 "$@"
        '';
      };
    in
    {
      packages.qwen36 = localLauncher;
      apps.qwen36 = {
        type = "app";
        program = "${localLauncher}/bin/strata-qwen36";
        meta.description = "Serve Qwen3.6 from a local GGUF";
      };
      legacyPackages.qwen36 = serveLocal;
    };
}
