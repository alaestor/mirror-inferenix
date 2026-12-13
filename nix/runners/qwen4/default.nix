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
      launcherCommon = ../launcher-common.sh;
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
      checks.qwen4-runner =
        pkgs.runCommand "qwen4-runner-tests"
          {
            nativeBuildInputs = [
              pkgs.bash
              pkgs.gnugrep
              pkgs.coreutils
              pkgs.jq
              pkgs.gnused
            ];
          }
          ''
            bash ${./qwen4-test.sh} ${launcherCommon} ${./qwen4-inputs.sh} \
              ${./qwen4-prepare.sh} ${./qwen4-serve.sh}
            touch "$out"
          '';
    };
}
