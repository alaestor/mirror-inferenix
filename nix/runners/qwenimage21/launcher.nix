{
  pkgs,
  sdServer,
}:
let
  runnerPkg = import ../runner-pkg.nix { inherit pkgs; };
  mkServe =
    { }:
    pkgs.writeShellApplication {
      name = "inferenix-qwenimage21";
      text = ''
        export INFERENIX_RT_SD_SERVER=${sdServer}/bin/sd-server
        export INFERENIX_RT_SD_BACKEND=${sdServer.backend or "hip"}
        export INFERENIX_RT_UI_HTML=${../../../frontends/qwenimage21/index.html}
        exec ${runnerPkg}/bin/inferenix-runner qwenimage21 "$@"
      '';
    };
in
{
  inherit mkServe;
}
