{
  imports = [
    ./muse15glimmer
    ./nemochonknano
    ./qwen38
    ./qwen4
    ./qwenimage21
    ./sovomni1mini
  ];

  perSystem =
    { pkgs, ... }:
    let
      runnerPkg = import ./runner-pkg.nix { inherit pkgs; };
      mkdocsPkg = pkgs.writeShellApplication {
        name = "inferenix-mkdocs";
        text = ''
          exec ${runnerPkg}/bin/inferenix-runner mkdocs --write "$@"
        '';
      };
    in
    {
      packages.mkdocs = mkdocsPkg;
      apps.mkdocs = {
        type = "app";
        program = "${mkdocsPkg}/bin/inferenix-mkdocs";
        meta.description = "Regenerate inferenix.toml.example and docs/config.md from the config schema";
      };

      checks.inferenix-runner =
        pkgs.runCommand "inferenix-runner-tests"
          {
            nativeBuildInputs = [ pkgs.python3 ];
          }
          ''
            export PYTHONPATH=${../../runner}
            python3 -m unittest discover -s ${../../runner/tests} -v
            touch "$out"
          '';

      checks.config-docs-fresh =
        pkgs.runCommand "inferenix-config-docs-fresh"
          {
            nativeBuildInputs = [ pkgs.python3 ];
          }
          ''
            export PYTHONPATH=${../../runner}
            python3 -m inferenix mkdocs --check --root ${../..}
            touch "$out"
          '';
    };
}
