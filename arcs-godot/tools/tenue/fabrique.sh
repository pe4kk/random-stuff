#!/bin/bash
# fabrique.sh dossier_de_travail : refait le skieur de A à Z (environ 8 min). PY = python avec bpy, numpy, scipy, pillow ; GODOT = Godot 4.5+
# corps -> pose de ski -> tissus simulés dans cette pose (pantalon, veste par-dessus, capuche, sac à dos) -> coutures et zips -> models/human.glb, gear.glb, tenue_*.png, main_*.res
set -e
W=$(realpath -m "$1"); H=$(cd "$(dirname "$0")" && pwd); P=$(dirname "$(dirname "$H")"); PY=${PY:-python3}; export TENUE=$W; OUT=${OUT:-$P/models}
mkdir -p "$W" "$OUT"
"$PY" "$P/tools/make_human.py" "$W/corps.blend"
"${GODOT:-godot}" --headless --path "$P" -s "$H/pose.gd" -- "$W/pose.json"
"$PY" "$H/pantalon.py" b; "$PY" "$H/veste.py" c; "$PY" "$H/capuche.py" c; "$PY" "$H/sac.py"; "$PY" "$H/capuche.py" c sac
"$PY" "$H/motifs.py" "$OUT"
"$PY" "$P/tools/make_outfit.py" "$W" "$W/corps.blend" "$OUT"
[ "$OUT" = "$P/models" ] || exit 0
"${GODOT:-godot}" --headless --import --path "$P"; "${GODOT:-godot}" --headless --path "$P" -s "$P/tools/bake_mains.gd"
