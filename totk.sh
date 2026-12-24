: "${installer:?}" "${version:?}" "${build:?}" # Set by runtimeEnv in package.nix

share="${XDG_DATA_HOME:-$HOME/.local/share}/totk"
source="$share/source"                          # The game files to build from
game="$share/build"                             # The built game, which playing doesn't change
data="${XDG_CONFIG_HOME:-$HOME/.config}/totk"   # Saves, settings, mods, logs and caches

fail() {
    echo "$1" >&2
    zenity --error --no-markup --width=450 --title="Tears of the Kingdom" --text="$1" || true
    exit 1
}

build_game() {
    local dumps inputs=()
    exec {lock}>"${XDG_RUNTIME_DIR:-/tmp}/totk-build.lock"
    flock --nonblock "$lock" || fail "The game is already being built."

    shopt -s nullglob nocaseglob
    dumps=("$source"/*.nsp "$source"/*.nsz "$source"/*.xci "$source"/*.xcz)
    shopt -u nullglob nocaseglob
    if [[ ${#dumps[@]} -eq 2 && -e $source/prod.keys ]]; then
        # The update is far smaller than the game
        if (($(stat -Lc %s "${dumps[0]}") < $(stat -Lc %s "${dumps[1]}"))); then
            dumps=("${dumps[1]}" "${dumps[0]}")
        fi
        inputs=(--base "${dumps[0]}" --update "${dumps[1]}" --keys "$source/prod.keys")
    elif [[ ! -e $game/build-cache/rebuild.txt ]]; then
        # Not needed to rebuild a finished game with a newer TotK Recomp
        mkdir -p "$source"
        fail "To build the game, put these in $source, then start it again:

- the base game (NSP, XCI, NSZ or XCZ)
- its 1.1.0, 1.2.1 or 1.4.3 update
- prod.keys

There should be no other game files there."
    fi

    mkdir -p "$game"
    "$installer/python/bin/python3" "$build" "$game" "${inputs[@]}"
    echo "$version" >"$built"
    exec {lock}>&-
}

# Links the game's big folders, which it only reads, into $data, and copies the
# rest, as the game keeps everything it writes beside its program. The installer's
# record of the build is copied last, to mark that build as set up
set_up() {
    local path name record=totk-install.json
    if [[ romfs -ef $game/romfs ]] && cmp -s "$game/$record" "$record"; then
        return
    fi
    for path in "$game"/*; do
        name=${path##*/}
        case $name in
            "$record" | build-cache | logs) continue ;;
            mods | profile | totk.ini) [[ ! -e $name ]] || continue ;;
        esac
        rm -rf "$name"
        case $name in
            exefs | romfs | romfs-patches* | shared-fonts) ln -s "$path" "$name" ;;
            *) cp -r "$path" "$name" ;;
        esac
    done
    cp "$game/$record" "$record"
}

built="$game/build-cache/built-version"
if [[ ! -e $built || $(<"$built") != "$version" ]]; then
    build_game
fi
mkdir -p "$data"
cd "$data"
set_up
exec ./totk "$@"
