{ pkgs, llamaServer }:
let
  runnerPkg = import ../runner-pkg.nix { inherit pkgs; };
in
pkgs.writeShellApplication {
  name = "inferenix-sovomni1mini";
  text = ''
    export INFERENIX_RT_LLAMA_SERVER=${llamaServer}/bin/llama-server
    exec ${runnerPkg}/bin/inferenix-runner sovomni1mini "$@"
  '';
}
