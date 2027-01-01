#!/bin/sh
# Rebuilds only the city half (and the joined road network). About two minutes.
cd "$(dirname "$0")/.." || exit 1
G="tools/godot/Godot.app/Contents/MacOS/Godot --headless --path godot"
blender -b "Perth Skyline - accurate.blend" --python-exit-code 1 -P scripts/build_game_map.py 2>&1 | grep -E "^(GAME ways|GROUND)|Error|line [0-9]" | cut -c1-300 > build_cache/city.log
cat build_cache/city.log
grep -q "^GAME ways" build_cache/city.log || { echo "City build failed"; exit 1; }
blender -b --factory-startup --python-exit-code 1 -P scripts/make_signs.py 2>&1 | grep -E "^SIGNS|Error|line [0-9]"
sh scripts/sync_godot_map.sh 2>&1 | grep -E "ERROR" | head
$G -s tools/make_materials.gd 2>&1 | grep -E "ERROR|MATERIALS|at:" | head -20
blender -b --factory-startup -P scripts/south_roads.py 2>&1 | grep -E "^NETWORK|Error|line [0-9]"
$G --quit-after 3000 res://tools/bake_network.tscn -- bake 2>&1 | grep -E "ERROR|routes|NETWORK|at:" | head -12
