{
  pkgs,
  strata,
  sdCli ? null,
}:
let
  strataSrc = strata.src;
  vision = strata.vision;
  launcherCommon = ../launcher-common.sh;
  serviceCommon = ../service-launcher.sh;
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
  prepare = pkgs.writeShellApplication {
    name = "strata-prepare-qwen38";
    extraShellCheckFlags = [ "-x" ];
    runtimeInputs = [
      pkgs.coreutils
    ];
    text = ''
      qwen38_python=${strataPython}/bin/strata-qwen38-python
      qwen38_pack_tools=${runtimeAssets}/terminal/tools
      qwen38_pack_data=${runtimeAssets}/terminal/data
      source ${launcherCommon}
      source ${./qwen38-inputs.sh}
      ${builtins.readFile ./qwen38-prepare.sh}
    '';
  };
  mkServe =
    {
      supervised ? false,
    }:
    pkgs.writeShellApplication {
      name = "strata-qwen38";
      extraShellCheckFlags = [ "-x" ];
      runtimeInputs = [
        pkgs.coreutils
        pkgs.jq
      ]
      ++ pkgs.lib.optionals supervised [
        pkgs.systemd
        pkgs.nix
      ];
      text = ''
        source ${launcherCommon}
        source ${./qwen38-inputs.sh}
        qwen38_run() {
          ${
            if supervised then
              ''
                source ${serviceCommon}
                export STRATA_SERVICE_ROOT="''${STRATA_SERVICE_ROOT:-''${0%/bin/*}}"
                strata_service_run strata-qwen38.service \
                  -p "MemoryMax=$(inferenix_memory_max_value "''${STRATA_QWEN38_MEMORY_MAX:-}")" -p MemorySwapMax=0 \
                  ${pkgs.bash}/bin/bash ${./memory-preflight.sh} "$@"
              ''
            else
              ''
                if [[ -n ''${STRATA_QWEN38_MEMORY_MAX:-} ]]; then
                  qwen38_warn 'INFERENIX_MEMORY_MAX applies only to the systemd launcher. Set a systemd or cgroup memory limit instead.'
                fi
                exec "$@"
              ''
          }
        }
        qwen38_engine=${strata}/bin/strata
        qwen38_backend=${strata.backend or "hip"}
        qwen38_vision=${vision}/bin/strata-vision
        qwen38_python=${strataPython}/bin/strata-qwen38-python
        qwen38_sd_cli=${if sdCli != null then "${sdCli}/bin/sd-cli" else ""}
        qwen38_sd_backend=${if sdCli != null then sdCli.backend else "hip"}
        qwen38_sd_missing_hint=${
          pkgs.lib.escapeShellArg (
            if sdCli != null then
              ""
            else
              "Enable services.inferenix.qwen38.enableImages = true (or pass sdCli to the runner)."
          )
        }
        ${builtins.readFile ./qwen38-serve.sh}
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
