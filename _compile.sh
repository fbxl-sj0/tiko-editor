#!/bin/sh
# Project: Tiko Editor
# File: _compile.sh
# Purpose: Build the native FreeBASIC application on Unix-like systems.
# Responsibilities: locate the repository and compile src/tiko.bas with omaGUI.
# This script intentionally does not package the legacy Windows application.

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd) || exit 1
cd "$script_dir" || exit 1
mkdir -p bin || exit 1
# gfxlib3 is reserved for x86_64 and ARM64 targets with a supported GPU backend.
# Other architectures use gfxlib2, which does not depend on shaders.
# Optimize the widget, font and source-scanning loops on every target.
FBC=${FBC:-fbc}
FBC_TARGET=$("$FBC" -print target) || exit "$?"
target_os=${TIKO_TARGET_OS:-${FBC_TARGET%%-*}}
target_arch=${TIKO_TARGET_ARCH:-${FBC_ARCH:-${FBC_TARGET#*-}}}
target_os=$(printf '%s' "$target_os" | tr '[:upper:]' '[:lower:]')
graphics_library=gfxlib2
graphics_option=
case "$target_os" in
	linux|android|darwin|win32|windows|windows_nt*|mingw*|msys*|cygwin*)
		case "$target_arch" in
			x86_64|amd64|aarch64|arm64|arm64-v8a)
				graphics_library=gfxlib3
				graphics_option=-gfx3
				;;
		esac
		;;
esac
echo "Building Tiko for $target_os/$target_arch with $graphics_library"
if [ -n "$graphics_option" ]; then
	"$FBC" -O 2 -i src/omaGUI-main src/tiko.bas -x bin/tiko "$graphics_option"
else
	"$FBC" -O 2 -i src/omaGUI-main src/tiko.bas -x bin/tiko
fi
result=$?
if [ "$result" -ne 0 ]; then exit "$result"; fi

mkdir -p bin/assets/fonts || exit 1
cp src/Images/app.png bin/assets/app.png || exit 1
cp src/Images/app.bmp bin/assets/app.bmp || exit 1
mkdir -p bin/LICENSES || exit 1
cp src/omaGUI-main/assets/fonts/cascadia_mono.ogf bin/assets/fonts/ || exit 1
cp src/omaGUI-main/assets/fonts/cascadia_mono_9.ogf bin/assets/fonts/ || exit 1
cp src/omaGUI-main/assets/fonts/terminal_spleen_8x16.ogf bin/assets/fonts/ || exit 1
cp src/omaGUI-main/assets/fonts/noto_sans_cjk_sc.ogf bin/assets/fonts/ || exit 1
cp src/omaGUI-main/assets/fonts/noto_sans_ui.ogf bin/assets/fonts/ || exit 1
cp src/omaGUI-main/assets/fonts/noto_sans_ui_bold.ogf bin/assets/fonts/ || exit 1
cp src/omaGUI-main/LICENSES/Cascadia-Mono-OFL.txt bin/LICENSES/ || exit 1
cp src/omaGUI-main/LICENSES/Spleen-BSD-2-Clause.txt bin/LICENSES/ || exit 1
cp src/omaGUI-main/LICENSES/Noto-CJK-OFL.txt bin/LICENSES/ || exit 1
cp src/omaGUI-main/LICENSES/Noto-Sans-OFL.txt bin/LICENSES/ || exit 1

exit 0
# end of _compile.sh
