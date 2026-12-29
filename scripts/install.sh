#!/bin/sh
# Installs Vein for the current user on macOS or Linux.
#   ./install.sh               from a release, or scripts/install.sh from a checkout, which compiles it first
#   ./install.sh --uninstall   removes the app; your session and settings stay
set -eu
here=$(cd "$(dirname "$0")" && pwd)

os=$(uname -s)
home=$HOME/.local
data=${XDG_DATA_HOME:-$home/share}
entry=$data/applications/vein.desktop
icon=$data/icons/hicolor/256x256/apps/vein.png
app=$HOME/Applications/Vein.app

if [ "${1:-}" = "--uninstall" ]; then
    if [ "$os" = Darwin ]; then
        rm -rf "$app"
    else
        rm -f "$entry" "$icon" "$home/lib/vein/libwgpu_native.so"
        rmdir "$home/lib/vein" 2>/dev/null || true
        rm -rf "$home/share/vein/fonts"
    fi
    rm -f "$home/bin/vein"
    echo "Vein was removed."
    exit 0
fi

# In a release the program sits next to this script.
if [ -x "$here/bin/vein" ]; then
    root=$here; bin=$here/bin/vein; fonts=$here/share/vein/fonts; png=$here/share/vein/vein.png
else
    root=$(cd "$here/.." && pwd); bin=$root/build/vein; fonts=$root/assets/fonts; png=$root/brand/vein-icon-256.png
    cd "$root"
    mkdir -p build
    blood pkg fetch
    blood build vein.main -o build/vein
fi
mkdir -p "$home/bin"

case "$os" in
Darwin)
    mkdir -p "$HOME/Applications"
    rm -rf "$app"
    sh "$root/scripts/app.sh" "$bin" "$app"
    ln -sf "$app/Contents/MacOS/vein" "$home/bin/vein"
    echo "Vein is installed in $app" ;;
Linux)
    # Replacing the file instead of writing over it works while Vein is open.
    cp "$bin" "$home/bin/vein.new"
    chmod 755 "$home/bin/vein.new"
    mv -f "$home/bin/vein.new" "$home/bin/vein"
    if [ -f "$here/lib/vein/libwgpu_native.so" ]; then
        mkdir -p "$home/lib/vein"
        cp "$here/lib/vein/libwgpu_native.so" "$home/lib/vein/libwgpu_native.so.new"
        mv -f "$home/lib/vein/libwgpu_native.so.new" "$home/lib/vein/libwgpu_native.so"
    fi
    mkdir -p "$home/share/vein/fonts" "$(dirname "$entry")" "$(dirname "$icon")"
    cp "$fonts"/* "$home/share/vein/fonts/"
    cp "$png" "$icon"
    cat > "$entry" <<D
[Desktop Entry]
Type=Application
Name=Vein
Comment=Terminal
Exec="$home/bin/vein" %F
Icon=vein
Terminal=false
Categories=System;TerminalEmulator;
MimeType=inode/directory;
D
    echo "Vein is installed in $home/bin/vein" ;;
*) echo "Unsupported system: $os" >&2; exit 1 ;;
esac
