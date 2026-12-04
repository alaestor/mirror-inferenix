{
  lib,
  stdenv,
  fetchFromGitHub,
  cmake,
  ninja,
  rocmPackages ? null,
  cudaPackages ? null,
  autoAddDriverRunpath ? null,
  frontendOnly ? false,
  backend ? "hip",
  gpuArch ? if backend == "cuda" then "89" else "gfx1100",
  experimentalSm60 ? false,
}:
assert lib.assertOneOf "backend" backend [ "hip" "cuda" ];
let
  useHip = !frontendOnly && backend == "hip";
  useCuda = !frontendOnly && backend == "cuda";
  rocm = rocmPackages;
  effectiveStdenv = if useCuda then cudaPackages.backendStdenv else stdenv;
  pins = builtins.fromJSON (builtins.readFile ./sources.json);
  githubSource = pin: fetchFromGitHub { inherit (pin) owner repo rev hash; };
  llamaSource = githubSource pins.llama;
  targets = [
    "unbiased-strata"
  ]
  ++ lib.optionals (!frontendOnly) [
    "strata"
    "strata-poly"
    "strata-device"
    "native_expert_parity"
  ];
in
effectiveStdenv.mkDerivation {
  pname =
    if frontendOnly then
      "unbiased-strata-frontend"
    else if useCuda then
      "unbiased-strata-cuda"
    else
      "unbiased-strata-hip";
  inherit (pins) version;
  src = githubSource pins.upstream;

  patches = map (patch: ./patches + "/${patch}") pins.patches;
  nativeBuildInputs = [
    cmake
    ninja
  ]
  ++ lib.optionals useCuda [
    cudaPackages.cuda_nvcc
    autoAddDriverRunpath
  ];
  buildInputs =
    lib.optionals useHip [
      rocm.clr
      rocm.hipblas
      rocm.rocblas
    ]
    ++ lib.optionals useCuda [
      (cudaPackages.cccl or cudaPackages.cuda_cccl)
      cudaPackages.cuda_cudart
      cudaPackages.libcublas
    ];

  postUnpack = ''
    mkdir -p "$sourceRoot/third_party/llama.cpp"
    cp -r ${llamaSource}/. "$sourceRoot/third_party/llama.cpp/"
    chmod -R u+w "$sourceRoot/third_party/llama.cpp"
  '';
  cmakeFlags = [
    "-DSTRATA_ENABLE_HIP=${if useHip then "ON" else "OFF"}"
    "-DSTRATA_ENABLE_CUDA=${if useCuda then "ON" else "OFF"}"
    "-DSTRATA_BUILD_TESTS=OFF"
    "-DSTRATA_PORTABLE=ON"
  ]
  ++ lib.optionals useHip [
    "-DCMAKE_HIP_COMPILER=${rocm.clr.hipClangPath}/clang++"
    "-DCMAKE_HIP_ARCHITECTURES=${gpuArch}"
  ]
  ++ lib.optionals useCuda (
    [
      "-DCMAKE_CUDA_ARCHITECTURES=${gpuArch}"
    ]
    ++ lib.optional experimentalSm60 "-DSTRATA_EXPERIMENTAL_SM60=ON"
  );
  buildPhase = ''
    runHook preBuild
    jobs="$NIX_BUILD_CORES"
    if [ "$jobs" -eq 0 ] || [ "$jobs" -gt 4 ]; then jobs=4; fi
    cmake --build . --target ${lib.escapeShellArgs targets} --parallel "$jobs"
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    for target in ${lib.escapeShellArgs targets}; do
      install -Dm755 "$target" "$out/bin/$target"
    done
    if [ -f libstrata_kq.so ]; then
      install -Dm755 libstrata_kq.so "$out/bin/libstrata_kq.so"
    fi
    runHook postInstall
  '';
  passthru = { inherit llamaSource; };
  meta = {
    description = "UnbiasedStrata C++ API server${
      if useCuda then
        " and CUDA engines"
      else if useHip then
        " and HIP engines"
      else
        ""
    }";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "unbiased-strata";
  };
}
