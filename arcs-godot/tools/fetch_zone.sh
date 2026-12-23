#!/usr/bin/env bash
# fetch_zone.sh DOSSIER ox oz : relief (mnt) et surface (mns, cime des arbres) de l'IGN à 2 m, carré de 4 096 m centré en (ox, oz) dans le repère du jeu
set -eu; mkdir -p "$1"; CX=$((996300+$2)); CY=$((6506100-$3))
W="https://data.geopf.fr/wms-r?SERVICE=WMS&VERSION=1.3.0&REQUEST=GetMap&STYLES=&CRS=EPSG:2154"
for p in "HIGHRES mnt" "HIGHRES.MNS mns"; do l=${p% *}; f=${p#* }
  curl -sf -m 100 "$W&LAYERS=ELEVATION.ELEVATIONGRIDCOVERAGE.$l&BBOX=$((CX-2048)),$((CY-2048)),$((CX+2048)),$((CY+2048))&WIDTH=2048&HEIGHT=2048&FORMAT=image/x-bil;bits=32" -o "$1/core_$f.bil"; done
