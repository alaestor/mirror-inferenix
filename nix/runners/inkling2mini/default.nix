{
  perSystem =
    { config, pkgs, ... }:
    let
      frontend = config.packages.strata-unbiased-frontend;
      engine = config.packages.strata;
      strataLauncher = import ./launcher.nix { inherit pkgs frontend engine; };
      mayaLauncher = import ./maya-launcher.nix {
        inherit pkgs;
        engine = config.packages.maya-ik2;
        vision = config.packages.maya-vision;
      };
      mayaApp = {
        type = "app";
        program = "${mayaLauncher}/bin/inkling2mini-maya";
        meta.description = "Serve Inkling 2 Mini with experimental Maya (PR #25) on AMD HIP";
      };
    in
    {
      packages = {
        inkling2mini = mayaLauncher;
        inkling2mini-maya = mayaLauncher;
        inkling2mini-strata = strataLauncher;
      };
      apps = {
        inkling2mini = mayaApp;
        inkling2mini-maya = mayaApp;
        inkling2mini-strata = {
          type = "app";
          program = "${strataLauncher}/bin/inkling2mini-strata";
          meta.description = "Serve Inkling 2 Mini with Niko Strata on AMD HIP";
        };
      };
      checks = {
        inkling2mini-strata-runner = strataLauncher;
        inkling2mini-strata-launcher = pkgs.runCommand "inkling2mini-strata-launcher-tests" { } ''
          bash ${./launch-test.sh} ${../launcher-common.sh} ${./launch.sh}
          touch "$out"
        '';
        inkling2mini-maya-runner = mayaLauncher;
        inkling2mini-maya-frontend =
          let
            mayaSrc = config.packages.maya-ik2.src;
            python = pkgs.python3.withPackages (ps: [
              ps.jinja2
              ps.regex
              ps.psutil
              ps.pillow
            ]);
          in
          pkgs.runCommand "inkling2mini-maya-frontend-tests" { } ''
            export PYTHONPATH=${mayaSrc}:${mayaSrc}/tools
            ${python}/bin/python3 -m unittest serve.test_inkling2_frontend
            ${python}/bin/python3 ${./maya-frontend-test.py}
            touch "$out"
          '';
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
