{
  pkgs,
  engine,
  vision ? engine.vision,
}:
let
  mayaSrc = engine.src;
  runnerPkg = import ../runner-pkg.nix { inherit pkgs; };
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
  text = ''
    export INFERENIX_RT_ENGINE=${engine}/bin/maya-ik2
    export INFERENIX_RT_VISION=${vision}/bin/maya-vision
    export INFERENIX_RT_PYTHON=${mayaPython}/bin/inkling2mini-maya-python
    export INFERENIX_RT_SERVER_PY=${runtimeAssets}/serve/server.py
    export INFERENIX_RT_TOKENIZER_TOOL=${runtimeAssets}/tools/strata_tokenizer.py
    export INFERENIX_RT_CHAT_TEMPLATE=${runtimeAssets}/tools/ik2/chat_template.jinja
    exec ${runnerPkg}/bin/inferenix-runner inkling2mini-maya "$@"
  '';
}
