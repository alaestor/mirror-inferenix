{
  pkgs,
  frontend,
  engine,
}:
let
  runnerPkg = import ../runner-pkg.nix { inherit pkgs; };
in
pkgs.writeShellApplication {
  name = "inkling2mini-strata";
  text = ''
    export INFERENIX_RT_FRONTEND=${frontend}/bin/unbiased-strata
    export INFERENIX_RT_ENGINE=${engine}/bin/strata-inkling
    exec ${runnerPkg}/bin/inferenix-runner inkling2mini-strata "$@"
  '';
}
