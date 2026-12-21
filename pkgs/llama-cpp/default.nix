{
  lib,
  stdenv,
  fetchFromGitHub,
  cmake,
  ninja,
  rocmPackages,
  cudaPackages ? null,
  autoAddDriverRunpath ? null,
  backend ? "hip",
  gpuArch ? if backend == "cuda" then "89" else "gfx1100",
  sovOmniAudio ? false,
}:
assert lib.assertOneOf "backend" backend [
  "hip"
  "cuda"
  "cpu"
];
let
  useHip = backend == "hip";
  useCuda = backend == "cuda";
  rev = "e0c4891475aa1cf0d8e6cf25dab2df468d429bff";
  effectiveStdenv = if useCuda then cudaPackages.backendStdenv else stdenv;
in
effectiveStdenv.mkDerivation {
  pname = "llama-cpp-${backend}";
  version = "e0c4891";

  src = fetchFromGitHub {
    owner = "ggml-org";
    repo = "llama.cpp";
    inherit rev;
    hash = "sha256-r75PhgtJjIaHFMn3BoloIf7t05+JkR7l7D2iSVdVNF0=";
  };
  patches = lib.optionals sovOmniAudio [ ./patches/sov-omni-audio.patch ];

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
      rocmPackages.clr
      rocmPackages.hipblas
      rocmPackages.rocblas
    ]
    ++ lib.optionals useCuda [
      (cudaPackages.cccl or cudaPackages.cuda_cccl)
      cudaPackages.cuda_cudart
      cudaPackages.libcublas
    ];

  cmakeFlags = [
    "-DCMAKE_BUILD_TYPE=Release"
    "-DFETCHCONTENT_FULLY_DISCONNECTED=ON"
    "-DBUILD_SHARED_LIBS=OFF"
    "-DGGML_NATIVE=OFF"
    "-DGGML_AVX2=ON"
    "-DGGML_FMA=ON"
    "-DGGML_F16C=ON"
    "-DLLAMA_BUILD_SERVER=ON"
    "-DLLAMA_BUILD_APP=OFF"
    "-DLLAMA_BUILD_EXAMPLES=OFF"
    "-DLLAMA_BUILD_TESTS=ON"
    "-DLLAMA_BUILD_UI=OFF"
    "-DLLAMA_USE_PREBUILT_UI=OFF"
    "-DLLAMA_CONNECT=OFF"
    "-DLLAMA_SUBPROCESS=OFF"
    "-DLLAMA_OPENSSL=OFF"
    "-DLLAMA_BUILD_IS_DEV=OFF"
    "-DLLAMA_BUILD_COMMIT=e0c4891"
    (lib.cmakeBool "GGML_HIP" useHip)
    (lib.cmakeBool "GGML_CUDA" useCuda)
  ]
  ++ lib.optionals useHip [
    "-DCMAKE_HIP_COMPILER=${rocmPackages.clr.hipClangPath}/clang++"
    "-DCMAKE_HIP_ARCHITECTURES=${gpuArch}"
  ]
  ++ lib.optionals useCuda [
    "-DCMAKE_CUDA_ARCHITECTURES=${gpuArch}"
  ];

  buildPhase = ''
    runHook preBuild
    jobs="$NIX_BUILD_CORES"
    if [ "$jobs" -eq 0 ] || [ "$jobs" -gt 6 ]; then jobs=6; fi
    cmake --build . --parallel "$jobs" --target llama-server test-mtmd-model
    runHook postBuild
  '';

  # The synthetic projector test exercises embedding counts without weights.
  # CUDA binaries need the host driver, which is unavailable in the sandbox.
  doCheck = !useCuda && sovOmniAudio;
  checkPhase = ''
    runHook preCheck
    bin/test-mtmd-model -p '^ultravox$' -v | tee test-ultravox.log
    grep -F '1 OK, 0 FAIL, 0 TODO, 0 not covered' test-ultravox.log
    runHook postCheck
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 bin/llama-server "$out/bin/llama-server"
    install -Dm644 ../LICENSE "$out/share/licenses/llama-cpp/LICENSE"
    runHook postInstall
  '';

  passthru = { inherit backend gpuArch; };
  meta = {
    description = "Pinned llama.cpp server (${backend})";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "llama-server";
  };
}
