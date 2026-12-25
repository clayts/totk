# Finds what turns the screen white at sunset: plays the game already built with
# a few drawing functions replaced, so that F8 steps through tests. Temporary.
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
  original =
    name: hash:
    fetchurl {
      url = "https://raw.githubusercontent.com/valentderah/totk-pc-recomp/v${version}/runtime/${name}";
      inherit hash;
    };
  source = runCommand "totk-sunset-source" { } ''
    mkdir runtime
    cp ${original "vk_exec.c" "sha256-WDjrxKXXb7m5VdWQfizFtEgYTJEYK0h1DrLz8DCRlNY="} runtime/vk_exec.c
    cp ${original "vk_exec_draw.c" "sha256-qvrXSoghHDqVLXDMTYwm/ztsv11Ykhzw6jBLFe6k164="} runtime/vk_exec_draw.c
    patch -p1 <${./hooks.patch}
    cp ${./sunset.c} runtime/sunset.c
    mv runtime $out
  '';
in
buildFHSEnv (
  appimageTools.defaultFhsEnvArgs
  // {
    pname = "totk-sunset";
    inherit version;
    targetPkgs = pkgs: [ pkgs.libdecor ];
    dieWithParent = false; # Ctrl+C still packs the results
    runScript = lib.getExe (writeShellApplication {
      name = "totk-sunset";
      runtimeEnv = { inherit source version; };
      text = builtins.readFile ./sunset.sh;
    });
  }
)
