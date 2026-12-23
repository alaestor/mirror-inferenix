{ pkgs, strataGlimmer }:
let
  python = pkgs.python3.withPackages (ps: [
    ps.numpy
    ps.jinja2
    ps.regex
    ps.pyyaml
    ps.tqdm
    ps.requests
    ps.pillow
    ps.psutil
    ps.zstandard
  ]);
  runtimeAssets = pkgs.runCommand "glimmer-strata-assets" { } ''
    mkdir -p "$out/terminal" "$out/engine/third_party"
    cp -r ${strataGlimmer.src}/terminal/{serve,tools,strata_control,data} "$out/terminal/"
    cp -r ${strataGlimmer.src}/engine/third_party/strata-gguf-py "$out/engine/third_party/strata-gguf-py"
    cp ${strataGlimmer.src}/LICENSE "$out/LICENSE.strata"
  '';
in
pkgs.writeShellApplication {
  name = "inferenix-muse15glimmer";
  text = ''
    export INFERENIX_RT_STRATA_GLIMMER=${strataGlimmer}/bin/strata-glimmer
    export PYTHONPATH=${../../../runner}:${runtimeAssets}/terminal
    exec ${python}/bin/python3 -m inferenix muse15glimmer "$@"
  '';
}
