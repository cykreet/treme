#!/usr/bin/env bash
set -eu

OUT_DIR=build
BIN=game.bin

mkdir -p $OUT_DIR

ROOT=$(odin root)

case $(uname) in
	"Darwin")
		DLL_EXT=".dylib"
		EXTRA_LINKER_FLAGS="-Wl,-rpath $ROOT/vendor/raylib/macos"
		;;
	*)
		DLL_EXT=".so"
		EXTRA_LINKER_FLAGS="'-Wl,-rpath=\$ORIGIN/linux'"

		if [ ! -d "$OUT_DIR/linux" ]; then
			mkdir -p $OUT_DIR/linux
			cp -L $ROOT/vendor/raylib/linux/libraylib*.so* $OUT_DIR/linux
		fi
		;;
esac

echo "Building game$DLL_EXT"
odin build game.odin -file -extra-linker-flags:"$EXTRA_LINKER_FLAGS" -define:RAYLIB_SHARED=true -build-mode:dll -out:$OUT_DIR/game_tmp$DLL_EXT -vet -debug

mv $OUT_DIR/game_tmp$DLL_EXT $OUT_DIR/game$DLL_EXT

if pgrep -f $BIN > /dev/null; then
	echo "Hot reloading..."
	exit 0;
fi

echo "Building $BIN"
odin build main.odin -file -out:$BIN -vet -debug

if [ $# -ge 1 ] && [ $1 == "run" ]; then
	echo "Running $BIN"
	./$BIN &
fi

