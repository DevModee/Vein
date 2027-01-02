#!/bin/sh
# Builds Vein.app from a compiled binary. macOS only.
#   scripts/app.sh build/vein build/Vein.app
set -eu
bin=$1
app=$2
root=$(cd "$(dirname "$0")/.." && pwd)
version=$(sed -n 's/^ *version: "\(.*\)"/\1/p' "$root/package.blood" | head -1)

mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/fonts"
cp "$bin" "$app/Contents/MacOS/vein"
chmod 755 "$app/Contents/MacOS/vein"
cp "$root"/assets/fonts/* "$app/Contents/Resources/fonts/"

set=$(mktemp -d)/vein.iconset
mkdir -p "$set"
for n in 16 32 128 256; do sips -z $n $n "$root/brand/vein-icon-256.png" --out "$set/icon_${n}x${n}.png" >/dev/null; done
iconutil -c icns "$set" -o "$app/Contents/Resources/vein.icns"

cat > "$app/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
    <key>CFBundleName</key><string>Vein</string>
    <key>CFBundleIdentifier</key><string>dev.devmodee.vein</string>
    <key>CFBundleExecutable</key><string>vein</string>
    <key>CFBundleIconFile</key><string>vein</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSLocalNetworkUsageDescription</key><string>Vein connects to the servers and equipment you choose on your network.</string>
</dict></plist>
P
# Not notarized: this signature only lets Apple Silicon run it.
codesign --force --sign - "$app"
