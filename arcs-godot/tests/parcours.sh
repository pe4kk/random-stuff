#!/bin/bash
# parcours.sh : 4 descentes et 5 slaloms en pilotage automatique, sans image
. "$(dirname "$0")/env.sh"
r(){ n=$1; shift; echo "$n: $(timeout 110 "$GODOT" --headless --path "$JEU" --quit-after 3 -- --sim=300 --log=1 "$@" 2>&1 | grep -E 'FIN|CHUTE|SCRIPT|SLALOM|SAUT' | tr '\n' ' ')"; }
r "Belv+Cach 60" --route=Belvédère,Cachette --vmax=60 & r "Belv+Cach 130" --route=Belvédère,Cachette --vmax=130 & r "Mont-Blanc 60" --route=Mont-Blanc --vmax=60 & r "Mont-Blanc 130" --route=Mont-Blanc --vmax=130 & wait
for v in 45 55 65 75 85; do r "Slalom $v" --slalom=1 --vmax=$v & done; wait
