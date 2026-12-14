{
  pkgs,
  sdServer,
}:
let
  launcherCommon = ../launcher-common.sh;
  mkServe =
    { }:
    pkgs.writeShellApplication {
      name = "inferenix-qwenimage21";
      extraShellCheckFlags = [ "-x" ];
      runtimeInputs = [
        pkgs.coreutils
      ];
      text = ''
        source ${launcherCommon}
        qwenimage21_run() {
          exec "$@"
        }
        qwenimage21_sd_server=${sdServer}/bin/sd-server
        qwenimage21_sd_missing_hint=""
        qwenimage21_ui_html=${../../../frontends/qwenimage21/index.html}
        ${builtins.readFile ./qwenimage21-serve.sh}
      '';
    };
in
{
  inherit mkServe;
}
