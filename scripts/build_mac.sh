#!/bin/sh
# Makes builds/PerthDrive-Mac.zip: one app for Macs with an Apple chip, made from the official Godot program and the game data.
# Run scripts/build_windows.sh first: both use the same data file.
set -e
cd "$(dirname "$0")/.."
OUT="$PWD/builds/PerthDrive-Mac"; APP="$OUT/Perth Drive.app"; P="$APP/Contents/Info.plist"
mkdir -p "$OUT"
rsync -a --delete tools/godot/Godot.app/ "$APP/"
cp builds/PerthDrive-Windows/PerthDrive.pck "$APP/Contents/Resources/Godot.pck"
for kv in "CFBundleName Perth Drive" "CFBundleDisplayName Perth Drive" "CFBundleIdentifier game.perthdrive"; do
  /usr/libexec/PlistBuddy -c "Set :${kv%% *} ${kv#* }" "$P" 2>/dev/null || /usr/libexec/PlistBuddy -c "Add :${kv%% *} string ${kv#* }" "$P"
done
/usr/libexec/PlistBuddy -c "Delete :CFBundleDocumentTypes" "$P" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Delete :UTExportedTypeDeclarations" "$P" 2>/dev/null || true
codesign --force --deep --sign - "$APP" 2>&1 | tail -1
codesign --verify --deep "$APP"
cp scripts/mac/* "$OUT/"; chmod +x "$OUT/Start a Server.command"
ditto -c -k --norsrc --keepParent "$OUT" builds/PerthDrive-Mac.new.zip && mv -f builds/PerthDrive-Mac.new.zip builds/PerthDrive-Mac.zip
du -sh "$OUT" builds/PerthDrive-Mac.zip
