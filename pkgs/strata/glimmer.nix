{
  lib,
  stdenv,
  fetchFromGitHub,
  cmake,
  ninja,
  python3,
  rocmPackages ? null,
  cudaPackages ? null,
  autoAddDriverRunpath ? null,
  backend ? "hip",
  gpuArch ? if backend == "cuda" then "61" else "gfx1100",
}:
assert lib.assertOneOf "backend" backend [
  "hip"
  "cuda"
];
let
  useHip = backend == "hip";
  useCuda = backend == "cuda";
  pin = builtins.fromJSON (builtins.readFile ./glimmer-source.json);
  effectiveStdenv = if useCuda then cudaPackages.backendStdenv else stdenv;
  src = fetchFromGitHub {
    inherit (pin)
      owner
      repo
      rev
      hash
      ;
  };
in
effectiveStdenv.mkDerivation {
  pname = "strata-glimmer-${backend}";
  inherit (pin) version;
  inherit src;

  sourceRoot = "source/engine/src/glimmer";

  nativeBuildInputs = [
    cmake
    ninja
    python3
  ]
  ++ lib.optionals useCuda [
    cudaPackages.cuda_nvcc
    autoAddDriverRunpath
  ];

  buildInputs =
    lib.optionals useHip [
      rocmPackages.clr
      rocmPackages.hipblas
      rocmPackages.hipblas-common
      rocmPackages.rocblas
    ]
    ++ lib.optionals useCuda [
      (cudaPackages.cccl or cudaPackages.cuda_cccl)
      cudaPackages.cuda_cudart
      cudaPackages.libcublas
    ];

  cmakeFlags = [
    "-DCMAKE_BUILD_TYPE=Release"
    "-DSTRATA_ENABLE_HIP=${if useHip then "ON" else "OFF"}"
    "-DSTRATA_ENABLE_CUDA=${if useCuda then "ON" else "OFF"}"
    "-DBUILD_TESTING=OFF"
  ]
  ++ lib.optionals useHip [
    "-DCMAKE_C_COMPILER=${rocmPackages.clr.hipClangPath}/clang"
    "-DCMAKE_CXX_COMPILER=${rocmPackages.clr.hipClangPath}/clang++"
    "-DCMAKE_HIP_COMPILER=${rocmPackages.clr.hipClangPath}/clang++"
    "-DCMAKE_HIP_ARCHITECTURES=${gpuArch}"
  ]
  ++ lib.optionals useCuda [
    "-DCMAKE_CUDA_ARCHITECTURES=${gpuArch}"
  ];

  preConfigure = lib.optionalString useHip ''
    cmakeFlagsArray+=(
      "-DCMAKE_HIP_FLAGS=-I${rocmPackages.hipblas}/include -I${rocmPackages.hipblas-common}/include"
      "-DCMAKE_CXX_FLAGS=-I${rocmPackages.hipblas}/include -I${rocmPackages.hipblas-common}/include"
    )
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 strata-glimmer "$out/bin/strata-glimmer"
    runHook postInstall
  '';

  meta = with lib; {
    description = "Standalone Muse-Glimmer inference engine from Strata (${backend})";
    homepage = "https://github.com/Niko1221/Strata";
    platforms = platforms.linux;
    mainProgram = "strata-glimmer";
  };
}
