#!/bin/sh
# Refait le réseau de rues du jeu à partir de tools/data/graph.json :
#  1. voies, carrefours, priorités (roads_bin.py)   2. contournement des obstacles par les trottoirs (fix_walks.gd)
# Usage : tools/refaire_reseau.sh [passes de contournement, 3 par défaut ; 0 = voies seules]
# PY : Python avec numpy et scipy. À relancer après toute modification des dalles ou du graphe (environ 90 s sur 4 cœurs).
set -e
cd "$(dirname "$0")/.."; PY=${PY:-python3}; W=${DAKAR_TMP:-$(mktemp -d)}; mkdir -p "$W/walk"
$PY tools/bake/roads_bin.py tools/data/graph.json "$W/roads.dkc"
cd game; g() { timeout 180 godot --headless --fixed-fps 60 --path . "$@" 2>&1 | grep -v "^$\|Godot Engine" || true; }
g -s res://tools/bake_roads.gd -- "$W/roads.dkc"
[ "${1:-3}" = 0 ] || rm -f "$W"/walk/walk_*.var
for k in $(seq "${1:-3}"); do
  for i in 0 1 2 3; do g -s res://tools/fix_walks.gd -- calcule $i 4 "$W/walk" & done; wait
  g -s res://tools/fix_walks.gd -- assemble 4 "$W/walk"
done
g -s res://tools/ecarter.gd                       # écarte les voies des murs qui débordent sur la rue, en deux passes
g -s res://tools/ecarter.gd -- place=1.18
g -s res://tools/ungarer.gd                       # retire les voitures garées qui mordraient sur une voie ou un trottoir
