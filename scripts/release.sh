#!/bin/sh
# Builds what a release needs: a signed and notarized dist/Dropula-VERSION.zip and its Homebrew cask,
# dist/dropula.rb. Publishes nothing.
# CODESIGN_IDENTITY: a "Developer ID Application" certificate.
# NOTARY_PROFILE: a profile saved with `xcrun notarytool store-credentials`.
set -eu
cd "$(dirname "$0")/.."
: "${CODESIGN_IDENTITY:?set it to a Developer ID Application certificate}"
: "${NOTARY_PROFILE:?set it to a notarytool keychain profile}"
sh scripts/bundle.sh
app=dist/Dropula.app
if ! codesign -dvv "$app" 2>&1 | grep -q '^Authority=Developer ID Application'; then
  echo "CODESIGN_IDENTITY isn't a Developer ID Application certificate: macOS would block the app." >&2
  exit 1
fi
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
zip="dist/Dropula-$version.zip"
rm -f "$zip"
ditto -c -k --keepParent "$app" "$zip"
xcrun notarytool submit "$zip" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$app"
spctl --assess --type execute --verbose "$app"
# Again, now with the notarization ticket inside.
rm "$zip"
ditto -c -k --keepParent "$app" "$zip"
sha=$(shasum -a 256 "$zip" | cut -d' ' -f1)
sed -e "s/@VERSION@/$version/" -e "s/@SHA256@/$sha/" packaging/dropula.rb > dist/dropula.rb
echo "built $zip and dist/dropula.rb"
