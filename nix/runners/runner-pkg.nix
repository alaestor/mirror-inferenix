{ pkgs }:
let
  src = ../../runner;
in
pkgs.writeShellApplication {
  name = "inferenix-runner";
  text = ''
    export PYTHONPATH=${src}''${PYTHONPATH:+:$PYTHONPATH}
    exec ${pkgs.python3}/bin/python3 -m inferenix "$@"
  '';
}
