{ pkgs, strataGlimmer }:
let
  runnerPkg = import ../runner-pkg.nix { inherit pkgs; };
in
pkgs.writeShellApplication {
  name = "inferenix-muse15glimmer";
  text = ''
    export INFERENIX_RT_STRATA_GLIMMER=${strataGlimmer}/bin/strata-glimmer
    exec ${runnerPkg}/bin/inferenix-runner muse15glimmer "$@"
  '';
}
