{
  bc,
  bison,
  elfutils,
  extraConfig ? "",
  fetchurl,
  flex,
  kata-runtime,
  # Kernel version and tarball hash must be overridden together
  # must match `assets.kernel.version` in `src/versions.yaml`
  kernelVersion ? "6.18.62",
  kernelHash ? "sha256-SQp67fGzVcVl06bAUzPMzLXaggZOyka1kESKcJnX1lE=",
  lib,
  openssl,
  perl,
  stdenv,
  writeText,
  yq-go,
  zlib,
}:

let
  kernelTarball = fetchurl {
    url = "https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-${kernelVersion}.tar.xz";
    hash = kernelHash;
  };
  tarballSha256 = builtins.convertHash {
    hash = kernelTarball.outputHash;
    toHashFormat = "base16";
  };
  # Directory name of the arch in kata's config fragments
  fragmentArch =
    {
      x86_64 = "x86_64";
      aarch64 = "arm64";
    }
    .${stdenv.hostPlatform.parsed.cpu.name};
in
stdenv.mkDerivation {
  pname = "kata-kernel";
  inherit (kata-runtime) version src;

  strictDeps = true;
  nativeBuildInputs = [
    bc
    bison
    flex
    openssl
    perl
    yq-go
  ];
  buildInputs = [
    elfutils
    zlib
  ];

  dontConfigure = true;
  dontFixup = true;
  enableParallelBuilding = true;
  # Kernel build handles its own hardening
  hardeningDisable = [ "all" ];

  # Extra kernel config lines, merged strictly like the kata fragments
  postPatch = lib.optionalString (extraConfig != "") ''
    cp ${writeText "extra.conf" extraConfig} \
      tools/packaging/kernel/configs/fragments/${fragmentArch}/zz-nix-extra.conf
  '';

  buildPhase = ''
    runHook preBuild
    # Patches and fragments are per major.minor, so those must match the release
    releaseVersion=$(yq '.assets.kernel.version' versions.yaml)
    releaseVersion=''${releaseVersion#v}
    if [ "''${releaseVersion%.*}" != "${lib.versions.majorMinor kernelVersion}" ]; then
      echo "kernelVersion ${kernelVersion} does not match release kernel $releaseVersion (major.minor)" >&2
      exit 1
    fi

    patchShebangs tools/packaging
    cd tools/packaging/kernel

    # build-kernel.sh skips the download if tarball + checksum are in cwd
    cp ${kernelTarball} linux-${kernelVersion}.tar.xz
    echo "${tarballSha256}  linux-${kernelVersion}.tar.xz" > linux-${kernelVersion}.tar.xz.sha256
    chmod -R u+w .

    export HOME=$TMPDIR
    args=(-a ${stdenv.hostPlatform.parsed.cpu.name} -v ${kernelVersion})
    ./build-kernel.sh "''${args[@]}" setup < /dev/null
    ./build-kernel.sh "''${args[@]}" build
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    ./build-kernel.sh "''${args[@]}" -k "$PWD"/kata-linux-${kernelVersion}-* install
    runHook postInstall
  '';

  env = {
    DESTDIR = placeholder "out";
    PREFIX = "/";
  };

  meta = {
    description = "Linux kernel for Kata Containers guests";
    homepage = "https://github.com/kata-containers/kata-containers";
    license = lib.licenses.gpl2Only;
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
  };
}
