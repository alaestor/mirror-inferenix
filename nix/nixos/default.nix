{ inputs, ... }:
let
  qwen38Module = ./qwen38.nix;
  qwen4Module = ./qwen4.nix;
  qwenimage21Module = ./qwenimage21.nix;
in
{
  flake.nixosModules = {
    qwen38 = qwen38Module;
    qwen4 = qwen4Module;
    qwenimage21 = qwenimage21Module;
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

      evalQwen4 =
        module:
        (inputs.nixpkgs.lib.nixosSystem {
          inherit system;
          modules = [
            qwen4Module
            module
          ];
        }).config;
      q4Config = evalQwen4 {
        services.inferenix.qwen4 = {
          enable = true;
          user = "tester";
          group = "users";
          settings = {
            INFERENIX_HOST_QWEN4 = "0.0.0.0";
            INFERENIX_PORT_QWEN4 = 8080;
            INFERENIX_MODEL_QWEN4 = "/models/Qwen4-35B-A3B-UD-Q6_K_XL-00001-of-00002.gguf";
            INFERENIX_PREPARED_DIR_QWEN4 = "/packs/qwen4";
            INFERENIX_MMPROJ_QWEN4 = "/models/mmproj-BF16.gguf";
            INFERENIX_KV_QWEN4 = "int8";
            INFERENIX_PLE_IO_QWEN4 = "direct";
            INFERENIX_ALLOWED_HOSTS_QWEN4 = "armatus.tailnet.0x04.cc";
          };
        };
      };
      q4ImagesConfig = evalQwen4 {
        services.inferenix.qwen4 = {
          enable = true;
          enableImages = true;
          settings = {
            INFERENIX_MODEL_QWEN4 = "/models/Qwen4-35B-A3B-UD-Q6_K_XL-00001-of-00002.gguf";
            INFERENIX_PREPARED_DIR_QWEN4 = "/packs/qwen4";
            INFERENIX_IMAGE_MODEL = "/models/qwen-image-2.1-turbo/qwen-image-2.1-turbo-Q8_0.gguf";
          };
        };
      };
      q38ImagesConfig = evalModule {
        services.inferenix.qwen38 = {
          enable = true;
          enableImages = true;
          settings = {
            INFERENIX_MODEL_QWEN38 = "/models/qwen38-00001-of-00002.gguf";
            INFERENIX_PREPARED_DIR_QWEN38 = "/packs/qwen38";
            INFERENIX_IMAGE_MODEL = "/models/qwen-image-2.1-turbo/qwen-image-2.1-turbo-Q8_0.gguf";
          };
        };
      };
      q4Unit = q4Config.systemd.services.inferenix-qwen4;
      q4EnvFile = q4Config.services.inferenix.qwen4.resolvedEnvFile;
      q4ExecStart = builtins.unsafeDiscardStringContext q4Unit.serviceConfig.ExecStart;
      q4EnvPath = builtins.unsafeDiscardStringContext (toString q4EnvFile);

      evalQwenImage21 =
        module:
        (inputs.nixpkgs.lib.nixosSystem {
          inherit system;
          modules = [
            qwenimage21Module
            module
          ];
        }).config;
      q21Config = evalQwenImage21 {
        services.inferenix.qwenimage21 = {
          enable = true;
          user = "tester";
          group = "users";
          settings = {
            INFERENIX_HOST_QWENIMAGE21 = "0.0.0.0";
            INFERENIX_PORT_QWENIMAGE21 = 8080;
            INFERENIX_IMAGE_MODEL_QWENIMAGE21 = "/models/qwen-image/qwen-image-2.1-turbo-Q4_K.gguf";
            INFERENIX_IMAGE_VAE_TILING_QWENIMAGE21 = 1;
          };
        };
      };
      q21Unit = q21Config.systemd.services.inferenix-qwenimage21;
      q21EnvFile = q21Config.services.inferenix.qwenimage21.resolvedEnvFile;
      q21ExecStart = builtins.unsafeDiscardStringContext q21Unit.serviceConfig.ExecStart;
      q21EnvPath = builtins.unsafeDiscardStringContext (toString q21EnvFile);
    in
    {
      checks.nixos-qwen4-module =
        assert q4Unit.wantedBy == [ ];
        assert q4Unit.serviceConfig.Restart == "no";
        assert q4Unit.serviceConfig.User == "tester";
        assert q4Unit.serviceConfig.Group == "users";
        assert q4Unit.serviceConfig.MemoryMax == "48G";
        assert q4Unit.serviceConfig.MemorySwapMax == "0";
        assert q4Unit.serviceConfig.LimitMEMLOCK == "infinity";
        assert q4Unit.serviceConfig.RuntimeDirectory == "inferenix-qwen4";
        assert q4Unit.serviceConfig.PrivateTmp == true;
        assert lib.hasInfix "--env-file ${q4EnvPath}" q4ExecStart;
        assert q4ImagesConfig.services.inferenix.qwen4.sdCliPackage.backend == "hip";
        assert q4ImagesConfig.services.inferenix.qwen4.sdCliPackage.gpuArch == "gfx1100";
        pkgs.runCommand "inferenix-nixos-qwen4-module-check"
          {
            nativeBuildInputs = [ pkgs.gnugrep ];
          }
          ''
            grep -Fx 'INFERENIX_HOST_QWEN4=0.0.0.0' ${q4EnvFile}
            grep -Fx 'INFERENIX_KV_QWEN4=int8' ${q4EnvFile}
            grep -Fx 'INFERENIX_MMPROJ_QWEN4=/models/mmproj-BF16.gguf' ${q4EnvFile}
            grep -Fx 'INFERENIX_ALLOWED_HOSTS_QWEN4=armatus.tailnet.0x04.cc' ${q4EnvFile}
            touch "$out"
          '';

      checks.nixos-qwen38-module =
        assert hipUnit.wantedBy == [ ];
        assert hipUnit.serviceConfig.Restart == "no";
        assert hipUnit.serviceConfig.User == "tester";
        assert hipUnit.serviceConfig.Group == "users";
        assert hipUnit.serviceConfig.MemoryMax == "48G";
        assert hipUnit.serviceConfig.MemorySwapMax == "0";
        assert hipUnit.serviceConfig.LimitMEMLOCK == "infinity";
        assert hipUnit.serviceConfig.RuntimeDirectory == "inferenix-qwen38";
        assert hipUnit.serviceConfig.PrivateTmp == true;
        assert hipUnit.environment.STRATA_DENSE_F32 == "1";
        assert lib.hasInfix "--env-file ${envPathCheck}" execStartCheck;
        assert customUnit.wantedBy == [ "multi-user.target" ];
        assert customUnit.serviceConfig.MemoryMax == "52G";
        assert customEnvConfig.users.users.inferenix.isSystemUser;
        assert q38ImagesConfig.services.inferenix.qwen38.sdCliPackage.backend == "hip";
        assert q38ImagesConfig.services.inferenix.qwen38.sdCliPackage.gpuArch == "gfx1100";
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

      checks.nixos-qwenimage21-module =
        assert q21Unit.wantedBy == [ ];
        assert q21Unit.serviceConfig.Restart == "no";
        assert q21Unit.serviceConfig.User == "tester";
        assert q21Unit.serviceConfig.Group == "users";
        assert q21Unit.serviceConfig.MemoryMax == "24G";
        assert q21Unit.serviceConfig.MemorySwapMax == "0";
        assert q21Unit.serviceConfig.LimitMEMLOCK == "infinity";
        assert q21Unit.serviceConfig.RuntimeDirectory == "inferenix-qwenimage21";
        assert q21Unit.serviceConfig.PrivateTmp == true;
        assert lib.hasInfix "--env-file ${q21EnvPath}" q21ExecStart;
        assert q21Config.services.inferenix.qwenimage21.sdServerPackage.backend == "hip";
        assert q21Config.services.inferenix.qwenimage21.sdServerPackage.gpuArch == "gfx1100";
        pkgs.runCommand "inferenix-nixos-qwenimage21-module-check"
          {
            nativeBuildInputs = [ pkgs.gnugrep ];
          }
          ''
            grep -Fx 'INFERENIX_HOST_QWENIMAGE21=0.0.0.0' ${q21EnvFile}
            grep -Fx 'INFERENIX_PORT_QWENIMAGE21=8080' ${q21EnvFile}
            grep -Fx 'INFERENIX_IMAGE_MODEL_QWENIMAGE21=/models/qwen-image/qwen-image-2.1-turbo-Q4_K.gguf' ${q21EnvFile}
            grep -Fx 'INFERENIX_IMAGE_VAE_TILING_QWENIMAGE21=1' ${q21EnvFile}
            touch "$out"
          '';
    };
}
