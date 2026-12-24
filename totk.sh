: "${installer:?}" "${version:?}" "${build:?}" # Set by runtimeEnv in package.nix

game="${XDG_DATA_HOME:-$HOME/.local/share}/totk"
built="$game/build-cache/built-version"

if [[ ! -e $built || $(<"$built") != "$version" ]]; then
    exec {lock}>"${XDG_RUNTIME_DIR:-/tmp}/totk-build.lock"
    if ! flock --nonblock "$lock"; then
        zenity --error --title="Tears of the Kingdom" --text="The game is already being built."
        exit 1
    fi
    mkdir -p "$game"
    "$installer/python/bin/python3" "$build" "$game"
    echo "$version" >"$built"
    exec {lock}>&-
fi
cd "$game"
exec ./totk "$@"
