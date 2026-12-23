{
  lib,
  stdenv,
  fetchFromGitHub,
  cmake,
  ninja,
  rocmPackages,
  gpuArch ? "gfx1100",
}:
let
  pin = builtins.fromJSON (builtins.readFile ./nemochonk-source.json);
in
stdenv.mkDerivation {
  pname = "strata-nemochonk-hip";
  inherit (pin) version;
  src = fetchFromGitHub {
    inherit (pin)
      owner
      repo
      rev
      hash
      ;
  };
  patches = map (patch: ./patches + "/${patch}") pin.patches;
  patchFlags = [ "-p4" ]; # sourceRoot is engine/src/nemochonk
  sourceRoot = "source/engine/src/nemochonk";
  nativeBuildInputs = [
    cmake
    ninja
  ];
  buildInputs = with rocmPackages; [
    clr
    hipblas
    rocblas
  ];

  cmakeFlags = [
    "-DNEMOCHONK_HIP=ON"
    "-DCMAKE_HIP_COMPILER=${rocmPackages.clr.hipClangPath}/clang++"
    "-DCMAKE_HIP_ARCHITECTURES=${gpuArch}"
  ];
  buildPhase = ''
    runHook preBuild
    cmake --build . --target strata-nemochonk --parallel 3
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    install -Dm755 strata-nemochonk "$out/bin/strata-nemochonk"
    runHook postInstall
  '';
  meta = {
    description = "Standalone Strata NemoChonk native GGUF inference engine (HIP)";
    homepage = "https://github.com/Niko1221/Strata";
    platforms = [ "x86_64-linux" ];
    mainProgram = "strata-nemochonk";
  };
}
