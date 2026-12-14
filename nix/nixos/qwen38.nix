{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.inferenix.qwen38;
  strata = pkgs.callPackage ../../pkgs/strata/q4lite.nix (
    {
      geometry = "flash_next";
      inherit (cfg) backend gpuArch experimentalSm60;
    }
    // lib.optionalAttrs (cfg.backend == "cuda") {
      inherit (cfg) cudaPackages;
    }
  );
  sdCli = pkgs.callPackage ../../pkgs/stable-diffusion-cpp (
    {
      inherit (cfg) backend gpuArch;
    }
    // lib.optionalAttrs (cfg.backend == "cuda") {
      inherit (cfg) cudaPackages;
    }
  );
  qwen38Launcher = import ../runners/qwen38/launcher.nix {
    inherit pkgs strata;
    sdCli = if cfg.enableImages then cfg.sdCliPackage else null;
  };
  generatedEnvFile = pkgs.writeText "${cfg.unitName}.env" (
    lib.concatStringsSep "\n" (
      lib.mapAttrsToList (name: value: "${name}=${lib.escapeShellArg (toString value)}") cfg.settings
    )
    + "\n"
  );
  resolvedEnvFile = if cfg.envFile != null then cfg.envFile else generatedEnvFile;
in
{
  options.services.inferenix.qwen38 = {
    enable = lib.mkEnableOption "Qwen3.8 inference service (Niko1221 Strata flash_next)";

    autoStart = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to start the service automatically at boot (`multi-user.target`).
        Leave disabled to start and stop the model server on demand.
      '';
    };

    unitName = lib.mkOption {
      type = lib.types.str;
      default = "inferenix-qwen38";
      description = "Systemd unit name without the `.service` suffix.";
    };

    backend = lib.mkOption {
      type = lib.types.enum [
        "hip"
        "cuda"
      ];
      default = "hip";
      description = "GPU backend built when `package` is not explicitly overridden.";
    };

    gpuArch = lib.mkOption {
      type = lib.types.str;
      default = if cfg.backend == "cuda" then "89" else "gfx1100";
      defaultText = lib.literalExpression ''if config.services.inferenix.qwen38.backend == "cuda" then "89" else "gfx1100"'';
      description = "Target GPU architecture (for example `gfx1100`/`gfx1201` on HIP or `61`/`86`/`89`/`120` on CUDA).";
    };

    cudaPackages = lib.mkOption {
      type = lib.types.raw;
      default = pkgs.cudaPackages;
      defaultText = lib.literalExpression "pkgs.cudaPackages";
      description = "CUDA package set used when `backend = \"cuda\"` (use `pkgs.cudaPackages_12_8` for Pascal/Volta).";
    };

    experimentalSm60 = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Enable UnbiasedStrata's experimental Pascal/Volta (`sm_60`/`sm_61`/`sm_70`) CUDA build path.";
    };

    enableImages = lib.mkEnableOption "Qwen-Image-2.1-Turbo image generation via stable-diffusion.cpp (`sd-cli`)";

    sdCliPackage = lib.mkOption {
      type = lib.types.package;
      default = sdCli;
      defaultText = lib.literalExpression "stable-diffusion-cpp built for the selected backend and gpuArch";
      description = "Pinned `sd-cli` package used when `enableImages` is true.";
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = qwen38Launcher.mkServe { supervised = false; };
      defaultText = lib.literalExpression "qwen38 unsupervised runner built for the selected backend and gpuArch";
      description = "Unsupervised `strata-qwen38` runner package executed by the systemd service.";
    };

    preparePackage = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      default = qwen38Launcher.prepare;
      description = "Matching `strata-prepare-qwen38` package for offline pack preparation.";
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

    envFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        Path to a trusted Bash configuration file passed via `--env-file`.
        When null, a Nix-store env file is generated from `settings`.
        Do not place secrets in Nix-store env files.
      '';
    };

    settings = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.oneOf [
          lib.types.str
          lib.types.int
        ]
      );
      default = { };
      description = "Trusted Bash variable assignments (such as `INFERENIX_HOST_QWEN38`, `INFERENIX_MODEL_QWEN38`) written to the generated env file when `envFile` is null.";
    };

    resolvedEnvFile = lib.mkOption {
      type = lib.types.path;
      readOnly = true;
      default = resolvedEnvFile;
      description = "Effective env file path passed to `--env-file`.";
    };

    environment = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = "Additional environment variables passed to the systemd service (for example `STRATA_DENSE_F32 = \"1\"`).";
    };

    extraArgs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Additional CLI arguments appended after `--env-file`.";
    };

    memoryMax = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = "48G";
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
        assertion = cfg.envFile == null || cfg.settings == { };
        message = "services.inferenix.qwen38: set either envFile or settings, not both.";
      }
      {
        assertion = cfg.envFile != null || cfg.settings != { };
        message = "services.inferenix.qwen38: configure envFile or settings (at minimum INFERENIX_MODEL_QWEN38).";
      }
    ];

    users.users.inferenix = lib.mkIf (cfg.user == "inferenix") {
      isSystemUser = true;
      group = cfg.group;
    };

    users.groups.inferenix = lib.mkIf (cfg.group == "inferenix") { };

    systemd.services.${cfg.unitName} = {
      description = "InfereNix Qwen3.8 inference server";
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
            "--env-file"
            (toString resolvedEnvFile)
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
