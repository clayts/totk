: "${source:?}" "${version:?}" # Set by runtimeEnv in default.nix

game="${XDG_DATA_HOME:-$HOME/.local/share}/totk"
work="$game/.setup-temp/build"

if [[ ! -e $game/build-cache/built-version || $(<"$game/build-cache/built-version") != "$version" ]]; then
    echo "Start the game once with totk $version first." >&2
    exit 1
fi

# Links the game again from the objects its build left behind, with only a few
# drawing functions replaced. The game itself isn't touched.
if [[ ! -e $game/totk-sunset || $game/totk -nt $game/totk-sunset || $(cat "$work/sunset-source" 2>/dev/null) != "$source" ]]; then
    clang=$(sed -n 's/^cc = //p' "$work/build.ninja")
    setup=${clang%/llvm/bin/clang}
    library=$(grep -om1 'runtime/libtotkrt[^ ]*\.a' "$work/build.ninja")
    echo "Adding the test to the game"
    cd "$setup" # Paths in build.ninja are relative to it
    cp --no-preserve=mode "$library" "$work/sunset.a"
    for name in vk_exec vk_exec_draw sunset; do
        "$clang" --target=x86_64-linux-gnu --sysroot=llvm/sysroot -O2 -fno-strict-aliasing -march=x86-64-v2 \
            -I runtime -I runtime/deps/include -I runtime/deps/include/vma -c "$source/$name.c" -o "$work/$name.o"
        llvm/bin/llvm-ar r "$work/sunset.a" "$work/$name.o"
    done
    sed -e "s|$library|$work/sunset.a|g" -e "s|/build/totk\b|/build/totk-sunset|g" \
        "$work/build.ninja" >"$work/sunset.ninja"
    bin/ninja -f "$work/sunset.ninja" "$work/totk-sunset"
    ln -f "$work/totk-sunset" "$game/totk-sunset"
    echo "$source" >"$work/sunset-source"
fi

cd "$game"
rm -rf sunset
mkdir sunset
trap : INT # Ctrl+C ends the game, and what it wrote is still packed
TOTK_REPLAY_WORKERS=0 ./totk-sunset "$@" || true

grep -h 'sunset:' logs/totk.log >>sunset/results.txt || true
cat sunset/results.txt
tar -czf ~/totk-sunset.tar.gz sunset
echo "Saved ~/totk-sunset.tar.gz"
