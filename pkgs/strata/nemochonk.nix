{
  lib,
  stdenv,
  fetchFromGitHub,
  cmake,
  ninja,
  rocmPackages,
  gpuArch ? "gfx1100",
}:
stdenv.mkDerivation {
  pname = "strata-nemochonk-hip";
  version = "0.2.38";
  src = fetchFromGitHub {
    owner = "Niko1221";
    repo = "Strata";
    rev = "91eb3c22e7e3986030e2304a5d6c77d7672c3494";
    hash = "sha256-LBOfTqarRrdwajq1JHTo1+NvQ1fyeHc6seK2g5UcwrY=";
  };
  sourceRoot = "source/engine/src/nemochonk";
  nativeBuildInputs = [ cmake ninja ];
  buildInputs = with rocmPackages; [ clr hipblas rocblas ];

  # The native GGUF runtime supports HIP; the ncx pack runtime below it
  # still requires CUDA. Match the benchmarked standalone pilot.
  postPatch = ''
    substituteInPlace CMakeLists.txt --replace-fail \
      '# ---- ncx: .strata v3.1 pack runtime' $'return()\n# ---- ncx: .strata v3.1 pack runtime'
  '';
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
