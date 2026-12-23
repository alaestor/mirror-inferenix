{ inputs, ... }:
let
  qwen38Module = ./qwen38.nix;
  qwen4Module = ./qwen4.nix;
  qwenimage21Module = ./qwenimage21.nix;
  sovomni1miniModule = ./sovomni1mini.nix;
in
{
  flake.nixosModules = {
    qwen38 = qwen38Module;
    qwen4 = qwen4Module;
    qwenimage21 = qwenimage21Module;
    sovomni1mini = sovomni1miniModule;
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
            qwen38 = {
              host = "100.64.0.4";
              port = 8080;
              model = "/models/qwen38-00001-of-00002.gguf";
              prepared_dir = "/packs/qwen38";
              ple_io = "direct";
            };
          };
          environment.STRATA_DENSE_F32 = "1";
        };
      };
      hipUnit = hipConfig.systemd.services.inferenix-qwen38;
      hipConfigFile = hipConfig.services.inferenix.qwen38.resolvedConfigFile;
      customCfgConfig = evalModule {
        services.inferenix.qwen38 = {
          enable = true;
          autoStart = true;
          configFile = pkgs.writeText "custom.toml" ''
            config_version = "4.0.0"
            [qwen38]
            model = "/models/custom.gguf"
          '';
          memoryMax = "52G";
        };
      };
      customUnit = customCfgConfig.systemd.services.inferenix-qwen38;
      execStartCheck = builtins.unsafeDiscardStringContext hipUnit.serviceConfig.ExecStart;
      cfgPathCheck = builtins.unsafeDiscardStringContext (toString hipConfigFile);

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
            qwen4 = {
              host = "0.0.0.0";
              port = 8080;
              model = "/models/Qwen4-35B-A3B-UD-Q6_K_XL-00001-of-00002.gguf";
              prepared_dir = "/packs/qwen4";
              mmproj = "/models/mmproj-BF16.gguf";
              kv = "int8";
              ple_io = "direct";
              allowed_hosts = [ "armatus.tailnet.0x04.cc" ];
            };
          };
        };
      };
      q4ImagesConfig = evalQwen4 {
        services.inferenix.qwen4 = {
          enable = true;
          enableImages = true;
          settings = {
            qwen4 = {
              model = "/models/Qwen4-35B-A3B-UD-Q6_K_XL-00001-of-00002.gguf";
              prepared_dir = "/packs/qwen4";
            };
            images = {
              model = "/models/qwen-image-2.1-turbo/qwen-image-2.1-turbo-Q8_0.gguf";
            };
          };
        };
      };
      q38ImagesConfig = evalModule {
        services.inferenix.qwen38 = {
          enable = true;
          enableImages = true;
          settings = {
            qwen38 = {
              model = "/models/qwen38-00001-of-00002.gguf";
              prepared_dir = "/packs/qwen38";
            };
            images = {
              model = "/models/qwen-image-2.1-turbo/qwen-image-2.1-turbo-Q8_0.gguf";
            };
          };
        };
      };
      q4Unit = q4Config.systemd.services.inferenix-qwen4;
      q4ConfigFile = q4Config.services.inferenix.qwen4.resolvedConfigFile;
      q4ExecStart = builtins.unsafeDiscardStringContext q4Unit.serviceConfig.ExecStart;
      q4CfgPath = builtins.unsafeDiscardStringContext (toString q4ConfigFile);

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
            qwenimage21 = {
              host = "0.0.0.0";
              port = 8080;
              model = "/models/qwen-image/qwen-image-2.1-turbo-Q4_K.gguf";
              vae_tiling = true;
            };
          };
        };
      };
      q21Unit = q21Config.systemd.services.inferenix-qwenimage21;
      q21ConfigFile = q21Config.services.inferenix.qwenimage21.resolvedConfigFile;
      q21ExecStart = builtins.unsafeDiscardStringContext q21Unit.serviceConfig.ExecStart;
      q21CfgPath = builtins.unsafeDiscardStringContext (toString q21ConfigFile);
      sovConfig =
        (inputs.nixpkgs.lib.nixosSystem {
          inherit system;
          modules = [
            sovomni1miniModule
            {
              services.inferenix.sovomni1mini = {
                enable = true;
                settings.sovomni1mini = {
                  model = "/models/SOV-Omni-1-Mini-UD-IQ3_S.gguf";
                  mmproj = "/models/mmproj-SOV-Omni-1-Mini-F16.gguf";
                };
              };
            }
          ];
        }).config;
      sovUnit = sovConfig.systemd.services.inferenix-sovomni1mini;
      sovConfigFile = sovConfig.services.inferenix.sovomni1mini.resolvedConfigFile;
      sovExecStart = builtins.unsafeDiscardStringContext sovUnit.serviceConfig.ExecStart;
      sovCfgPath = builtins.unsafeDiscardStringContext (toString sovConfigFile);
    in
    {
      checks.nixos-sovomni1mini-module =
        assert sovUnit.wantedBy == [ ];
        assert sovUnit.serviceConfig.Restart == "no";
        assert sovUnit.serviceConfig.MemoryMax == "48G";
        assert lib.hasInfix "--config ${sovCfgPath}" sovExecStart;
        assert sovConfig.services.inferenix.sovomni1mini.llamaServerPackage.backend == "hip";
        pkgs.runCommand "inferenix-nixos-sovomni1mini-module-check"
          {
            nativeBuildInputs = [ pkgs.python3 ];
          }
          ''
            export PYTHONPATH=${../../runner}
            python3 -c '
from inferenix.config import resolve_family_config
cfg, _, _ = resolve_family_config("sovomni1mini", "${sovConfigFile}")
assert cfg["host"] == "127.0.0.1"
assert cfg["model"] == "/models/SOV-Omni-1-Mini-UD-IQ3_S.gguf"
assert cfg["mmproj"] == "/models/mmproj-SOV-Omni-1-Mini-F16.gguf"
'
            touch "$out"
          '';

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
        assert lib.hasInfix "--config ${q4CfgPath}" q4ExecStart;
        assert q4ImagesConfig.services.inferenix.qwen4.sdCliPackage.backend == "hip";
        assert q4ImagesConfig.services.inferenix.qwen4.sdCliPackage.gpuArch == "gfx1100";
        pkgs.runCommand "inferenix-nixos-qwen4-module-check"
          {
            nativeBuildInputs = [ pkgs.python3 ];
          }
          ''
            export PYTHONPATH=${../../runner}
            python3 -c '
from inferenix.config import resolve_family_config
cfg, _, _ = resolve_family_config("qwen4", "${q4ConfigFile}")
assert cfg["host"] == "0.0.0.0"
assert cfg["kv"] == "int8"
assert cfg["mmproj"] == "/models/mmproj-BF16.gguf"
assert cfg["allowed_hosts"] == ["armatus.tailnet.0x04.cc"]
'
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
        assert lib.hasInfix "--config ${cfgPathCheck}" execStartCheck;
        assert customUnit.wantedBy == [ "multi-user.target" ];
        assert customUnit.serviceConfig.MemoryMax == "52G";
        assert customCfgConfig.users.users.inferenix.isSystemUser;
        assert q38ImagesConfig.services.inferenix.qwen38.sdCliPackage.backend == "hip";
        assert q38ImagesConfig.services.inferenix.qwen38.sdCliPackage.gpuArch == "gfx1100";
        pkgs.runCommand "inferenix-nixos-qwen38-module-check"
          {
            nativeBuildInputs = [ pkgs.python3 ];
          }
          ''
            export PYTHONPATH=${../../runner}
            python3 -c '
from inferenix.config import resolve_family_config
cfg, _, _ = resolve_family_config("qwen38", "${hipConfigFile}")
assert cfg["host"] == "100.64.0.4"
assert cfg["port"] == 8080
assert cfg["ple_io"] == "direct"
'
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
        assert lib.hasInfix "--config ${q21CfgPath}" q21ExecStart;
        assert q21Config.services.inferenix.qwenimage21.sdServerPackage.backend == "hip";
        assert q21Config.services.inferenix.qwenimage21.sdServerPackage.gpuArch == "gfx1100";
        pkgs.runCommand "inferenix-nixos-qwenimage21-module-check"
          {
            nativeBuildInputs = [ pkgs.python3 ];
          }
          ''
            export PYTHONPATH=${../../runner}
            python3 -c '
from inferenix.config import resolve_family_config
cfg, _, _ = resolve_family_config("qwenimage21", "${q21ConfigFile}")
assert cfg["host"] == "0.0.0.0"
assert cfg["port"] == 8080
assert cfg["model"] == "/models/qwen-image/qwen-image-2.1-turbo-Q4_K.gguf"
assert cfg["vae_tiling"] is True
'
            touch "$out"
          '';
    };
}
