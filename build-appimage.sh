#!/bin/bash
# Baut die gepatchte YouTube Music Desktop App als AppImage.
# Voraussetzung: yarn installiert (packageManager: yarn 4.5.1), unzip + curl vorhanden.
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="YouTube Music Desktop App"
EXE_NAME="youtube-music-desktop-app"
DESKTOP_ID="youtube-music-desktop-app"

echo "==> 1/5 Abhängigkeiten installieren"
yarn install

# Lokaler Workaround: extract-zip hängt in manchen Umgebungen (libuv-Hang).
# Packager-Entpackung auf die unzip-CLI umstellen (nur node_modules, nicht committen).
cat > node_modules/@electron/packager/dist/unzip.js <<'EOF'
"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.extractElectronZip = void 0;
const child_process = require("child_process");
const { promisify } = require("util");
const execFile = promisify(child_process.execFile);
async function extractElectronZip(zipPath, targetDir) {
    await execFile("unzip", ["-o", "-q", zipPath, "-d", targetDir]);
}
exports.extractElectronZip = extractElectronZip;
//# sourceMappingURL=unzip.js.map
EOF

echo "==> 2/5 App packen (electron-forge)"
yarn package

PKG_DIR="out/${APP_NAME}-linux-x64"
[ -d "$PKG_DIR" ] || { echo "FEHLER: $PKG_DIR nicht gefunden"; exit 1; }

echo "==> 3/5 AppDir aufbauen"
STAGE="$(mktemp -d)"
APPDIR="$STAGE/AppDir"
mkdir -p "$APPDIR/usr/bin" "$APPDIR/usr/share/applications" \
         "$APPDIR/usr/share/icons/hicolor/512x512/apps"
cp -a "$PKG_DIR/." "$APPDIR/usr/bin/"

cat > "$APPDIR/AppRun" <<EOF
#!/bin/sh
HERE="\$(dirname "\$(readlink -f "\$0")")"
unset ELECTRON_RUN_AS_NODE
# X11 erzwingen: Electron 44 wählt per ozone-auto Wayland, das auf einigen
# Systemen (KWin/Mesa) die Initialisierung nicht überleibt und die App
# stirbt mit SIGSEGV, bevor ein Fenster entsteht.
exec "\$HERE/usr/bin/$EXE_NAME" --ozone-platform=x11 "\$@"
EOF
chmod +x "$APPDIR/AppRun"

cat > "$APPDIR/usr/share/applications/$DESKTOP_ID.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=$APP_NAME
GenericName=Music Player
Comment=YouTube Music Desktop App (patched)
Exec=$EXE_NAME
Icon=$DESKTOP_ID
Terminal=false
Categories=Audio;Music;Player;
StartupWMClass=$APP_NAME
EOF

cp src/assets/icons/ytmd.png "$APPDIR/usr/share/icons/hicolor/512x512/apps/$DESKTOP_ID.png"

echo "==> 4/5 linuxdeploy"
if [ ! -x "$STAGE/linuxdeploy-x86_64.AppImage" ]; then
  curl -sL -o "$STAGE/linuxdeploy-x86_64.AppImage" \
    https://github.com/linuxdeploy/linuxdeploy/releases/download/continuous/linuxdeploy-x86_64.AppImage
  chmod +x "$STAGE/linuxdeploy-x86_64.AppImage"
fi
cd "$STAGE"
./linuxdeploy-x86_64.AppImage --appdir AppDir --output appimage

OUT="YouTube_Music_Desktop_App-x86_64.AppImage"
mv "$OUT" "$OLDPWD/"
cd - >/dev/null
rm -rf "$STAGE"

echo "==> 5/5 Fertig"
echo "AppImage: $(pwd)/$OUT"
