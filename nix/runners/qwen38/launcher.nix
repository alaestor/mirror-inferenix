{
  pkgs,
  strata,
  sdCli ? null,
}:
let
  strataSrc = strata.src;
  vision = strata.vision;
  runnerPkg = import ../runner-pkg.nix { inherit pkgs; };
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
  # Keep the C++/HIP/CUDA engine source tree out of the runtime closure.
  runtimeAssets = pkgs.runCommand "qwen38-strata-assets" { } ''
    mkdir -p "$out/terminal" "$out/engine/third_party"
    cp -r ${strataSrc}/terminal/{serve,tools,strata_control,data} "$out/terminal/"
    cp -r ${strataSrc}/engine/third_party/strata-gguf-py "$out/engine/third_party/strata-gguf-py"
    cp ${strataSrc}/LICENSE "$out/LICENSE.strata"
  '';
  strataPython = pkgs.writeShellApplication {
    name = "strata-qwen38-python";
    text = ''
      export PYTHONPATH=${runtimeAssets}/terminal''${PYTHONPATH:+:$PYTHONPATH}
      ${pkgs.lib.optionalString ((strata.backend or "hip") == "cuda") ''
        if [[ -d /run/opengl-driver/lib ]]; then
          export LD_LIBRARY_PATH="''${LD_LIBRARY_PATH:+$LD_LIBRARY_PATH:}/run/opengl-driver/lib"
        fi
      ''}
      exec ${python}/bin/python3 "$@"
    '';
  };
  preflight = pkgs.writeShellApplication {
    name = "strata-qwen38-preflight";
    text = ''
      exec ${runnerPkg}/bin/inferenix-runner memory-preflight -- "$@"
    '';
  };
  prepare = pkgs.writeShellApplication {
    name = "strata-prepare-qwen38";
    text = ''
      export INFERENIX_RT_PYTHON=${strataPython}/bin/strata-qwen38-python
      export INFERENIX_RT_TOOLS_DIR=${runtimeAssets}/terminal/tools
      export INFERENIX_RT_DATA_DIR=${runtimeAssets}/terminal/data
      exec ${runnerPkg}/bin/inferenix-runner prepare-qwen38 "$@"
    '';
  };
  mkServe =
    {
      supervised ? false,
    }:
    pkgs.writeShellApplication {
      name = "strata-qwen38";
      runtimeInputs = pkgs.lib.optionals supervised [
        pkgs.systemd
      ];
      text = ''
        export INFERENIX_RT_ENGINE=${strata}/bin/strata
        export INFERENIX_RT_BACKEND=${strata.backend or "hip"}
        export INFERENIX_RT_VISION=${vision}/bin/strata-vision
        export INFERENIX_RT_PYTHON=${strataPython}/bin/strata-qwen38-python
        export INFERENIX_RT_SD_CLI=${if sdCli != null then "${sdCli}/bin/sd-cli" else ""}
        export INFERENIX_RT_SD_BACKEND=${if sdCli != null then sdCli.backend else "hip"}
        export INFERENIX_RT_SD_MISSING_HINT=${
          pkgs.lib.escapeShellArg (
            if sdCli != null then
              ""
            else
              "Enable services.inferenix.qwen38.enableImages = true (or pass sdCli to the runner)."
          )
        }
        export INFERENIX_RT_SUPERVISED=${if supervised then "1" else "0"}
        export INFERENIX_RT_SYSTEMD_MODE=nix
        export INFERENIX_RT_PREFLIGHT_CMD=${preflight}/bin/strata-qwen38-preflight
        exec ${runnerPkg}/bin/inferenix-runner qwen38 "$@"
      '';
    };
in
{
  inherit
    prepare
    mkServe
    python
    strataPython
    runtimeAssets
    ;
}
