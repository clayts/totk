: "${source:?}" "${version:?}" # Set by runtimeEnv in default.nix

game="${XDG_DATA_HOME:-$HOME/.local/share}/totk"
work="$game/.setup-temp/build"

if [[ ! -e $game/build-cache/built-version || $(<"$game/build-cache/built-version") != "$version" ]]; then
    echo "Start the game once with totk $version first." >&2
    exit 1
fi

# Links the game again from the objects its build left behind, with only the frame
# dump replaced. The game itself isn't touched.
if [[ ! -e $game/totk-capture || $game/totk -nt $game/totk-capture || $(cat "$work/capture-source" 2>/dev/null) != "$source" ]]; then
    clang=$(sed -n 's/^cc = //p' "$work/build.ninja")
    setup=${clang%/llvm/bin/clang}
    library=$(grep -om1 'runtime/libtotkrt[^ ]*\.a' "$work/build.ninja")
    echo "Adding the capture to the game"
    cd "$setup" # Paths in build.ninja are relative to it
    "$clang" --target=x86_64-linux-gnu --sysroot=llvm/sysroot -O2 -fno-strict-aliasing -march=x86-64-v2 \
        -I runtime -I runtime/deps/include -I runtime/deps/include/vma -c -x c "$source" -o "$work/vk_dump.o"
    cp --no-preserve=mode "$library" "$work/capture.a"
    llvm/bin/llvm-ar r "$work/capture.a" "$work/vk_dump.o"
    sed -e "s|$library|$work/capture.a|g" -e "s|/build/totk\b|/build/totk-capture|g" \
        "$work/build.ninja" >"$work/capture.ninja"
    bin/ninja -f "$work/capture.ninja" "$work/totk-capture"
    ln -f "$work/totk-capture" "$game/totk-capture"
    echo "$source" >"$work/capture-source"
fi

cd "$game"
rm -rf capture
TOTK_DUMP=f8 ./totk-capture "$@" || true

summaries=(capture/*/summary.txt)
if [[ -e ${summaries[0]} ]]; then
    cp logs/totk.log capture/
    tar -czf ~/totk-capture.tar.gz --exclude='*.spv' capture
    echo
    tail -n1 "${summaries[@]}"
    echo "Saved $HOME/totk-capture.tar.gz"
else
    echo "Nothing captured: F8 wasn't pressed while the game's window was in front."
fi
