: "${installer:?}" "${version:?}" # Set in package.nix

game="${XDG_DATA_HOME:-$HOME/.local/share}/totk"
mkdir -p "$game"
cd "$game"

if [[ ${1-} == clean ]]; then
    # The setup needs its record to build in a folder that isn't empty
    record=$(jq '.steps = {}' totk-install.json)
    echo "$record" >totk-install.json
    find . -mindepth 1 -maxdepth 1 ! -name profile ! -name mods ! -name totk.ini \
        ! -name totk-install.json -exec rm -rf {} +
    exit
fi

# The setup writes rebuild.txt when it finishes. The game can update itself, so what's
# built may be newer than this package.
built=$(jq -r .release totk-install.json 2>/dev/null || true)
if [[ ! -e build-cache/rebuild.txt ]] || ! printf '%s\n' "$version" "$built" | sort -VC; then
    # Its window asks for the game files if it needs them, and starts the game when done
    exec "$installer/AppRun" --self-update .
fi
exec ./totk "$@"
