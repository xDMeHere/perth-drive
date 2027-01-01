#!/bin/sh
# Rebuilds the whole map, city and suburbs, and puts it in the game. About five minutes.
set -e
cd "$(dirname "$0")/.."
blender -b "Perth Skyline - accurate.blend" --python-exit-code 1 -P scripts/build_game_map.py 2>&1 | grep -E "^(GAME ways|SMOOTH|GROUND)|Error|line [0-9]" | cut -c1-240
sh scripts/sync_godot_map.sh 2>&1 | grep -iE "error" || true
sh scripts/build_south.sh 2>&1 | cut -c1-200
blender -b --factory-startup --python-exit-code 1 -P scripts/make_paper_map.py 2>&1 | grep -E "^PAPER|Error|line [0-9]"
blender -b --factory-startup --python-exit-code 1 -P scripts/make_signs.py 2>&1 | grep -E "^SIGNS|Error|line [0-9]"
sh scripts/sync_south.sh 2>&1 | cut -c1-200
