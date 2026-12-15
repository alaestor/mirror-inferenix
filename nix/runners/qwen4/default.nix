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
      strata = config.packages.strata-q4lite;
      sdCli = config.packages.sd-cli;
      qwen4 = import ./launcher.nix { inherit pkgs strata sdCli; };
      mkServiceLauncher = import ../service-launcher.nix { inherit inputs pkgs system; };
      qwen4Launcher = mkServiceLauncher {
        modelName = "qwen4";
        foregroundService = true;
      };
      prepareQwen4 = qwen4.prepare;
      serveQwen4 = qwen4.mkServe { supervised = true; };
    in
    {
      packages = {
        prepare-qwen4 = prepareQwen4;
        qwen4 = qwen4Launcher;
      };
      apps.prepare-qwen4 = {
        type = "app";
        program = "${prepareQwen4}/bin/strata-prepare-qwen4";
        meta.description = "Prepare Qwen4-35B-A3B packs from local GGUF shards";
      };
      apps.qwen4 = {
        type = "app";
        program = "${qwen4Launcher}/bin/strata-qwen4";
        meta.description = "Serve Qwen4-35B-A3B via Strata q4_lite from local weights and prepared packs";
      };
      legacyPackages.qwen4 = serveQwen4;
    };
}
