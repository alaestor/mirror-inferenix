{
  lib,
  stdenv,
  runCommand,
  fetchFromGitHub,
  cmake,
  ninja,
  rocmPackages,
  gpuArch ? "gfx1100",
}:
let
  rocm = rocmPackages;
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
  llamaSource = githubSource pins.llama;
  llamaVisionSource = githubSource pins.llamaVision;
  patchFiles = map (patch: ./patches + "/${patch}") pins.patches;
  patchedSrc = runCommand "maya-ik2-src-${pins.version}" { } ''
    cp -r ${githubSource pins.upstream} "$out"
    chmod -R u+w "$out"
    for patchFile in ${lib.escapeShellArgs patchFiles}; do
      patch --batch --forward --fuzz=0 -p1 -d "$out" -i "$patchFile"
    done
  '';
  vision = stdenv.mkDerivation {
    pname = "maya-vision-cpu";
    inherit (pins) version;
    src = patchedSrc;
    sourceRoot = "${patchedSrc.name}/tools/vision";

    nativeBuildInputs = [
      cmake
      ninja
    ];

    cmakeFlags = [
      "-GNinja"
      "-DCMAKE_BUILD_TYPE=Release"
      "-DLLAMA_DIR=${llamaVisionSource}"
      "-DSTRATA_VISION_CUDA=OFF"
      "-DSTRATA_VISION_HIP=OFF"
      "-DSTRATA_PORTABLE=ON"
    ];

    buildPhase = ''
      runHook preBuild
      jobs="$NIX_BUILD_CORES"
      if [ "$jobs" -eq 0 ] || [ "$jobs" -gt 8 ]; then jobs=8; fi
      cmake --build . --target maya-vision --parallel "$jobs"
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      install -Dm755 bin/maya-vision "$out/bin/maya-vision"
      install -Dm644 "${patchedSrc}/LICENSE" "$out/share/licenses/maya-vision/LICENSE"
      runHook postInstall
    '';

    meta = {
      description = "CPU vision encoder (llama.cpp mtmd) for Maya Inkling 2 Mini";
      license = lib.licenses.mit;
      platforms = [ "x86_64-linux" ];
      mainProgram = "maya-vision";
    };
  };
in
stdenv.mkDerivation {
  pname = "maya-ik2-hip";
  inherit (pins) version;
  src = patchedSrc;

  nativeBuildInputs = [
    cmake
    ninja
  ];

  buildInputs = [
    rocm.clr
    rocm.hipblas
    rocm.rocblas
  ];

  cmakeFlags = [
    "-DFETCHCONTENT_FULLY_DISCONNECTED=ON"
    "-DSTRATA_ENABLE_HIP=ON"
    "-DSTRATA_ENABLE_CUDA=OFF"
    "-DSTRATA_HIP_IK2_SPIKE=ON"
    "-DSTRATA_NATIVE_EXPERTS=ON"
    "-DSTRATA_PREFILL_MMQ=ON"
    "-DSTRATA_GGML_DIR=${llamaSource}"
    "-DSTRATA_BUILD_TESTS=OFF"
    "-DSTRATA_PORTABLE=ON"
    "-DCMAKE_HIP_COMPILER=${rocm.clr.hipClangPath}/clang++"
    "-DCMAKE_HIP_ARCHITECTURES=${gpuArch}"
  ];

  buildPhase = ''
    runHook preBuild
    jobs="$NIX_BUILD_CORES"
    if [ "$jobs" -eq 0 ] || [ "$jobs" -gt 4 ]; then jobs=4; fi
    cmake --build . --target maya-ik2 --parallel "$jobs"
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 maya-ik2 "$out/bin/maya-ik2"
    install -Dm644 ../LICENSE "$out/share/licenses/maya-ik2/LICENSE"
    runHook postInstall
  '';

  passthru = { inherit llamaSource llamaVisionSource vision; };

  meta = {
    description = "Experimental Maya Inkling 2 Mini HIP engine (PR #25)";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "maya-ik2";
  };
}
