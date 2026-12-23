#!/usr/bin/env python3
"""Temps d'or, d'argent et de bronze et course d'exemple -> data/chronos.json
usage : tests/banc.sh chrono 0 --ecrire=X/lent ; ... 1 ... ; idem « --ecrire=X/vite --schuss » et « --ecrire=X/tenu --tenu » ; puis make_medals.py X"""
import json, sys, os
X = sys.argv[1]; R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
rd = lambda n: {k: v for h in '01' for k, v in json.load(open(f'{X}/{n}_{h}.json')).items()}
L, V, T = rd('lent'), rd('vite'), rd('tenu'); out = {}
for k, l in L.items():
    best = min(r[k]['t'] for r in (L, V, T) if k in r); g, b = best * 1.08, max(l['t'] * 1.12, best * 1.25)
    out[k] = {'or': round(g, 1), 'argent': round((g * 1.15 + b) / 2.15, 1), 'bronze': round(b, 1), 'ghost': l['ghost']}
json.dump(out, open(f'{R}/data/chronos.json', 'w'), separators=(',', ':'), ensure_ascii=False)
print(len(out), 'parcours'); print({k: (v['or'], v['argent'], v['bronze']) for k, v in list(out.items())[:6]})
