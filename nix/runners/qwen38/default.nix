{ inputs, ... }:
{
  perSystem =
    {
      config,
      pkgs,
      system,
      ...
    }:
    let
      rocm = pkgs.rocmPackages;
      strata = config.packages.strata-flash;
      sdCli = config.packages.sd-cli;
      packSource = strata.src;
      qwen38 = import ./launcher.nix { inherit pkgs strata sdCli; };
      inherit (qwen38) python;
      mkServiceLauncher = import ../service-launcher.nix { inherit inputs pkgs system; };
      qwen38Launcher = mkServiceLauncher {
        modelName = "qwen38";
        foregroundService = true;
      };
      prepareQwen38 = qwen38.prepare;
      serveQwen38 = qwen38.mkServe { supervised = true; };
    in
    {
      packages = {
        prepare-qwen38 = prepareQwen38;
        qwen38 = qwen38Launcher;
      };
      apps.prepare-qwen38 = {
        type = "app";
        program = "${prepareQwen38}/bin/strata-prepare-qwen38";
        meta.description = "Prepare Qwen3.8 packs from local model and draft inputs";
      };
      apps.qwen38 = {
        type = "app";
        program = "${qwen38Launcher}/bin/strata-qwen38";
        meta.description = "Serve Qwen3.8 via Strata flash_next from local weights and prepared packs";
      };
      legacyPackages.qwen38 = serveQwen38;
      # Both Qwen runners use this HTTP frontend. Exercise it with the packaged
      # Python environment and upstream's mock engine, without model weights.
      checks.frontend = pkgs.runCommand "strata-frontend-tests" { } ''
        ${qwen38.strataPython}/bin/strata-qwen38-python -m unittest serve.test_model_card_sampling serve.test_images
        touch "$out"
      '';
      checks.pack-validation =
        pkgs.runCommand "strata-pack-validation-tests"
          {
            nativeBuildInputs = [ python ];
            PYTHONPATH = "${packSource}/terminal";
          }
          ''
            python -m unittest discover -s ${packSource}/terminal/tools -p test_iq_pack.py
            touch "$out"
          '';
      devShells.default = pkgs.mkShell {
        packages = [
          pkgs.cmake
          pkgs.ninja
          python
          rocm.clr
          rocm.hipblas
          rocm.rocblas
        ];
        STRATA_GGUF_PY = "${packSource}/engine/third_party/strata-gguf-py";
      };
    };
}
