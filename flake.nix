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
              # The built game, which playing doesn't change
              game="''${XDG_DATA_HOME:-$HOME/.local/share}/totk"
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
          mkdir -p "$game"
          # The installer's windowless mode, which is made for RecompLauncher
          # and builds in GAME_DIR
          exec ${installer}/python/bin/python3 -c '
          import sys
          from installer import recomplauncher

          recomplauncher.GAME_DIR = sys.argv.pop()
          sys.exit(recomplauncher.main())
          ' --launcher-prepare --base="$(realpath "$1")" --update="$(realpath "$2")" \
            --keys="$(realpath "$3")" "$game"
        '';
        play = script "play-totk" ''
          # The build writes this last
          if [[ ! -e $game/build-cache/rebuild.txt ]]; then
            echo "The game isn't built yet" >&2
            exit 1
          fi
          # Saves, settings, mods, logs and caches
          data="''${XDG_CONFIG_HOME:-$HOME/.config}/totk"
          mkdir -p "$data"
          cd "$data"
          # The game keeps everything beside its program, so play a copy of that,
          # linked to the big folders it only reads. The installer's record of the
          # build is copied last, to mark that build as set up
          record=totk-install.json
          if [[ ! romfs -ef $game/romfs ]] || ! cmp -s "$game/$record" "$record"; then
            for path in "$game"/*; do
              name=''${path##*/}
              case $name in
                "$record" | build-cache | logs) continue ;;
                mods | profile | totk.ini) [[ ! -e $name ]] || continue ;;
              esac
              rm -rf "$name"
              case $name in
                exefs | romfs | romfs-patches* | shared-fonts) ln -s "$path" "$name" ;;
                *) cp -r "$path" "$name" ;;
              esac
            done
            cp "$game/$record" "$record"
          fi
          exec ./totk
        '';
      };
    };
}
