#!/bin/bash
# photo.sh sortie.png secondes [--route=… --vmax=… --side=angle,distance,hauteur --cam=x,y,z --look=x,y,z …] : une image du jeu
. "$(dirname "$0")/env.sh"; O=$1; N=$2; shift 2; ecran -- --shot="$O" --sim=$N --frames=6 "$@" | grep -E "SCRIPT|SHADER|CHUTE|FIN"
