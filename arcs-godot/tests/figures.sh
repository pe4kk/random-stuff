#!/bin/bash
# figures.sh sortie tremplin km/h steer flip grab [images] : film d'une figure
. "$(dirname "$0")/env.sh"; o=$1; shift; ecran -s $T/figures.gd -- $1 $2 $3 $4 $5 $o ${6:-8} | grep -A2 "SCRIPT\|SHADER\|FIGURE"
