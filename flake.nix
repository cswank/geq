{
  description = "Basic rpi pico development shell";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/master";
  inputs.flake-utils.url = "github:numtide/flake-utils";

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system: 
    let
      pico-sdk140 = with pkgs; (pico-sdk.overrideAttrs (o:
        rec {
        pname = "pico-sdk";
        version = "1.4.0";
        src = fetchFromGitHub {
          fetchSubmodules = true;
          owner = "raspberrypi";
          repo = pname;
          rev = version;
          sha256 = "sha256:1wihm752wm3mnnrqnr7vjvrlzrhpd418jgf9i5bfajri45qrl6vs";
        };
        # pico-sdk 1.4.0 predates CMake 4's removal of < 3.5 compatibility,
        # and pioasm relies on <cstdint> being included transitively
        cmakeFlags = (o.cmakeFlags or []) ++ [ "-DCMAKE_POLICY_VERSION_MINIMUM=3.5" ];
        postPatch = (o.postPatch or "") + ''
          sed -i '1i #include <cstdint>' pio_disassembler.h
        '';
        }));
      pkgs = nixpkgs.legacyPackages.${system};
    in {
        devShell = pkgs.mkShell {
          nativeBuildInputs = with pkgs; [
            pico-sdk140 
            cmake
            clang-tools
            gcc-arm-embedded
            openscad
            kicad-small
            freerouting
            python3
            librsvg      # rsvg-convert, for cad/drawings.py PDFs
            zig_0_17     # 0.17.1, for microzig 0.17.x in firmware/
            ];
          shellHook = ''
            export PICO_SDK_PATH="${pico-sdk140}/lib/pico-sdk"
            # KiCad's pcbnew bindings, for the scripts in pcb/
            export PYTHONPATH="$(grep -ao "PYTHONPATH='[^']*'" ${pkgs.kicad-small}/bin/kicad-cli | head -1 | cut -d"'" -f2)"
            # library paths, for pcb/kilib.py
            for v in KICAD10_SYMBOL_DIR KICAD10_FOOTPRINT_DIR KICAD10_TEMPLATE_DIR; do
              export $v="$(grep -ao "$v-'[^']*'" ${pkgs.kicad-small}/bin/kicad-cli | head -1 | cut -d"'" -f2)"
            done
            '';
          };
      });
}
