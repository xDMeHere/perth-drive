#!/bin/sh
# Copies the exported map into the Godot project and re-imports it. Run after build_game_map.py.
set -e
cd "$(dirname "$0")/.."
cp -c game/export/*.glb godot/map/
cp -c game/textures/night_*.png godot/map/night/
tools/godot/Godot.app/Contents/MacOS/Godot --headless --path godot --import
