{
  pkgs,
  engine,
  vision ? engine.vision,
}:
let
  mayaSrc = engine.src;
  python = pkgs.python3.withPackages (ps: [
    ps.jinja2
    ps.regex
    ps.psutil
    ps.pillow
  ]);
  # Keep the C++/HIP source tree out of the runtime closure.
  runtimeAssets = pkgs.runCommand "inkling2mini-maya-assets" { } ''
    mkdir -p "$out/tools/ik2"
    cp -r ${mayaSrc}/serve "$out/serve"
    cp ${mayaSrc}/tools/{strata_tokenizer,gguf_reader,maya_names,maya_quants}.py "$out/tools/"
    cp ${mayaSrc}/tools/ik2/chat_template.jinja "$out/tools/ik2/chat_template.jinja"
    cp ${mayaSrc}/{VERSION,LICENSE} "$out/"
  '';
  mayaPython = pkgs.writeShellApplication {
    name = "inkling2mini-maya-python";
    text = ''
      export PYTHONPATH=${runtimeAssets}:${runtimeAssets}/tools''${PYTHONPATH:+:$PYTHONPATH}
      exec ${python}/bin/python3 "$@"
    '';
  };
in
pkgs.writeShellApplication {
  name = "inkling2mini-maya";
  extraShellCheckFlags = [ "-x" ];
  runtimeInputs = [
    pkgs.coreutils
    pkgs.jq
  ];
  text = ''
    maya_engine=${engine}/bin/maya-ik2
    maya_vision=${vision}/bin/maya-vision
    maya_python=${mayaPython}/bin/inkling2mini-maya-python
    maya_server=${runtimeAssets}/serve/server.py
    maya_tokenizer_tool=${runtimeAssets}/tools/strata_tokenizer.py
    maya_chat_template=${runtimeAssets}/tools/ik2/chat_template.jinja
    source ${../launcher-common.sh}
    ${builtins.readFile ./maya-launch.sh}
  '';
}
