# TotK

Builds [TotK Recomp](https://github.com/valentderah/totk-pc-recomp) from your own
game files, and plays it.

## Build

`nix run . -- <base game> <update> <prod.keys>`

This builds in `~/.cache/totk-recomp`, then moves the game to the nix store. Allow
about 40 GB of free space. If it stops, run it again to carry on.

## Play

`nix run .#play`

Saves, settings, mods, logs and caches are in `~/.config/totk`. So is `game`, a
link to the built game, which keeps it from being garbage collected.
