#!/usr/bin/env python3
"""Temps d'or, d'argent et de bronze et course d'exemple -> data/chronos.json
usage : tests/banc.sh humain 0/3 tenu,souple 2 --ecrire=X/hum_0.json ; 1/3 ... ; 2/3 ... ; puis make_medals.py X
Le robot joue au clavier comme un humain (réaction 0,2 s, visée imparfaite) ; or = sa meilleure descente + 4 %, argent + 20 %, bronze + 50 % (+ 90 % en forêt)."""
import json, sys, os, glob
X = sys.argv[1]; R = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); D = {}; out = {}
for f in sorted(glob.glob(X + '/hum_[0-9].json')): D.update(json.load(open(f)))
for k, r in D.items():
    ok = [x for m in ('souple', 'tenu') for x in r.get(m, []) if x['ok']]
    if not ok: print('??', k); continue
    b = min(x['t'] for x in ok); g = min(ok, key=lambda x: (x['falls'], x['t']))      # exemple : la plus propre
    out[k] = {'or': round(b * 1.04, 1), 'argent': round(b * 1.2, 1), 'bronze': round(b * (1.9 if k.startswith('Forêt') else 1.5), 1), 'ghost': g['ghost']}
json.dump(out, open(f'{R}/data/chronos.json', 'w'), separators=(',', ':'), ensure_ascii=False); print(len(out), 'parcours')
