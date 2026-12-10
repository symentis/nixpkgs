{
  aws-lc,
  cloud-hypervisor,
  cmake,
  kata-runtime,
  lib,
  openssl,
  pkg-config,
  protobuf,
  qemu_kvm,
  rustPlatform,
  stdenv,
  virtiofsd,
  zstd,
}:

let
  qemuSystemBinary =
    {
      "x86_64-linux" = "qemu-system-x86_64";
      "aarch64-linux" = "qemu-system-aarch64";
    }
    ."${stdenv.hostPlatform.system}" or (throw "Unsupported system: ${stdenv.hostPlatform.system}");

  makeFlags = [
    "PREFIX=${placeholder "out"}"
    "BINDIR=${placeholder "out"}/bin"
    "LIBC=gnu"
    "HYPERVISOR=qemu"
    "QEMUPATH=${qemu_kvm}/bin/${qemuSystemBinary}"
    "CLHPATH=${lib.getExe cloud-hypervisor}"
    "DEFVIRTIOFSDAEMON=${virtiofsd}/bin/virtiofsd"
    "PKGDATADIR=${kata-runtime.kata-images}/share/kata-containers"
  ];
in
rustPlatform.buildRustPackage {
  pname = "kata-runtime-rs";
  inherit (kata-runtime) version src;

  cargoHash = "sha256-zQ/Wt80CeLKmeVavGRirOgTgyVwNWekS9SaqZSkLpKI=";

  nativeBuildInputs = [
    cmake
    pkg-config
    protobuf
  ];
  buildInputs = [
    aws-lc
    openssl
    zstd
  ];

  dontUseCmakeConfigure = true;
  env.OPENSSL_NO_VENDOR = 1;

  cargoBuildFlags = [
    "-p"
    "runtime-rs"
  ];
  # Matches upstream Makefile for x86_64/aarch64
  buildFeatures = [
    "dragonball"
    "openvmm"
  ];

  # Generates crates/shim/src/config.rs and the configuration files
  preBuild = ''
    make -C src/runtime-rs ${toString makeFlags} static-checks-build
  '';

  postInstall = ''
    make -C src/runtime-rs ${toString makeFlags} install-configs
  '';

  # Tests need root, KVM and a container runtime
  doCheck = false;

  meta = kata-runtime.meta // {
    description = "Rust implementation of the Kata Containers runtime (containerd shim)";
    mainProgram = "containerd-shim-kata-v2";
  };
}
