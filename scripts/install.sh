#!/bin/sh
# Compila e instala Vein para el usuario actual en macOS o Linux.
#   scripts/install.sh               compila e instala
#   scripts/install.sh --desinstalar saca la app; la sesión guardada queda
set -eu
cd "$(dirname "$0")/.."

os=$(uname -s)
bin="$HOME/.local/bin/vein"
data="${XDG_DATA_HOME:-$HOME/.local/share}"
entry="$data/applications/vein.desktop"
icon="$data/icons/hicolor/256x256/apps/vein.png"
app="$HOME/Applications/Vein.app"
case "$os" in
    Darwin) fonts="$HOME/Library/Application Support/Vein/fonts" ;;
    *) fonts="$data/vein/fonts" ;;
esac

if [ "${1:-}" = "--desinstalar" ]; then
    case "$os" in
        Darwin) rm -f "$app/Contents/MacOS/vein" "$app/Contents/Info.plist" "$app/Contents/Resources/vein.icns"
                rmdir "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents" "$app" 2>/dev/null || true ;;
        *) rm -f "$entry" "$icon" ;;
    esac
    rm -f "$bin"
    rm -rf "$fonts"
    echo "Vein desinstalado."
    exit 0
fi

mkdir -p build "$HOME/.local/bin"
blood build vein.main -o build/vein
mkdir -p "$fonts"
cp assets/fonts/* "$fonts/"

case "$os" in
Darwin)
    mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
    install -m 755 build/vein "$app/Contents/MacOS/vein"
    set=build/vein.iconset
    mkdir -p "$set"
    for n in 16 32 128 256; do sips -z $n $n brand/vein-icon-256.png --out "$set/icon_${n}x${n}.png" >/dev/null; done
    iconutil -c icns "$set" -o "$app/Contents/Resources/vein.icns"
    cat > "$app/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
    <key>CFBundleName</key><string>Vein</string>
    <key>CFBundleIdentifier</key><string>dev.devmodee.vein</string>
    <key>CFBundleExecutable</key><string>vein</string>
    <key>CFBundleIconFile</key><string>vein</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
    ln -sf "$app/Contents/MacOS/vein" "$bin"
    echo "Vein instalado en $app" ;;
Linux)
    install -m 755 build/vein "$bin"
    mkdir -p "$(dirname "$entry")" "$(dirname "$icon")"
    cp brand/vein-icon-256.png "$icon"
    cat > "$entry" <<D
[Desktop Entry]
Type=Application
Name=Vein
Comment=Terminal
Exec="$bin" %F
Icon=vein
Terminal=false
Categories=System;TerminalEmulator;
MimeType=inode/directory;
D
    echo "Vein instalado en $bin" ;;
*) echo "Sistema no soportado: $os" >&2; exit 1 ;;
esac
