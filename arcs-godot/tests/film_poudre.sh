#!/bin/bash
# film_poudre.sh x z sortie [images] [secondes avant la première image] : virages en poudreuse, en images
. "$(dirname "$0")/env.sh"; ecran --fixed-fps 30 -s $T/film_poudre.gd -- "$@" | grep -A2 "SCRIPT\|SHADER\|FILM"
