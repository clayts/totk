: "${installer:?}" "${version:?}" "${build:?}" # Set by runtimeEnv in package.nix

game="${XDG_DATA_HOME:-$HOME/.local/share}/totk" # The built game, which playing doesn't change
data="${XDG_CONFIG_HOME:-$HOME/.config}/totk"    # Saves, settings, mods, logs and caches

build_game() {
    exec {lock}>"${XDG_RUNTIME_DIR:-/tmp}/totk-build.lock"
    if ! flock --nonblock "$lock"; then
        zenity --error --title="Tears of the Kingdom" --text="The game is already being built."
        exit 1
    fi
    mkdir -p "$game"
    "$installer/python/bin/python3" "$build" "$game"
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
