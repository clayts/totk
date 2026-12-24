# TotK

Builds [TotK Recomp](https://github.com/valentderah/totk-pc-recomp) from your own
game files, and plays it.

## Build

`nix run . -- <base game> <update> <prod.keys>`

This builds in `~/.local/share/totk`, and needs about 36 GB of free space, 20 GB
once built. If it stops, run it again to carry on.

## Play

`nix run .#play`

Saves, settings, mods, logs and caches are in `~/.config/totk`.
