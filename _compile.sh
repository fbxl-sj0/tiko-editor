#!/bin/sh
# Project: Tiko Editor
# File: _compile.sh
# Purpose: Build the native FreeBASIC application on Unix-like systems.
# Responsibilities: locate the repository and compile src/tiko.bas with omaGUI.
# This script intentionally does not package the legacy Windows application.

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd) || exit 1
cd "$script_dir" || exit 1
mkdir -p bin || exit 1
# Optimize the widget, font and source-scanning loops on every target.
fbc -O 2 -i src/omaGUI-main src/tiko.bas -x bin/tiko -gfx3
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
