# TotK

[TotK Recomp](https://github.com/valentderah/totk-pc-recomp) as a Nix package,
built from your own game files the first time it starts.

## Install

Add this to the flake's inputs:

```nix
totk = {
  url = "github:clayts/totk";
  inputs.nixpkgs.follows = "nixpkgs";
};
```

and `inputs.totk.packages.x86_64-linux.default` to `home.packages` or
`environment.systemPackages`. Or try it with
`nix run github:clayts/totk`.

If the screen flickers white at sunset, which happens on some Intel graphics, leave
out the sun's lens flare with
`inputs.totk.packages.x86_64-linux.default.override { lensFlare = false; }`.

## Use

Start Tears of the Kingdom from the apps, or run `totk`. The first start opens TotK
Recomp's own setup: choose the base game, its update and `prod.keys`, leave the
install folder as it is, and press Start. It builds the game, which needs about 36 GB
of free space, and then starts it. If it's cancelled or fails, the next start carries
on from there.

Later starts go straight to the game, until this package has a newer TotK Recomp to
update it with, which keeps saves, settings and mods. The game files are only needed
to build, so can go anywhere.

## Files

Everything is in `~/.local/share/totk`:

- `profile` has the saves.
- `mods` is where mods go.
- `totk.ini` has the settings.
- `build` has everything else, about 20 GB. With the game closed, delete it to build
  the game again from scratch, which keeps the rest but asks for the game files.
