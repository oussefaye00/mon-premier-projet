#!/bin/sh
# Refait toutes les dalles puis les convertit pour Godot (environ 20 s sur 4 cœurs).
set -e
cd "$(dirname "$0")"; PY=${PY:-python3}; OUT=${DAKAR_OUT:-${DAKAR_WORK:-/tmp/claude-0/s/645757009633/scratchpad/geo_work}/bake}
$PY export_tiles.py "$@"
for i in 0 1 2 3; do godot --headless --path ../../game -s res://tools/bake_tiles.gd -- "$OUT/tiles" $i 4 2>&1 | grep -v "Godot Engine\|^$" & done; wait
