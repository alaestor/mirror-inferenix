{ ... }:
{
  perSystem =
    {
      config,
      pkgs,
      ...
    }:
    let
      sdServer = config.packages.sd-server;
      qwenimage21 = (import ./launcher.nix { inherit pkgs sdServer; }).mkServe { };
    in
    {
      packages.qwenimage21 = qwenimage21;
      apps.qwenimage21 = {
        type = "app";
        program = "${qwenimage21}/bin/inferenix-qwenimage21";
        meta.description = "Serve Qwen-Image-2.1-Turbo standalone via stable-diffusion.cpp sd-server";
      };
    };
}
