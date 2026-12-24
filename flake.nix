{
  description = "Builds TotK Recomp from your own game files";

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
            runScript = pkgs.writeShellScript pname text;
          }
        );
    in
    {
      packages.${system} = {
        default = script "build-totk" ''
          if [[ $# -ne 4 ]]; then
            echo "Usage: build-totk <base game> <update> <prod.keys> <folder to build in>" >&2
            exit 2
          fi
          # The installer's windowless mode, which is made for RecompLauncher
          # and builds in GAME_DIR
          exec ${installer}/python/bin/python3 -c '
          import sys
          from installer import recomplauncher

          recomplauncher.GAME_DIR = sys.argv.pop()
          sys.exit(recomplauncher.main())
          ' --launcher-prepare --base="$(realpath "$1")" --update="$(realpath "$2")" \
            --keys="$(realpath "$3")" "$(realpath "$4")"
        '';
        play = script "play-totk" ''
          if [[ $# -ne 2 ]]; then
            echo "Usage: play-totk <built folder> <folder for saves, settings and caches>" >&2
            exit 2
          fi
          set -e
          built=$(realpath "$1")
          mkdir -p "$2"
          cd "$2"
          # The game keeps everything beside its program, so play a copy of that,
          # linked to the big folders it only reads
          for path in "$built"/*; do
            name=''${path##*/}
            case $name in
              exefs | romfs | romfs-patches* | shared-fonts)
                # The game makes a missing romfs-patches folder itself
                [[ -d $name && ! -L $name ]] || ln -sfn "$path" "$name"
                ;;
              mods | profile | totk.ini)
                [[ -e $name ]] || cp -r "$path" "$name"
                ;;
              build-cache | logs) ;;
              *) cp -ru "$path" . ;;
            esac
          done
          exec ./totk
        '';
      };
    };
}
