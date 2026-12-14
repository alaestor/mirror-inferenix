{ ... }:
{
  perSystem =
    {
      config,
      pkgs,
      ...
    }:
    let
      sdServer = config.packages.sd-server;
      qwenimage21 = (import ./launcher.nix { inherit pkgs sdServer; }).mkServe { };
      launcherCommon = ../launcher-common.sh;
    in
    {
      packages.qwenimage21 = qwenimage21;
      apps.qwenimage21 = {
        type = "app";
        program = "${qwenimage21}/bin/inferenix-qwenimage21";
        meta.description = "Serve Qwen-Image-2.1-Turbo standalone via stable-diffusion.cpp sd-server";
      };
      checks.qwenimage21-runner =
        pkgs.runCommand "qwenimage21-runner-tests"
          {
            nativeBuildInputs = [
              pkgs.bash
              pkgs.coreutils
              pkgs.gnugrep
            ];
          }
          ''
            bash ${./qwenimage21-test.sh} ${launcherCommon} ${./qwenimage21-serve.sh} ${../../../frontends/qwenimage21/index.html}
            touch "$out"
          '';
    };
}
