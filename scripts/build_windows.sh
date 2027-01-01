#!/bin/sh
# Makes the folder and zip to send to friends: builds/PerthDrive-Windows.zip
# With Godot's export templates installed it contains a normal PerthDrive.exe. Without them it contains the game data
# and a launcher that uses the free Windows Godot program.
set -e
cd "$(dirname "$0")/.."
G="$PWD/tools/godot/Godot.app/Contents/MacOS/Godot"
OUT="$PWD/builds/PerthDrive-Windows"
LOG="$PWD/builds/last_build.log"
mkdir -p "$OUT"
STAMP="$PWD/builds/.started"; touch "$STAMP"; sleep 1
if ls "$HOME/Library/Application Support/Godot/export_templates/"4.8.stable*/windows_release_x86_64.exe >/dev/null 2>&1; then
  "$G" --headless --path godot --export-release Windows "$OUT/PerthDrive.exe" >"$LOG" 2>&1 || true
  [ "$OUT/PerthDrive.exe" -nt "$STAMP" ] || { tail -20 "$LOG"; exit 1; }
else
  "$G" --headless --path godot --export-pack Windows "$OUT/PerthDrive.pck" >"$LOG" 2>&1 || true
  echo "Export templates are not installed, so this build uses the launcher."
fi
[ "$OUT/PerthDrive.pck" -nt "$STAMP" ] || { tail -20 "$LOG"; exit 1; }
grep -E "SCRIPT ERROR|^ERROR" "$LOG" | head -5 || true
for f in "Play Perth Drive.bat" "Start a Server.bat" "READ ME FIRST.txt"; do perl -pe 's/\r?\n/\r\n/' "scripts/windows/$f" > "$OUT/$f"; done
(cd builds && zip -q -r PerthDrive-Windows.new.zip PerthDrive-Windows && mv -f PerthDrive-Windows.new.zip PerthDrive-Windows.zip)
du -sh "$OUT" "$OUT.zip"
