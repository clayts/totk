{
  description = "Builds TotK Recomp from your own game files, and plays it";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      version = "0.5.3";
      installer = pkgs.appimageTools.extract {
        pname = "totk-setup";
        inherit version;
        src = pkgs.fetchurl {
          url = "https://github.com/valentderah/totk-pc-recomp/releases/download/v${version}/TotK-Setup-${version}-x86_64-pgo.AppImage";
          hash = "sha256-CxkqCgFPXv6i43cNME8LqvFfe1zwyEiti4KlVi3jYos=";
        };
      };
      # The installer and the game are made for ordinary Linux, so run a script
      # with its folders and libraries
      script =
        pname: text:
        pkgs.buildFHSEnv (
          pkgs.appimageTools.defaultFhsEnvArgs
          // {
            inherit pname version;
            targetPkgs = pkgs: [ pkgs.libdecor ];
            runScript = pkgs.writeShellScript pname ''
              set -e
              # Saves, settings, mods, logs and caches, and a link to the game in
              # the nix store, which keeps it from being garbage collected
              data="''${XDG_CONFIG_HOME:-$HOME/.config}/totk"
              ${text}
            '';
          }
        );
    in
    {
      packages.${system} = {
        default = script "build-totk" ''
          if [[ $# -ne 3 ]]; then
            echo "Usage: build-totk <base game> <update> <prod.keys>" >&2
            exit 2
          fi
          # It can't be built in the store, as preparing the shaders needs the
          # graphics card and a window. A build that stops carries on from here
          build="''${XDG_CACHE_HOME:-$HOME/.cache}/totk-recomp"
          mkdir -p "$build"
          # The installer's windowless mode, which is made for RecompLauncher
          # and builds in GAME_DIR
          ${installer}/python/bin/python3 -c '
          import sys
          from installer import recomplauncher

          recomplauncher.GAME_DIR = sys.argv.pop()
          sys.exit(recomplauncher.main())
          ' --launcher-prepare --base="$(realpath "$1")" --update="$(realpath "$2")" \
            --keys="$(realpath "$3")" "$build"

          echo "Copying the game to the nix store"
          rm -rf "$build/.setup-temp"
          game=$(${pkgs.nix}/bin/nix-store --add "$build")
          mkdir -p "$data"
          ${pkgs.nix}/bin/nix-store --realise "$game" --add-root "$data/game" >/dev/null
          rm -rf "$build"
          echo "Built $game"
        '';
        play = script "play-totk" ''
          if [[ ! -e $data/game ]]; then
            echo "The game isn't built yet" >&2
            exit 1
          fi
          cd "$data"
          game=$(realpath game)
          # The game keeps everything beside its program, so play a copy of that,
          # linked to the big folders it only reads. romfs is linked last, to mark
          # this build as set up
          if [[ $(readlink romfs) != "$game/romfs" ]]; then
            rm -f romfs
            for path in "$game"/*; do
              name=''${path##*/}
              case $name in
                romfs | build-cache | logs) continue ;;
                mods | profile | totk.ini) [[ ! -e $name ]] || continue ;;
              esac
              rm -rf "$name"
              case $name in
                exefs | romfs-patches* | shared-fonts) ln -s "$path" "$name" ;;
                *)
                  cp -r "$path" "$name"
                  chmod -R u+w "$name"
                  ;;
              esac
            done
            ln -s "$game/romfs" romfs
          fi
          exec ./totk
        '';
      };
    };
}
