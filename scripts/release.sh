#!/bin/bash
# Sign with Developer ID, notarize, staple, and rewrite the zip so the ticket travels with the app.
set -euo pipefail

cd "$(dirname "$0")/.."
version=$(/usr/bin/plutil -extract CFBundleShortVersionString raw -o - Info.plist)
[[ "$version" =~ ^[0-9]+(\.[0-9]+)*$ ]] || {
    echo "CFBundleShortVersionString must be numeric: $version" >&2
    exit 1
}

identity="${FOLDBAR_SIGN_IDENTITY:-}"
if [[ -z "$identity" ]]; then
    identity=$(security find-identity -v -p codesigning 2>/dev/null |
        awk -F'"' '/Developer ID Application: / { print $2; exit }')
fi
[[ -n "$identity" && "$identity" != "-" ]] || {
    echo "Developer ID Application identity not found" >&2
    exit 1
}
profile="${FOLDBAR_NOTARY_PROFILE:-aster-notary}"

export FOLDBAR_SIGN_IDENTITY="$identity"
export FOLDBAR_TIMESTAMP=1
./scripts/build.sh

app="$PWD/build/FoldBar.app"
zip="$PWD/build/FoldBar-$version.zip"
rm -f "$zip"
/usr/bin/ditto -c -k --keepParent "$app" "$zip"
xcrun notarytool submit "$zip" --keychain-profile "$profile" --wait
xcrun stapler staple "$app"
xcrun stapler validate "$app"
rm -f "$zip"
/usr/bin/ditto -c -k --keepParent "$app" "$zip"
# Gatekeeper sees the stapled app, not the zip. Assess the bundle that went into the archive.
spctl_output=$(spctl --assess --type execute --verbose=4 "$app" 2>&1)
echo "$spctl_output"
[[ "$spctl_output" == *"Notarized Developer ID"* ]]
echo "$zip"
