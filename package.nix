{
  lib,
  appimageTools,
  buildFHSEnv,
  coreutils,
  fetchurl,
  jq,
  makeDesktopItem,
  psmisc,
  writeShellApplication,
  # On some Intel graphics the sun's lens flare turns the screen white in random
  # frames at sunset, as its strength, at most 1, comes out as 12.5
  lensFlare ? true,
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
    # The saves are mounted in the build, as the game doesn't accept a link to them
    extraPreBwrapCmds = ''
      export game="''${XDG_DATA_HOME:-$HOME/.local/share}/totk"
      ${coreutils}/bin/mkdir -p "$game"/{build,mods,profile}
    '';
    extraBwrapArgs = [ ''--bind "$game/profile" "$game/build/profile"'' ];
    runScript = lib.getExe (writeShellApplication {
      name = "totk";
      runtimeEnv = {
        inherit installer version;
      }
      // lib.optionalAttrs (!lensFlare) {
        TOTK_SKIP_VS = "1a385fe0f60375f8,d59bd88ee7ad24ae,7c8080345cf6e5e7";
      };
      runtimeInputs = [
        jq
        psmisc # fuser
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
