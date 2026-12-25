{
  lib,
  appimageTools,
  buildFHSEnv,
  fetchurl,
  makeDesktopItem,
  util-linux,
  writeShellApplication,
  zenity,
}:
let
  version = "0.5.4";
  installer = appimageTools.extract {
    pname = "totk-setup";
    inherit version;
    src = fetchurl {
      url = "https://github.com/valentderah/totk-pc-recomp/releases/download/v${version}/TotK-Setup-${version}-x86_64-pgo.AppImage";
      hash = "sha256-42lHk3ptqYPhCxNFn4IDe9XgbtzIDliFdPVZ5GWdFDg=";
    };
  };
  # Named after the game's window, so that the desktop matches them up
  desktopItem = makeDesktopItem {
    name = "totk-recomp";
    desktopName = "Tears of the Kingdom";
    exec = "totk";
    icon = "totk-recomp";
    categories = [ "Game" ];
  };
in
# The installer and the game are made for ordinary Linux, so run with its folders
# and libraries
buildFHSEnv (
  appimageTools.defaultFhsEnvArgs
  // {
    pname = "totk";
    inherit version;
    targetPkgs = pkgs: [ pkgs.libdecor ];
    runScript = lib.getExe (writeShellApplication {
      name = "totk";
      runtimeEnv = {
        inherit installer version;
        build = ./build.py;
      };
      runtimeInputs = [
        util-linux # flock
        zenity
      ];
      text = builtins.readFile ./totk.sh;
    });
    extraInstallCommands = ''
      install -Dm644 -t $out/share/applications ${desktopItem}/share/applications/*
      install -Dm644 ${installer}/totk-setup.png \
        $out/share/icons/hicolor/256x256/apps/totk-recomp.png
    '';
    meta = {
      description = "TotK Recomp, built from your own game files";
      homepage = "https://github.com/valentderah/totk-pc-recomp";
      platforms = [ "x86_64-linux" ];
      mainProgram = "totk";
    };
  }
)
