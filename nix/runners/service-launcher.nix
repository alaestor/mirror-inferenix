{
  inputs,
  pkgs,
  system,
}:
let
  runnerPkg = import ./runner-pkg.nix { inherit pkgs; };
in
{ modelName, foregroundService }:
pkgs.writeShellApplication {
  name = "strata-${modelName}";
  runtimeInputs = [
    pkgs.nix
    pkgs.systemd
  ];
  text = ''
    exec ${runnerPkg}/bin/inferenix-runner service-dispatch \
      "strata-${modelName}.service" \
      "${if foregroundService then "1" else "0"}" \
      nix "${inputs.self}#legacyPackages.${system}.${modelName}" \
      -- "$@"
  '';
}
