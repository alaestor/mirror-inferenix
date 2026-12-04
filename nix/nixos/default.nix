{ inputs, ... }:
let
  qwen38Module = ./qwen38.nix;
in
{
  flake.nixosModules = {
    qwen38 = qwen38Module;
    default = qwen38Module;
  };

  perSystem =
    {
      pkgs,
      lib,
      system,
      ...
    }:
    let
      evalModule =
        module:
        (inputs.nixpkgs.lib.nixosSystem {
          inherit system;
          modules = [
            qwen38Module
            module
          ];
        }).config;
      hipConfig = evalModule {
        services.inferenix.qwen38 = {
          enable = true;
          user = "tester";
          group = "users";
          settings = {
            INFERENIX_HOST_QWEN38 = "100.64.0.4";
            INFERENIX_PORT_QWEN38 = 8080;
            INFERENIX_MODEL_QWEN38 = "/models/qwen38-00001-of-00002.gguf";
            INFERENIX_PREPARED_DIR_QWEN38 = "/packs/qwen38";
            INFERENIX_PLE_IO_QWEN38 = "direct";
          };
          environment.STRATA_DENSE_F32 = "1";
        };
      };
      hipUnit = hipConfig.systemd.services.inferenix-qwen38;
      hipEnvFile = hipConfig.services.inferenix.qwen38.resolvedEnvFile;
      customEnvConfig = evalModule {
        services.inferenix.qwen38 = {
          enable = true;
          autoStart = true;
          envFile = pkgs.writeText "custom.env" "INFERENIX_MODEL_QWEN38=/models/custom.gguf\n";
          memoryMax = "52G";
        };
      };
      customUnit = customEnvConfig.systemd.services.inferenix-qwen38;
      execStartCheck = builtins.unsafeDiscardStringContext hipUnit.serviceConfig.ExecStart;
      envPathCheck = builtins.unsafeDiscardStringContext (toString hipEnvFile);
    in
    {
      checks.nixos-qwen38-module =
        assert hipUnit.wantedBy == [ ];
        assert hipUnit.serviceConfig.Restart == "no";
        assert hipUnit.serviceConfig.User == "tester";
        assert hipUnit.serviceConfig.Group == "users";
        assert hipUnit.serviceConfig.MemoryMax == "48G";
        assert hipUnit.serviceConfig.MemorySwapMax == "0";
        assert hipUnit.serviceConfig.LimitMEMLOCK == "infinity";
        assert hipUnit.environment.STRATA_DENSE_F32 == "1";
        assert lib.hasInfix "--env-file ${envPathCheck}" execStartCheck;
        assert customUnit.wantedBy == [ "multi-user.target" ];
        assert customUnit.serviceConfig.MemoryMax == "52G";
        assert customEnvConfig.users.users.inferenix.isSystemUser;
        pkgs.runCommand "inferenix-nixos-qwen38-module-check"
          {
            nativeBuildInputs = [ pkgs.gnugrep ];
          }
          ''
            grep -Fx 'INFERENIX_HOST_QWEN38=100.64.0.4' ${hipEnvFile}
            grep -Fx 'INFERENIX_PORT_QWEN38=8080' ${hipEnvFile}
            grep -Fx 'INFERENIX_PLE_IO_QWEN38=direct' ${hipEnvFile}
            touch "$out"
          '';
    };
}
