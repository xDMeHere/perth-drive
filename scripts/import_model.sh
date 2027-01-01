#!/bin/sh
# Puts your own Blender model into the game. The original file is only read.
#   sh scripts/import_model.sh tower.blend                       where you pressed P in the game
#   sh scripts/import_model.sh tower.blend --at -32.05,115.88    at a latitude and longitude
#   sh scripts/import_model.sh mycar.blend --car                 as your car (nose towards -Y in Blender)
# Also: --turn DEGREES, --scale NUMBER, --name NAME. Works with .blend, .glb, .gltf, .fbx and .obj.
set -e
[ -f "$1" ] || { echo "Usage: sh scripts/import_model.sh FILE [--at LAT,LON | --car] [--turn DEG] [--scale N]"; exit 1; }
F="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"; shift
cd "$(dirname "$0")/.."
B="${BLENDER:-$(command -v blender || echo /Applications/Blender.app/Contents/MacOS/Blender)}"
OUT="$("$B" -b --factory-startup --disable-autoexec -P scripts/import_model.py -- "$F" "$@" 2>&1)" || true
echo "$OUT" | grep -E "^IMPORT" || { echo "$OUT" | tail -5; exit 1; }
echo "$OUT" | grep -q "^IMPORTED" || exit 1
tools/godot/Godot.app/Contents/MacOS/Godot --headless --path godot --import >/dev/null 2>&1
echo "Done. Start the game to see it."
