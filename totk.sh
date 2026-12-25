: "${installer:?}" "${version:?}" # Set by runtimeEnv in package.nix

game="${XDG_DATA_HOME:-$HOME/.local/share}/totk"

# The setup writes rebuild.txt when it finishes. The game can update itself, so what's
# built may be newer than this package.
built=$(jq -r .release "$game/totk-install.json" 2>/dev/null || true)
if [[ ! -e $game/build-cache/rebuild.txt ]] || ! printf '%s\n' "$version" "$built" | sort -VC; then
    # Its window asks for the game files if it needs them, and starts the game when done
    exec "$installer/AppRun" --self-update "$game"
fi
cd "$game"
exec ./totk "$@"
