#!/bin/bash
# banc.sh nom [args] : lance tests/nom.gd (ou un chemin complet) sans image
. "$(dirname "$0")/env.sh"; f=$1; [ -f "$f" ] || f=$T/$1.gd; shift
timeout ${DUREE:-110} "$GODOT" --headless --fixed-fps 60 --path "$JEU" -s "$f" -- "$@" 2>&1 | grep -v "leak\|RID\|resources still\|^$\|Godot Engine\|WARNING\|Dependency\|PagedAll"
