#!/bin/sh
# Builds dist/Dropula.app. CODESIGN_IDENTITY: a certificate name or hash; without one the signature is ad hoc.
set -eu
cd "$(dirname "$0")/.."
command -v blood >/dev/null || PATH="$HOME/.blood/bin:$PATH"
app=dist/Dropula.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp assets/icon.icns "$app/Contents/Resources/"
blood build dropula.main --release --opt z --lto thin -o "$app/Contents/MacOS/dropula"
version=$(sed -n 's/.*version: "\(.*\)".*/\1/p' package.blood)
cat > "$app/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>it.creja.dropula</string>
<key>CFBundleName</key><string>Dropula</string>
<key>CFBundleExecutable</key><string>dropula</string>
<key>CFBundleIconFile</key><string>icon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$version</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
EOF
codesign --force --options runtime --sign "${CODESIGN_IDENTITY:--}" "$app"
echo "built $app"
