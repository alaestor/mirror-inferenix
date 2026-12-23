{
  perSystem =
    { pkgs, ... }:
    let
      strataGlimmer = pkgs.callPackage ../../../pkgs/strata/glimmer.nix {
        backend = "hip";
      };
      runner = import ./launcher.nix { inherit pkgs strataGlimmer; };
    in
    {
      packages.strata-glimmer = strataGlimmer;
      packages.muse15glimmer = runner;
      apps.muse15glimmer = {
        type = "app";
        program = "${runner}/bin/inferenix-muse15glimmer";
        meta.description = "Serve Muse-Glimmer 1.5 30B via standalone strata-glimmer";
      };
      checks.strata-glimmer = strataGlimmer;
    };
}
