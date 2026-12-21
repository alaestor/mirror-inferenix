{
  perSystem =
    { pkgs, ... }:
    let
      llamaServer = pkgs.callPackage ../../../pkgs/llama-cpp {
        sovOmniAudio = true;
      };
      runner = import ./launcher.nix { inherit pkgs llamaServer; };
    in
    {
      packages.llama-cpp-sovomni1mini = llamaServer;
      packages.sovomni1mini = runner;
      apps.sovomni1mini = {
        type = "app";
        program = "${runner}/bin/inferenix-sovomni1mini";
        meta.description = "Serve SOV-Omni-1-Mini with audio via patched llama.cpp";
      };
      checks.llama-cpp-sovomni1mini = llamaServer;
    };
}
