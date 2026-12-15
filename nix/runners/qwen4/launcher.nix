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
  # Keep the C++/CUDA engine source tree out of the runtime closure.
  runtimeAssets = pkgs.runCommand "qwen4-strata-assets" { } ''
    mkdir -p "$out/terminal" "$out/engine/third_party"
    cp -r ${strataSrc}/terminal/{serve,tools,strata_control,data} "$out/terminal/"
    cp -r ${strataSrc}/engine/third_party/strata-gguf-py "$out/engine/third_party/strata-gguf-py"
    cp ${strataSrc}/LICENSE "$out/LICENSE.strata"
  '';
  strataPython = pkgs.writeShellApplication {
    name = "strata-qwen4-python";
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
    name = "strata-prepare-qwen4";
    extraShellCheckFlags = [ "-x" ];
    runtimeInputs = [
      pkgs.coreutils
    ];
    text = ''
      qwen4_python=${strataPython}/bin/strata-qwen4-python
      qwen4_tools=${runtimeAssets}/terminal/tools
      qwen4_data=${runtimeAssets}/terminal/data
      source ${launcherCommon}
      source ${./qwen4-inputs.sh}
      ${builtins.readFile ./qwen4-prepare.sh}
    '';
  };
  mkServe =
    {
      supervised ? false,
    }:
    pkgs.writeShellApplication {
      name = "strata-qwen4";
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
        source ${./qwen4-inputs.sh}
        qwen4_run() {
          ${
            if supervised then
              ''
                source ${serviceCommon}
                export STRATA_SERVICE_ROOT="''${STRATA_SERVICE_ROOT:-''${0%/bin/*}}"
                strata_service_run strata-qwen4.service \
                  -p "MemoryMax=$(inferenix_memory_max_value "''${STRATA_QWEN4_MEMORY_MAX:-}")" -p MemorySwapMax=0 \
                  "$@"
              ''
            else
              ''
                if [[ -n ''${STRATA_QWEN4_MEMORY_MAX:-} ]]; then
                  qwen4_warn 'INFERENIX_MEMORY_MAX applies only to the systemd launcher. Set a systemd or container memory limit instead.'
                fi
                exec "$@"
              ''
          }
        }
        qwen4_engine=${strata}/bin/strata
        qwen4_backend=${strata.backend or "hip"}
        qwen4_vision=${vision}/bin/strata-vision
        qwen4_python=${strataPython}/bin/strata-qwen4-python
        qwen4_data=${runtimeAssets}/terminal/data
        qwen4_sd_cli=${if sdCli != null then "${sdCli}/bin/sd-cli" else ""}
        qwen4_sd_backend=${if sdCli != null then sdCli.backend else "hip"}
        qwen4_sd_missing_hint=${
          pkgs.lib.escapeShellArg (
            if sdCli != null then
              ""
            else
              "Enable services.inferenix.qwen4.enableImages = true (or pass sdCli to the runner)."
          )
        }
        ${builtins.readFile ./qwen4-serve.sh}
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
