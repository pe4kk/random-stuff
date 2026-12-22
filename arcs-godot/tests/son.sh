#!/bin/bash
# son.sh dossier : enregistre les situations (3 à la fois) dans dossier/*.wav
. "$(dirname "$0")/env.sh"; mkdir -p "$1"
for g in "lent piste vite virages" "freine bosses poudreuse saut" "sapin rocher piquet"; do timeout 100 "$GODOT" --headless --max-fps 60 --path "$JEU" -s "$T/son.gd" -- "$1" $g 2>&1 | grep -E "SON|SCRIPT" & done; wait
