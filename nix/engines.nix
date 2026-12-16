{
  perSystem =
    { pkgs, ... }:
    let
      q4lite = pkgs.callPackage ../pkgs/strata/q4lite.nix { };
      flash = pkgs.callPackage ../pkgs/strata/q4lite.nix { geometry = "flash_next"; };
      sdCli = pkgs.callPackage ../pkgs/stable-diffusion-cpp { };
      gpuCheck = pkgs.writeShellApplication {
        name = "strata-check-gpu";
        runtimeInputs = [ (flash.override { diagnosticsOnly = true; }) ];
        text = ''
          strata-device
          for pair in q4_K/q5_1 q5_K/q5_1 q6_K/q5_1; do
            native_expert_parity --synthetic "$pair"
          done
        '';
      };
    in
    {
      packages = {
        strata-q4lite = q4lite;
        strata-flash = flash;
        strata-vision = q4lite.vision;
        sd-cli = sdCli;
        sd-server = sdCli;
      };
      apps.check-gpu = {
        type = "app";
        program = "${gpuCheck}/bin/strata-check-gpu";
        meta.description = "Run the AMD device and synthetic expert parity diagnostics";
      };
      formatter = pkgs.nixfmt;
      checks = {
        strata-flash = flash;
        strata-q4lite = q4lite;
        strata-vision = q4lite.vision;
        strata-gpu-diagnostics = gpuCheck;
      };
    };
}
