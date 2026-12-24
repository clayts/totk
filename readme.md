# TotK

[TotK Recomp](https://github.com/valentderah/totk-pc-recomp) as a Nix package,
built from your own game files the first time it starts.

## Install

Add this to the flake's inputs:

```nix
totk = {
  url = "git+ssh://git@github.com/clayts/totk";
  inputs.nixpkgs.follows = "nixpkgs";
};
```

and `inputs.totk.packages.x86_64-linux.default` to `home.packages` or
`environment.systemPackages`. Or try it with `nix run`.

## Use

1. Put the base game, its update and `prod.keys` in `~/.local/share/totk-files`,
   with no other game files. The larger game file is taken as the base game.
2. Start Tears of the Kingdom from the apps, or run `totk`.

The first start builds the game, which needs about 36 GB of free space. If it's
cancelled or fails, the next start carries on from there. Later starts go straight
to the game, until this package has a newer TotK Recomp to rebuild it with.

| Folder                      | Holds                                                     |
| --------------------------- | --------------------------------------------------------- |
| `~/.local/share/totk-files` | The game files, only needed to build                      |
| `~/.local/share/totk`       | The built game, about 20 GB, which playing doesn't change |
| `~/.config/totk`            | Saves, settings, mods, logs and caches                    |
