{
  inputs = { nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable"; };

  outputs = { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        config = { permittedInsecurePackages = [ "python-2.7.18.8" ]; };
      };

      dockerArchive = pkgs.dockerTools.pullImage {
        imageName = "espressif/idf-rust";
        imageDigest =
          "sha256:146ab2f7674cc5d3143db651c3adbc7fbb62a736302c018bc40b2378ca584936";
        sha256 = "sha256-PN0CwOtbyuLiwiFmH9IChDRm2KmUQYEEsZI/9hfH4ik=";
        finalImageName = "espressif/idf-rust";
        finalImageTag = "all_latest";
      };

      esp_clang_version = "20.1.1_20250829";
      esp_gcc_version = "15.2.0_20250920";
    in rec {
      packages.${system} = {
        toolchain = pkgs.stdenv.mkDerivation {
          name = "toolchain";
          src = dockerArchive;
          unpackPhase = ''
            mkdir -p source
            tar -C source -xvf $src
          '';
          sourceRoot = "source";
          nativeBuildInputs = [ pkgs.autoPatchelfHook pkgs.jq ];
          buildInputs = [
            pkgs.xz
            pkgs.zlib
            pkgs.libxml2_13
            pkgs.python2
            pkgs.libudev-zero
            pkgs.stdenv.cc.cc
          ];
          buildPhase = ''
            jq -r '.[0].Layers | @tsv' < manifest.json > layers
          '';
          installPhase = ''
            mkdir -p $out
            for i in $(< layers); do
              tar -C $out -xvf "$i" home/esp/.cargo home/esp/.rustup || true
            done
            mv -t $out $out/home/esp/{.cargo,.rustup}
            rmdir $out/home/esp
            rmdir $out/home
            # make naersk happy
            ln -s .rustup/toolchains/esp/bin $out/bin
            # [ -d $out/.cargo ] && [ -d $out/.rustup ]
            echo clang version: $out/.rustup/toolchains/esp/xtensa-esp32-elf-clang/esp-*
            echo gcc version: $out/.rustup/toolchains/esp/xtensa-esp-elf/esp-*
            [ -d $out/.rustup/toolchains/esp/xtensa-esp32-elf-clang/esp-${esp_clang_version} ]
            [ -d $out/.rustup/toolchains/esp/xtensa-esp-elf/esp-${esp_gcc_version} ]
          '';
        };
        toolchain-hook = pkgs.callPackage ({ }:
          pkgs.makeSetupHook {
            name = "toolchain-hook";
            propagatedBuildInputs = [ packages.${system}.toolchain ];
            substitutions = { shell = "${pkgs.bash}/bin/bash"; };
          } (pkgs.writeScript "xtensa-path-hook.sh" ''
            export LIBCLANG_PATH="${
              packages.${system}.toolchain
            }/.rustup/toolchains/esp/xtensa-esp32-elf-clang/esp-${esp_clang_version}/esp-clang/lib"
            export PATH="${
              packages.${system}.toolchain
            }/.rustup/toolchains/esp/bin:${
              packages.${system}.toolchain
            }/.rustup/toolchains/esp/xtensa-esp-elf/esp-${esp_gcc_version}/xtensa-esp-elf/bin:$PATH"
            export RUST_SRC_PATH="$(rustc --print sysroot)/lib/rustlib/src/rust/library"
          '')) { };
        default = packages.${system}.toolchain-hook;
      };
      devShells."${system}".default = pkgs.mkShell {
        nativeBuildInputs = [
          packages.${system}.default
        ];
      };
    };
}
