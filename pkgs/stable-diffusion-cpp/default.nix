{
  lib,
  stdenv,
  fetchFromGitHub,
  cmake,
  ninja,
  rocmPackages ? null,
  cudaPackages ? null,
  autoAddDriverRunpath ? null,
  backend ? "hip",
  gpuArch ? if backend == "cuda" then "89" else "gfx1100",
}:
assert lib.assertOneOf "backend" backend [
  "hip"
  "cuda"
  "cpu"
];
let
  useHip = backend == "hip";
  useCuda = backend == "cuda";
  rocm = rocmPackages;
  effectiveStdenv = if useCuda then cudaPackages.backendStdenv else stdenv;
  pins = builtins.fromJSON (builtins.readFile ./sources.json);
  githubSource =
    pin:
    fetchFromGitHub {
      inherit (pin)
        owner
        repo
        rev
        hash
        ;
    };
  ggmlSource = githubSource pins.ggml;
in
effectiveStdenv.mkDerivation {
  pname = "stable-diffusion-cpp-${backend}";
  inherit (pins) version;
  src = githubSource pins.upstream;
  patches = map (name: ./patches/${name}) (pins.patches or [ ]);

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
    rm -rf "$sourceRoot/ggml"
    mkdir -p "$sourceRoot/ggml"
    cp -r ${ggmlSource}/. "$sourceRoot/ggml/"
    chmod -R u+w "$sourceRoot/ggml"
  '';

  cmakeFlags = [
    "-GNinja"
    "-DCMAKE_BUILD_TYPE=Release"
    "-DFETCHCONTENT_FULLY_DISCONNECTED=ON"
    "-DSD_BUILD_EXAMPLES=ON"
    "-DSD_SERVER_BUILD_FRONTEND=OFF"
    "-DSD_WEBP=OFF"
    "-DSD_WEBM=OFF"
    "-DSD_BUILD_SHARED_LIBS=OFF"
    "-DGGML_NATIVE=OFF"
    "-DGGML_AVX2=ON"
    "-DGGML_FMA=ON"
    "-DGGML_F16C=ON"
    "-DSD_HIPBLAS=${if useHip then "ON" else "OFF"}"
    "-DSD_CUDA=${if useCuda then "ON" else "OFF"}"
  ]
  ++ lib.optionals useHip [
    "-DCMAKE_HIP_COMPILER=${rocm.clr.hipClangPath}/clang++"
    "-DCMAKE_HIP_ARCHITECTURES=${gpuArch}"
    "-DGPU_TARGETS=${gpuArch}"
    "-DAMDGPU_TARGETS=${gpuArch}"
  ]
  ++ lib.optionals useCuda [
    "-DCMAKE_CUDA_ARCHITECTURES=${gpuArch}"
  ];

  buildPhase = ''
    runHook preBuild
    jobs="$NIX_BUILD_CORES"
    if [ "$jobs" -eq 0 ] || [ "$jobs" -gt 6 ]; then jobs=6; fi
    cmake --build . --target sd-cli sd-server --parallel "$jobs"
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 bin/sd-cli "$out/bin/sd-cli"
    install -Dm755 bin/sd-server "$out/bin/sd-server"
    install -Dm644 ../LICENSE "$out/share/licenses/stable-diffusion-cpp/LICENSE"
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase =
    if useCuda then
      ''
        # autoAddDriverRunpath replaces CUDA stub paths with /run/opengl-driver/lib,
        # which does not exist in the Nix build sandbox. Verify the binaries and
        # their driver RUNPATH instead of executing them.
        for bin in sd-cli sd-server; do
          test -x "$out/bin/$bin"
          readelf -d "$out/bin/$bin" | grep -q '/run/opengl-driver/lib'
        done
      ''
    else
      ''
        "$out/bin/sd-cli" --help >/dev/null
        "$out/bin/sd-server" --help | grep -Fq -- '--model-name'
      '';

  passthru = {
    inherit backend gpuArch ggmlSource;
  };

  meta = {
    description = "Pinned stable-diffusion.cpp (sd-cli and sd-server) ${backend} backend for Qwen-Image-2.1-Turbo";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "sd-cli";
  };
}
