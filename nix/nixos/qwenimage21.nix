{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.inferenix.qwenimage21;
  sdServer = pkgs.callPackage ../../pkgs/stable-diffusion-cpp (
    {
      inherit (cfg) backend gpuArch;
    }
    // lib.optionalAttrs (cfg.backend == "cuda") {
      inherit (cfg) cudaPackages;
    }
  );
  qwenimage21Launcher = import ../runners/qwenimage21/launcher.nix {
    inherit pkgs;
    sdServer = cfg.sdServerPackage;
  };
  tomlFormat = import ./toml.nix { inherit lib pkgs; };
  generatedConfigFile = tomlFormat.generate "${cfg.unitName}.toml" (
    {
      config_version = "3.0.0";
    }
    // cfg.settings
  );
  resolvedConfigFile = if cfg.configFile != null then cfg.configFile else generatedConfigFile;
in
{
  options.services.inferenix.qwenimage21 = {
    enable = lib.mkEnableOption "Standalone Qwen-Image-2.1-Turbo image server (stable-diffusion.cpp sd-server)";

    autoStart = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to start the service automatically at boot (`multi-user.target`).
        Leave disabled to start and stop the image server on demand.
      '';
    };

    unitName = lib.mkOption {
      type = lib.types.str;
      default = "inferenix-qwenimage21";
      description = "Systemd unit name without the `.service` suffix.";
    };

    backend = lib.mkOption {
      type = lib.types.enum [
        "hip"
        "cuda"
        "cpu"
      ];
      default = "hip";
      description = "Compute backend built when `sdServerPackage` is not explicitly overridden.";
    };

    gpuArch = lib.mkOption {
      type = lib.types.str;
      default = if cfg.backend == "cuda" then "89" else "gfx1100";
      defaultText = lib.literalExpression ''if config.services.inferenix.qwenimage21.backend == "cuda" then "89" else "gfx1100"'';
      description = "Target GPU architecture (for example `gfx1100`/`gfx1201` on HIP or `61`/`86`/`89`/`120` on CUDA).";
    };

    cudaPackages = lib.mkOption {
      type = lib.types.raw;
      default = pkgs.cudaPackages;
      defaultText = lib.literalExpression "pkgs.cudaPackages";
      description = "CUDA package set used when `backend = \"cuda\"` (use `pkgs.cudaPackages_12_8` for Pascal/Volta).";
    };

    sdServerPackage = lib.mkOption {
      type = lib.types.package;
      default = sdServer;
      defaultText = lib.literalExpression "stable-diffusion-cpp built for the selected backend and gpuArch";
      description = "Pinned `stable-diffusion.cpp` package providing `sd-server`.";
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = qwenimage21Launcher.mkServe { };
      defaultText = lib.literalExpression "qwenimage21 runner built for the selected backend and gpuArch";
      description = "Standalone `inferenix-qwenimage21` runner package executed by the systemd service.";
    };

    user = lib.mkOption {
      type = lib.types.str;
      default = "inferenix";
      description = "User account under which the service runs.";
    };

    group = lib.mkOption {
      type = lib.types.str;
      default = "inferenix";
      description = "Primary group under which the service runs.";
    };

    supplementaryGroups = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "render"
        "video"
      ];
      description = "Supplementary groups granted to the service for GPU device access.";
    };

    configFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        Path to an `inferenix.toml` configuration file passed via `--config`.
        When null, a Nix-store TOML file is generated from `settings`.
        Do not place secrets in Nix-store config files.
      '';
    };

    settings = lib.mkOption {
      type = tomlFormat.type;
      default = { };
      description = "Freeform TOML configuration (matching `docs/config.md`) written to the generated config file when `configFile` is null. `config_version` defaults to `\"3.0.0\"` if omitted.";
    };

    resolvedConfigFile = lib.mkOption {
      type = lib.types.path;
      readOnly = true;
      default = resolvedConfigFile;
      description = "Effective TOML config file path passed to `--config`.";
    };

    environment = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = "Additional environment variables passed to the systemd service.";
    };

    extraArgs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Additional CLI arguments appended after `--config`.";
    };

    memoryMax = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = "24G";
      description = "Cgroup v2 `MemoryMax` limit for the service (`null` leaves it unset).";
    };

    memorySwapMax = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = "0";
      description = "Cgroup v2 `MemorySwapMax` limit for the service (`null` leaves it unset).";
    };

    serviceConfig = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      default = { };
      description = "Additional systemd `serviceConfig` attributes merged into the service unit.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.configFile == null || cfg.settings == { };
        message = "services.inferenix.qwenimage21: set either configFile or settings, not both.";
      }
      {
        assertion = cfg.configFile != null || cfg.settings != { };
        message = "services.inferenix.qwenimage21: configure configFile or settings (at minimum settings.qwenimage21.model or settings.images.model).";
      }
    ];

    users.users.inferenix = lib.mkIf (cfg.user == "inferenix") {
      isSystemUser = true;
      group = cfg.group;
    };

    users.groups.inferenix = lib.mkIf (cfg.group == "inferenix") { };

    systemd.services.${cfg.unitName} = {
      description = "InfereNix Qwen-Image-2.1-Turbo standalone image server";
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      wantedBy = lib.optionals cfg.autoStart [ "multi-user.target" ];
      inherit (cfg) environment;

      serviceConfig = {
        Type = "exec";
        User = cfg.user;
        Group = cfg.group;
        SupplementaryGroups = cfg.supplementaryGroups;
        RuntimeDirectory = cfg.unitName;
        RuntimeDirectoryMode = "0700";
        PrivateTmp = lib.mkDefault true;
        ExecStart = lib.escapeShellArgs (
          [
            (lib.getExe cfg.package)
            "--config"
            (toString resolvedConfigFile)
          ]
          ++ cfg.extraArgs
        );
        Restart = lib.mkDefault "no";
        MemoryAccounting = true;
        LimitMEMLOCK = lib.mkDefault "infinity";
      }
      // lib.optionalAttrs (cfg.memoryMax != null) {
        MemoryMax = lib.mkDefault cfg.memoryMax;
      }
      // lib.optionalAttrs (cfg.memorySwapMax != null) {
        MemorySwapMax = lib.mkDefault cfg.memorySwapMax;
      }
      // cfg.serviceConfig;
    };
  };
}
