#!/bin/sh
# Bakes the suburbs into godot/south/tiles. Run after build_south.sh (and make_south_textures.py / build_nature.py if those changed).
cd "$(dirname "$0")/.." || exit 1
G="tools/godot/Godot.app/Contents/MacOS/Godot --headless --path godot"
$G --import 2>&1 | grep -E "ERROR|error" | head -20
$G -s tools/make_materials.gd 2>&1 | grep -E "ERROR|MATERIALS|at:" | head -20
rm -f godot/south/tiles/*.scn
for i in 0 1 2 3 4 5 6 7; do $G -s tools/bake_south.gd -- $i 8 2>&1 | grep -E "ERROR|BAKED|at:" | head -8 & done; wait
du -sh godot/south/tiles; ls godot/south/tiles | wc -l
# Roads of both halves joined, then routes and footpaths checked against every building.
blender -b --factory-startup -P scripts/south_roads.py 2>&1 | grep -E "^NETWORK|Error|line [0-9]"
$G --quit-after 3000 res://tools/bake_network.tscn -- bake 2>&1 | grep -E "ERROR|routes|footpath|NETWORK|at:" | head -12
