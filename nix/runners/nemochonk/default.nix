{
  perSystem =
    { pkgs, ... }:
    let
      engine = pkgs.callPackage ../../../pkgs/strata/nemochonk.nix { };
      runnerPkg = import ../runner-pkg.nix { inherit pkgs; };
      runner = pkgs.writeShellApplication {
        name = "inferenix-nemochonk";
        text = ''
          export INFERENIX_RT_NEMOCHONK=${engine}/bin/strata-nemochonk
          exec ${runnerPkg}/bin/inferenix-runner nemochonk "$@"
        '';
      };
    in
    {
      packages.strata-nemochonk = engine;
      packages.nemochonk = runner;
      apps.nemochonk = {
        type = "app";
        program = "${runner}/bin/inferenix-nemochonk";
        meta.description = "Serve NemoChonk Nano via standalone Strata HIP";
      };
      checks.strata-nemochonk = engine;
    };
}
