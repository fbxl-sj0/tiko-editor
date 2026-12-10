#!/bin/bash
# Project: Tiko Editor
# File: package.sh
# Purpose: Build the Tiko Editor disk image for arm64 or x86_64 macOS.
# Responsibilities: Stage the editor, its compiler, and MoltenVK, sign the
# application, and create the Finder drag-install image.
# FreeBASIC and MoltenVK are built and supplied separately.

set -euo pipefail

if [[ $# != 5 ]]; then
    echo "Usage: $0 FREEBASIC_TREE MOLTENVK_DYLIB MOLTENVK_NOTICES OUTPUT_DIR VERSION" >&2
    echo "Set TIKO_BUILD_FBC to a host-runnable compiler when cross-building." >&2
    exit 2
fi

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
source_dir=$(cd "$script_dir/../.." && pwd)
fbc_dir=$(cd "$1" && pwd)
vulkan=$2
notices=$3
mkdir -p "$4"
output_dir=$(cd "$4" && pwd)
version=$5
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
package_arch=$(lipo -archs "$fbc_dir/bin/fbc")
case "$package_arch" in
    arm64) fbc_target=darwin-aarch64 ;;
    x86_64) fbc_target=darwin-x86_64 ;;
    *) echo "The bundled compiler must have one macOS architecture." >&2; exit 1 ;;
esac
if [[ "$(uname -m)" != "$package_arch" && ! -x "${TIKO_BUILD_FBC:-}" ]]; then
    echo "Cross-building requires an executable host compiler in TIKO_BUILD_FBC." >&2
    exit 1
fi

runtime="$fbc_dir/lib/freebasic/$fbc_target"
lipo -verify_arch "$package_arch" "$vulkan"
for binary in "$fbc_dir/bin/fbc" "$vulkan"; do
    # otool shows a dylib's own install name before its actual dependencies.
    first_dependency=2
    if [[ "$binary" == "$vulkan" ]]; then first_dependency=3; fi
    if otool -arch "$package_arch" -L "$binary" | tail -n "+$first_dependency" | grep -E '^[[:space:]]+(/opt/homebrew/|/usr/local/)' >&2; then
        echo "Package inputs must work without Homebrew." >&2
        exit 1
    fi
done
[[ -f "$runtime/libfbgfx3.a" && -f "$runtime/libfb.a" ]]

# Build using the same relocatable compiler that editor users receive. The
# compiler's installed layout resolves preincludes and native runtimes.
stage=$(mktemp -d "${TMPDIR:-/tmp}/tiko-macos.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
image_dir="$stage/image"
app="$image_dir/Tiko Editor.app"
contents="$app/Contents"
resources="$contents/Resources"
prefix="$contents/toolchains/FreeBASIC"
framework="$contents/Frameworks/libMoltenVK.dylib"
real_fbc="$prefix/lib/freebasic/libexec/fbc-real"
mkdir -p "$contents/MacOS" "$contents/Frameworks" "$resources/LICENSES" \
    "$prefix/bin" "$prefix/include" "$prefix/lib/freebasic/libexec"
cp "$script_dir/fbc" "$prefix/bin/fbc"
cp "$fbc_dir/bin/fbc" "$real_fbc"
ditto "$fbc_dir/inc" "$prefix/include/freebasic"
ditto "$runtime" "$prefix/lib/freebasic/$fbc_target"
if [[ "$(lipo -archs "$vulkan")" == "$package_arch" ]]; then
    cp -L "$vulkan" "$framework"
else
    lipo -thin "$package_arch" "$vulkan" -output "$framework"
fi
install_name_tool -id @rpath/libMoltenVK.dylib "$framework"

identity=${TIKO_CODESIGN_IDENTITY:--}
sign=(codesign --force --sign "$identity")
if [[ "$identity" != "-" ]]; then sign+=(--options runtime --timestamp); fi
"${sign[@]}" "$real_fbc"
"${sign[@]}" "$framework"
build_bin="$prefix/bin"
if [[ "$(uname -m)" != "$package_arch" ]]; then
    # The installed compiler must match its users' machines. During a cross
    # build only, run the host compiler against those same packaged headers and
    # libraries. On Apple silicon, clang needs an explicit Intel link target.
    build_bin="$stage/host-tools"
    mkdir "$build_bin"
    export TIKO_BUILD_PREFIX="$prefix" TIKO_BUILD_TARGET="$fbc_target"
    export TIKO_BUILD_ARCH="$package_arch" TIKO_BUILD_CLANG="$(xcrun --find clang)"
    cat > "$build_bin/clang-for-target" <<'SH'
#!/bin/sh
exec "$TIKO_BUILD_CLANG" -arch "$TIKO_BUILD_ARCH" "$@"
SH
    cat > "$build_bin/fbc" <<'SH'
#!/bin/sh
set -eu
SDKROOT=$(/usr/bin/xcrun --sdk macosx --show-sdk-path)
AS=$(/usr/bin/xcrun --find as)
AR=$(/usr/bin/xcrun --find ar)
GCC="$(dirname "$0")/clang-for-target"
CLANG=$GCC
export SDKROOT AS AR GCC CLANG
exec "$TIKO_BUILD_FBC" -target "$TIKO_BUILD_TARGET" -prefix "$TIKO_BUILD_PREFIX" "$@"
SH
    chmod +x "$build_bin/fbc" "$build_bin/clang-for-target"
fi
export MACOSX_DEPLOYMENT_TARGET=12.0
PATH="$build_bin:/usr/bin:/bin:/usr/sbin:/sbin" /bin/sh "$source_dir/_compile.sh"
cp "$source_dir/bin/tiko" "$contents/MacOS/tiko"
ditto "$source_dir/bin/assets" "$resources/assets"
ditto "$source_dir/settings" "$resources/settings"
rm -f "$resources/settings/tools/"*.exe
ln -s Resources/settings "$contents/settings"
ditto "$source_dir/bin/LICENSES" "$resources/LICENSES"
ditto "$source_dir/LICENSES" "$resources/LICENSES"
cp "$source_dir/LICENSE" "$resources/LICENSES/Tiko-GPL.txt"
cp "$fbc_dir/doc/gpl.txt" "$resources/LICENSES/FreeBASIC-GPL.txt"
cp "$fbc_dir/doc/lgpl.txt" "$resources/LICENSES/FreeBASIC-LGPL.txt"
cp "$fbc_dir/readme.txt" "$resources/LICENSES/FreeBASIC-README.txt"
cp "$notices" "$resources/LICENSES/MoltenVK.txt"
cp "$script_dir/Install.txt" "$image_dir/Install.txt"

iconset="$stage/Tiko.iconset"
mkdir "$iconset"
for size in 16 32 128 256 512; do
    for scale in 1 2; do
        suffix=
        if [[ "$scale" == 2 ]]; then suffix=@2x; fi
        pixels=$((size * scale))
        sips -z "$pixels" "$pixels" "$resources/assets/app.png" \
            --out "$iconset/icon_${size}x${size}${suffix}.png" >/dev/null
    done
done
iconutil -c icns "$iconset" -o "$resources/Tiko.icns"

cat > "$contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>tiko</string>
    <key>CFBundleIdentifier</key><string>org.freebasic.tiko-editor</string>
    <key>CFBundleName</key><string>Tiko Editor</string>
    <key>CFBundleIconFile</key><string>Tiko</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>CFBundleVersion</key><string>$version</string>
    <key>LSMinimumSystemVersion</key><string>12.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

plutil -lint "$contents/Info.plist"
[[ "$(lipo -archs "$contents/MacOS/tiko")" == "$package_arch" ]]
"${sign[@]}" "$app"
codesign --verify --deep --strict "$app"

# Check the embedded headers and static graphics libraries without launching
# the Cocoa desktop. The installed application's F5 path uses this wrapper.
printf '#include once "fbgfx.bi"\nprint 314159\n' > "$stage/Compiler Check.bas"
"$build_bin/fbc" -gfx3 "$stage/Compiler Check.bas"
[[ "$(lipo -archs "$stage/Compiler Check")" == "$package_arch" ]]
if "$prefix/bin/fbc" -version >/dev/null 2>&1; then
    "$prefix/bin/fbc" -gfx3 "$stage/Compiler Check.bas"
    [[ "$("$stage/Compiler Check" | tr -d '[:space:]')" == 314159 ]]
else
    [[ "$build_bin" != "$prefix/bin" ]]
    echo "Verified the cross-built compiler check as $package_arch."
fi

ln -s /Applications "$image_dir/Applications"
name="Tiko-Editor-$version-macos-$package_arch"
hdiutil create -ov -format UDZO -volname "Tiko Editor" -srcfolder "$image_dir" \
    "$output_dir/$name.dmg"
(cd "$output_dir" && shasum -a 256 "$name.dmg" > "$name.dmg.sha256")

# end of package.sh
