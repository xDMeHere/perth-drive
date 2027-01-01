#!/bin/sh
# Builds the map from Mill Point to Willetton. Run build_game_map.py first (the roads join at its south edge).
# Usage: sh scripts/build_south.sh [folder with terrarium tiles, only if references/south/terrain_20m.npy is missing]
cd "$(dirname "$0")/.." || exit 1
run() { s=$1; shift; blender -b --factory-startup --python-exit-code 1 -P "scripts/$s" -- "$@" 2>&1 | grep -E "^(SOUTH|LOTS|CHUNKS)|Error|line [0-9]"; }
run south_net.py "$1"
run south_lots.py
mkdir -p build_cache/chunks; rm -f build_cache/chunks/c_*.bin
for i in 0 1 2 3 4 5 6 7; do run south_chunks.py $i 8 & done; wait
du -sh build_cache/chunks; ls build_cache/chunks | wc -l
