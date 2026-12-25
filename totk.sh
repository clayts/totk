: "${installer:?}" "${version:?}" "${game:?}" # Set in package.nix

build="$game/build"

# The game replaces totk.ini when it saves it, which would undo a link or a mount, so the
# newest is copied to the other folder, all at once in case the power goes
copy_newer() {
    if [[ $1 -nt $2 ]]; then
        cp -p "$1" "$2.new"
        mv "$2.new" "$2"
    fi
}
sync_settings() {
    copy_newer "$build/totk.ini" "$game/totk.ini"
    copy_newer "$game/totk.ini" "$build/totk.ini"
}

# The setup only builds in a folder that has other things in it if it made it
if [[ ! -e $build/totk-install.json ]]; then
    echo '{"format": 1, "steps": {}}' >"$build/totk-install.json"
fi
[[ -e $build/mods ]] || ln -s ../mods "$build/mods"
sync_settings
while sleep 2 && kill -0 $$; do
    sync_settings
done 2>/dev/null &
syncing=$!

# The setup writes rebuild.txt when it finishes. The game can update itself, so what's
# built may be newer than this package.
built=$(jq -r '.release // ""' "$build/totk-install.json")
if [[ ! -e $build/build-cache/rebuild.txt ]] || ! printf '%s\n' "$version" "$built" | sort -VC; then
    # Its window asks for the game files if it needs them, and starts the game when done
    "$installer/AppRun" --self-update "$build" || true
else
    cd "$build"
    ./totk "$@" || true
fi

# The game also restarts itself to change some settings
while fuser -s "$build/totk"; do
    sleep 1
done
kill "$syncing"
sync_settings
