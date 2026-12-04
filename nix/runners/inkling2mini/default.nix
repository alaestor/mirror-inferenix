{
  perSystem =
    { config, pkgs, ... }:
    let
      frontend = config.packages.strata-unbiased-frontend;
      engine = config.packages.strata;
      launcher = import ./launcher.nix { inherit pkgs frontend engine; };
      mayaLauncher = import ./maya-launcher.nix {
        inherit pkgs;
        engine = config.packages.maya-ik2;
      };
    in
    {
      packages = {
        inkling2mini = launcher;
        inkling2mini-maya = mayaLauncher;
      };
      apps = {
        inkling2mini = {
          type = "app";
          program = "${launcher}/bin/inkling2mini";
          meta.description = "Serve Inkling 2 Mini with Niko Strata on AMD HIP";
        };
        inkling2mini-maya = {
          type = "app";
          program = "${mayaLauncher}/bin/inkling2mini-maya";
          meta.description = "Serve Inkling 2 Mini with experimental Maya (PR #25) on AMD HIP";
        };
      };
      checks = {
        inkling2mini-runner = launcher;
        inkling2mini-launcher = pkgs.runCommand "inkling2mini-launcher-tests" { } ''
          bash ${./launch-test.sh} ${../launcher-common.sh} ${./launch.sh}
          touch "$out"
        '';
        inkling2mini-maya-runner = mayaLauncher;
        inkling2mini-maya-launcher =
          pkgs.runCommand "inkling2mini-maya-launcher-tests"
            {
              nativeBuildInputs = [
                pkgs.bash
                pkgs.coreutils
                pkgs.gnugrep
                pkgs.jq
              ];
            }
            ''
              bash ${./maya-launch-test.sh} ${../launcher-common.sh} ${./maya-launch.sh}
              touch "$out"
            '';
      };
    };
}
