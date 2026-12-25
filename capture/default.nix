# Finds what turns the screen white at sunset: plays the game already built with
# a frame dump that F8 starts and that waits for a white frame. Temporary.
{
  lib,
  appimageTools,
  buildFHSEnv,
  fetchurl,
  runCommand,
  writeShellApplication,
}:
let
  version = "0.5.4";
  original = fetchurl {
    url = "https://raw.githubusercontent.com/valentderah/totk-pc-recomp/v${version}/runtime/vk_dump.c";
    hash = "sha256-DdUsAXqUA6ICR6kURPrqAPs+KRqTjiHINDUqG6lLtD8=";
  };
  source = runCommand "vk_dump.c" { } ''
    cp ${original} vk_dump.c
    patch -p1 <${./vk_dump.patch}
    cp vk_dump.c $out
  '';
in
buildFHSEnv (
  appimageTools.defaultFhsEnvArgs
  // {
    pname = "totk-capture";
    inherit version;
    targetPkgs = pkgs: [ pkgs.libdecor ];
    dieWithParent = false; # Ctrl+C still packs what was captured
    runScript = lib.getExe (writeShellApplication {
      name = "totk-capture";
      runtimeEnv = { inherit source version; };
      text = builtins.readFile ./capture.sh;
    });
  }
)
