{
  lib,
  stdenv,
  applyPatches,
  fetchFromGitHub,
  cmake,
  ninja,
  rocmPackages ? null,
  cudaPackages ? null,
  autoAddDriverRunpath ? null,
  backend ? "hip",
  geometry ? "q4_lite",
  gpuArch ? if backend == "cuda" then "89" else "gfx1100",
  experimentalSm60 ? false,
  diagnosticsOnly ? false,
}:
assert lib.assertOneOf "backend" backend [
  "hip"
  "cuda"
];
assert lib.assertOneOf "geometry" geometry [
  "q4_lite"
  "flash_next"
];
let
  useHip = backend == "hip";
  useCuda = backend == "cuda";
  isQ4Lite = geometry == "q4_lite";
  geometrySlug = if isQ4Lite then "q4lite" else "flash";
  targets = if diagnosticsOnly then "strata-device native_expert_parity" else "strata";
  rocm = rocmPackages;
  effectiveStdenv = if useCuda then cudaPackages.backendStdenv else stdenv;
  pin = builtins.fromJSON (builtins.readFile ./q4lite-source.json);
  rawSrc = fetchFromGitHub {
    inherit (pin)
      owner
      repo
      rev
      hash
      ;
  };
  patchFiles = map (patch: ./patches + "/${patch}") (pin.patches or [ ]);
  src =
    if patchFiles == [ ] then
      rawSrc
    else
      applyPatches {
        name = "source";
        src = rawSrc;
        patches = patchFiles;
      };
  vision = stdenv.mkDerivation {
    pname = "strata-vision-cpu";
    inherit (pin) version;
    inherit src;
    sourceRoot = "source/terminal/tools/vision";

    nativeBuildInputs = [
      cmake
      ninja
    ];

    cmakeFlags = [
      "-GNinja"
      "-DCMAKE_BUILD_TYPE=Release"
      "-DSTRATA_PORTABLE=ON"
    ];

    buildPhase = ''
      runHook preBuild
      jobs="$NIX_BUILD_CORES"
      if [ "$jobs" -eq 0 ] || [ "$jobs" -gt 8 ]; then jobs=8; fi
      cmake --build . --target strata-vision --parallel "$jobs"
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      install -Dm755 bin/strata-vision "$out/bin/strata-vision"
      install -Dm644 ${src}/LICENSE "$out/share/licenses/strata-vision/LICENSE"
      runHook postInstall
    '';

    meta = {
      description = "Niko1221's standalone CPU vision encoder for Strata (Qwen vision tower)";
      license = lib.licenses.mit;
      platforms = [ "x86_64-linux" ];
      mainProgram = "strata-vision";
    };
  };
in
effectiveStdenv.mkDerivation {
  pname = "strata-${geometrySlug}${lib.optionalString diagnosticsOnly "-diagnostics"}-${backend}";
  inherit (pin) version;
  inherit src;
  sourceRoot = "source/engine";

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

  cmakeFlags = [
    "-GNinja"
    "-DCMAKE_BUILD_TYPE=Release"
    "-DSTRATA_ENABLE_HIP=${if useHip then "ON" else "OFF"}"
    "-DSTRATA_ENABLE_CUDA=${if useCuda then "ON" else "OFF"}"
    "-DSTRATA_NATIVE_EXPERTS=ON"
    # Only the parity diagnostic needs the vendored ggml reference kernels.
    "-DSTRATA_BUILD_TESTS=${if diagnosticsOnly then "ON" else "OFF"}"
    "-DSTRATA_PORTABLE=ON"
    "-DSTRATA_GEOMETRY=${geometry}"
    "-DSTRATA_Q6K_EXPERTS=ON"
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
    if [ "$jobs" -eq 0 ] || [ "$jobs" -gt 6 ]; then jobs=6; fi
    cmake --build . --target ${targets} --parallel "$jobs"
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 -t "$out/bin" ${targets}
    for so in *.so; do
      if [ -f "$so" ]; then
        install -Dm755 "$so" "$out/bin/$so"
      fi
    done
    install -Dm644 ${src}/LICENSE "$out/share/licenses/strata-${geometrySlug}/LICENSE"
    runHook postInstall
  '';

  passthru = {
    inherit src vision backend;
  };

  meta = {
    description = "Niko1221's Strata ${
      if isQ4Lite then "q4_lite (Qwen4-35B-A3B)" else "flash_next (Qwen3.8-Flash-Next)"
    } ${if useCuda then "CUDA" else "HIP"} engine";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = if diagnosticsOnly then "strata-device" else "strata";
  };
}
