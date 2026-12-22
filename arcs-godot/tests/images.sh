#!/bin/bash
# images.sh points.txt prefixe : une image de jeu par ligne « x z cap »
. "$(dirname "$0")/env.sh"; SP=$1 OUTF=$2 ecran --fixed-fps 20 -s $T/images.gd -- "${@:3}" | grep -A2 "SCRIPT\|SHADER"
