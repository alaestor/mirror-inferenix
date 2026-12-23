{
  perSystem =
    { pkgs, ... }:
    let
      engine = pkgs.callPackage ../../../pkgs/strata/nemochonk.nix { };
      runnerPkg = import ../runner-pkg.nix { inherit pkgs; };
      runner = pkgs.writeShellApplication {
        name = "inferenix-nemochonknano";
        text = ''
          export INFERENIX_RT_NEMOCHONK=${engine}/bin/strata-nemochonk
          exec ${runnerPkg}/bin/inferenix-runner nemochonknano "$@"
        '';
      };
    in
    {
      packages.strata-nemochonk = engine;
      packages.nemochonknano = runner;
      apps.nemochonknano = {
        type = "app";
        program = "${runner}/bin/inferenix-nemochonknano";
        meta.description = "Serve NemoChonk Nano via standalone Strata HIP";
      };
      checks.strata-nemochonk = engine;
    };
}
