#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
mkdir -p "${BUILD_DIR:=build}"
output_dir=$(cd "$BUILD_DIR" && pwd)
destination="$output_dir/FoldBar.app"
stage=$(mktemp -d "$output_dir/.foldbar-build.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/FoldBar.app"
executable="$app/Contents/MacOS/FoldBar"

mkdir -p "$app/Contents/MacOS"
/usr/bin/plutil -lint Info.plist FoldBar.entitlements >/dev/null
cp Info.plist "$app/Contents/"
/usr/bin/ditto Resources "$app/Contents/Resources"
/usr/bin/ditto Sources "$stage/Sources"
/usr/bin/ditto Native "$stage/Native"
icon=$(/usr/bin/plutil -extract CFBundleIconFile raw -o - "$app/Contents/Info.plist")
test -s "$app/Contents/Resources/$icon"

sdk=$(xcrun --sdk macosx --show-sdk-path)
for arch in arm64 x86_64; do
    target="$arch-apple-macos14.0"
    bridge="$stage/MenuBarVisibility-$arch.o"
    xcrun clang -target "$target" -isysroot "$sdk" -fobjc-arc -Wall -Wextra -Werror \
        -c "$stage/Native/MenuBarVisibility.m" -o "$bridge"
    xcrun swiftc -module-name FoldBar -O -whole-module-optimization -warnings-as-errors -target "$target" \
        -import-objc-header "$stage/Native/MenuBarVisibility.h" "$stage"/Sources/*.swift "$bridge" -o "$stage/FoldBar-$arch"
done
xcrun lipo -create "$stage/FoldBar-arm64" "$stage/FoldBar-x86_64" -output "$executable"
# Developer ID keeps the same team identity across rebuilds, so Accessibility and other
# TCC grants survive. Machines without that certificate still get an ad-hoc signature.
identity="${FOLDBAR_SIGN_IDENTITY:-}"
if [[ -z "$identity" ]]; then
    identity=$(security find-identity -v -p codesigning 2>/dev/null |
        awk -F'"' '/Developer ID Application: / { print $2; exit }')
    identity="${identity:--}"
fi
if [[ "$identity" == "-" ]]; then
    /usr/bin/codesign --force --sign - --options runtime --entitlements FoldBar.entitlements "$app"
else
    timestamp=(--timestamp=none)
    if [[ "${FOLDBAR_TIMESTAMP:-}" == "1" ]]; then
        timestamp=(--timestamp)
    fi
    /usr/bin/codesign --force --options runtime "${timestamp[@]}" --sign "$identity" \
        --entitlements FoldBar.entitlements "$app"
fi
/usr/bin/codesign --verify --all-architectures --strict "$app"
for arch in arm64 x86_64; do
    xcrun lipo -verify_arch "$arch" "$executable"
    signature=$(/usr/bin/codesign --display --arch "$arch" --verbose=4 "$app" 2>&1)
    [[ "$signature" == *"runtime)"* ]]
    if [[ "$identity" == "-" ]]; then
        [[ "$signature" != *"Developer ID Application"* ]]
    else
        [[ "$signature" == *"$identity"* ]]
    fi
    location=$(/usr/bin/codesign --display --arch "$arch" --entitlements - --xml "$app" 2>/dev/null |
        /usr/bin/plutil -extract 'com\.apple\.security\.personal-information\.location' raw -expect bool -o - -)
    [[ "$location" == true ]]
done

if [[ -e "$destination" || -L "$destination" ]]; then
    # Swap verified bundles on the same filesystem. An interruption cannot expose a partial build.
    if [[ -L "$destination" || ! -d "$destination" ]] ||
       [[ "$(/usr/bin/plutil -extract CFBundleIdentifier raw -o - "$destination/Contents/Info.plist")" != "$(/usr/bin/plutil -extract CFBundleIdentifier raw -o - "$app/Contents/Info.plist")" ]]; then
        echo "Existing output is not this application: $destination" >&2
        exit 1
    fi
    xcrun swift - "$app" "$destination" <<'SWIFT'
import Darwin
if renamex_np(CommandLine.arguments[1], CommandLine.arguments[2], UInt32(RENAME_SWAP)) != 0 {
    perror("renamex_np")
    exit(1)
}
SWIFT
else
    mv "$app" "$destination"
fi
echo "$destination"
