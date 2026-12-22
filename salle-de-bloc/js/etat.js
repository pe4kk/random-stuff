// Données d'une salle : création, salle d'exemple, vérification d'une sauvegarde importée.
import { MODELES } from './prises.js';
import { DECOS } from './scene.js';
import { buttes } from './buttes.js';

export const COTATIONS = ['3', '4', '4+', '5', '5+', '6A', '6A+', '6B', '6B+', '6C', '6C+', '7A', '7A+', '7B', '7B+', '7C', '7C+', '8A', '8A+', '8B'];
export const COULEURS = ['#f4c414', '#ef6a1f', '#d92b3a', '#f07fb0', '#7a3fb0', '#2059c9', '#22a6c7', '#1f9d55', '#a5cf2a', '#f3f1ea', '#23252b', '#8a5a36'];
export const FINITIONS = { grain: 'Grainée', lisse: 'Lisse', duo: 'Bi-matière' };
export const PROFILS = {
  Dalle: { l1: 4.2, a1: -12, l2: 0, a2: 0 },
  Vertical: { l1: 4, a1: 0, l2: 0, a2: 0 },
  'Léger dévers': { l1: 4.2, a1: 15, l2: 0, a2: 0 },
  'Gros dévers': { l1: .5, a1: 0, l2: 4.4, a2: 40 },
  Cassé: { l1: 2, a1: -5, l2: 2.4, a2: 25 },
  Toit: { l1: 2.4, a1: 5, l2: 1.8, a2: 85 },
};
let n = 0;
export const uid = () => Date.now().toString(36) + (n++).toString(36);

export const vide = () => ({
  v: 1, nom: 'Ma salle', salle: { l: 14, p: 11, tp: 7.5, tf: 'fond', plaf: 'clair', sol: '#d3b48c', tapis: '#27407f', mur: '#e9e4da', lum: 'jour' },
  murs: [], deco: [], items: [], blocs: [{ id: 'b1', nom: 'Premier bloc', c: '#d92b3a', cot: '5' }], actif: 'b1',
});

export const SALLES = { buttes: () => buttes(vide), exemple };
function exemple() {
  const s = vide(), mur = (id, x, z, ry, w, prof, c1, c2) => s.murs.push({ id, x, z, ry, w, ...PROFILS[prof], c1, c2: c2 || c1 });
  mur('A', -4.5, -3.9, 0, 3, 'Dalle', '#f2efe8');
  mur('B', -1.5, -3.9, 0, 3, 'Cassé', '#f2efe8', '#e8836b');
  mur('C', 1.5, -3.9, 0, 3, 'Gros dévers', '#27407f', 'bois');
  mur('E', 4.1, -3.55, -17.7, 2.31, 'Vertical', '#e8836b');
  mur('D', 5.2, -1.2, -90, 4, 'Toit', '#f2efe8', '#27407f');
  mur('F', -6.05, -1.8, 90, 4, 'Léger dévers', 'bois');
  const vol = (id, t, par, seg, u, v, r, k, c) => s.items.push({ id, t, par, seg, u, v, r, s: k, c });
  vol('v1', 'vol-pyramide', 'A', 0, .5, 1.9, 0, 1, '#27407f');
  vol('v2', 'vol-diamant', 'B', 1, -.7, 1.1, 20, 1, '#f2efe8');
  vol('v3', 'vol-hexagone', 'F', 0, -.5, 2.3, 0, 1.1, '#e8836b');
  vol('v4', 'vol-aile', 'E', 0, 0, 2.2, 25, 1, '#f2efe8');
  s.blocs = [];
  const bloc = (id, nom, c, cot, par, fin, l) => {
    s.blocs.push({ id, nom, c, cot });
    l.forEach(([t, seg, u, v, r = 0, k = 1, role], i) => s.items.push({ id: id + i, t, par, seg, u, v, r, s: k, bloc: id, role, fin }));
  };
  bloc('b1', 'Petit poucet', '#f4c414', '4', 'A', 'grain', [
    ['bac-classique', 0, -1, 1.1, 0, 1, 'depart'], ['pied-jib', 0, -1.1, .4], ['pied-jib', 0, -.6, .55], ['bac-mini', 0, -.55, 1.65, -15],
    ['reglette-arc', 0, -1, 2.15], ['bac-classique', 0, -.45, 2.65, 10], ['pied-lame', 0, -1.15, 1.6], ['bac-mini', 0, -.95, 3.1], ['bac-large', 0, -.4, 3.65, 0, 1, 'top']]);
  bloc('b2', 'Équilibre', '#1f9d55', '6A', 'A', 'duo', [
    ['aplat-galet', 0, .5, 1.05, 0, 1, 'depart'], ['pied-lame', 0, .3, .4], ['pied-jib', 0, .8, .5], ['reglette-micro', 0, 1.15, 1.7, 20], ['aplat-boule', 0, .55, 2.75], ['reglette-plate', 0, 1.1, 3.05, -10], ['aplat-lune', 0, .7, 3.7, 0, 1, 'top']]);
  bloc('b3', 'La vague', '#2059c9', '6B', 'B', 'duo', [
    ['pince-sablier', 0, .2, 1, 0, 1, 'depart'], ['pied-jib', 0, 0, .35], ['pied-jib', 0, .6, .5], ['reglette-arc', 0, .7, 1.6], ['macro-haricot', 1, .65, .5, -20], ['pince-droite', 1, .1, 1.05, 15], ['aplat-boule', 1, .8, 1.45], ['bac-large', 1, .3, 2.1, 0, 1, 'top']]);
  bloc('b4', 'Gros bras', '#d92b3a', '6C+', 'C', 'grain', [
    ['bac-large', 1, -.8, .55, 0, 1, 'depart'], ['pied-lame', 0, -1, .25], ['pied-jib', 0, -.5, .3], ['bac-classique', 1, -.2, 1.15, -20], ['pince-droite', 1, .45, 1.6, 30], ['colonnette', 1, -.3, 2.1, -10], ['trou-anneau', 1, .5, 2.65], ['bac-mini', 1, -.1, 3.2], ['pied-jib', 1, .1, .7], ['bac-large', 1, .6, 3.85, 0, 1, 'top']]);
  bloc('b5', 'Sous le toit', '#f07fb0', '7A', 'D', 'lisse', [
    ['reglette-plate', 0, .9, .9, 0, 1, 'depart'], ['pied-jib', 0, .6, .4], ['pied-jib', 0, 1.2, .45], ['pince-sablier', 0, .3, 1.5, 20], ['macro-dune', 0, -.6, 1.95], ['bac-classique', 1, -.3, .45], ['trou-bidoigt', 1, .3, .8], ['bac-large', 1, -.2, 1.45, 0, 1, 'top']]);
  bloc('b6', 'Grand écart', '#7a3fb0', '5+', 'F', 'grain', [
    ['bac-classique', 0, 1.1, 1, 0, 1, 'depart'], ['pied-jib', 0, .9, .4], ['pied-lame', 0, 1.4, .45], ['aplat-galet', 0, .75, 1.7, 15], ['bac-mini', 0, 1.3, 2.2], ['reglette-arc', 0, .7, 2.75, -10], ['bac-classique', 0, 1.2, 3.2], ['bac-large', 0, .7, 3.85, 0, 1, 'top']]);
  s.deco = [
    { id: 'd1', t: 'comptoir', x: -4.3, z: 4.3, ry: 180, c: '#e8836b' }, { id: 'd2', t: 'banc', x: 0, z: 2.9, ry: 180, c: '#c99f6b' },
    { id: 'd3', t: 'etagere', x: 6.6, z: 3.6, ry: -90, c: '#c99f6b' }, { id: 'd4', t: 'plante', x: -6.3, z: 2.7, ry: 0, c: '#f2efe8' },
    { id: 'd5', t: 'plante', x: 6.4, z: 5, ry: 60, c: '#e8836b' }, { id: 'd6', t: 'grimpeur', x: .3, z: -1.1, ry: 150, c: '#22a6c7' }];
  s.actif = 'b4';
  return s;
}

// Une sauvegarde collée par quelqu'un n'est pas fiable : on ne garde que ce qu'on connaît.
export function nettoie(o) {
  if (!o || typeof o !== 'object' || !Array.isArray(o.murs)) throw Error('format');
  const d = vide(), S = o.salle || {};
  const num = (v, a, b, def) => Number.isFinite(+v) && v !== null ? Math.min(b, Math.max(a, +v)) : def;
  const col = (v, def) => /^#[0-9a-f]{6}$/i.test(v) ? v : def, colm = (v, def) => v === 'bois' || v === 'noyer' ? v : col(v, def);
  const txt = (v, def) => typeof v === 'string' ? v.slice(0, 40) : def, id = v => /^\w{1,30}$/.test(v) ? String(v) : uid();
  const li = v => Array.isArray(v) ? v.filter(x => x && typeof x === 'object').slice(0, 2000) : [];
  const vec = v => Array.isArray(v) && v.length === 3 && v.every(Number.isFinite) ? v : null;
  const l = num(S.l, 8, 24, 14), p = num(S.p, 7, 18, 11), X = l / 2, Z = p / 2;
  d.nom = txt(o.nom, d.nom);
  d.salle = { l, p, tp: num(S.tp, 3, S.tf === 'tour' ? Math.min(l, p) / 2 - 1 : p, 7.5), tf: S.tf === 'tour' ? 'tour' : 'fond', plaf: S.plaf === 'beton' ? 'beton' : 'clair', sol: col(S.sol, d.salle.sol), tapis: col(S.tapis, d.salle.tapis), mur: col(S.mur, d.salle.mur), lum: S.lum === 'soir' ? 'soir' : 'jour' };
  d.murs = li(o.murs).slice(0, 60).map(m => ({ id: id(m.id), x: num(m.x, -X, X, 0), z: num(m.z, -Z, Z, 0), ry: num(m.ry, -360, 360, 0), w: num(m.w, 1, 8, 3),
    l1: num(m.l1, .3, 5, 4), a1: num(m.a1, -30, 60, 0), l2: num(m.l2, 0, 5, 0), a2: num(m.a2, -30, 90, 0), c1: colm(m.c1, '#f2efe8'), c2: colm(m.c2, '#f2efe8'), bd: ['monte', 'descend', 'chevron'].includes(m.bd) ? m.bd : '', c3: colm(m.c3, 'noyer') }));
  d.deco = li(o.deco).slice(0, 200).filter(x => Object.hasOwn(DECOS, x.t)).map(x => ({ id: id(x.id), t: x.t, x: num(x.x, -X, X, 0), z: num(x.z, -Z, Z, 0), ry: num(x.ry, -360, 360, 0), c: col(x.c, '#c99f6b') }));
  const blocs = li(o.blocs).map(b => ({ id: id(b.id), nom: txt(b.nom, 'Bloc'), c: col(b.c, '#d92b3a'), cot: COTATIONS.includes(b.cot) ? b.cot : '5' }));
  if (blocs.length) d.blocs = blocs;
  d.actif = d.blocs.some(b => b.id === o.actif) ? o.actif : d.blocs[0].id;
  const murs = new Set(d.murs.map(m => m.id)), vols = new Set();
  const its = li(o.items).filter(i => Object.hasOwn(MODELES, i.t));
  const lit = i => {
    const v = MODELES[i.t].fam === 'volume', b = { id: id(i.id), t: i.t, par: i.par, r: num(i.r, -360, 360, 0), s: num(i.s, .5, 2, 1) };
    if (murs.has(i.par)) Object.assign(b, { seg: i.seg ? 1 : 0, u: num(i.u, -4, 4, 0), v: num(i.v, 0, 5, 1) });
    else if (!v && vols.has(i.par) && vec(i.p) && vec(i.n)) Object.assign(b, { p: i.p, n: i.n });
    else return;
    if (v) { b.c = col(i.c, '#f2efe8'); vols.add(b.id); }
    else {
      b.bloc = d.blocs.some(x => x.id === i.bloc) ? i.bloc : d.actif;
      b.fin = Object.hasOwn(FINITIONS, i.fin) ? i.fin : 'grain'; b.m = i.m ? 1 : 0; if (col(i.c, '')) b.c = i.c;
      if (['depart', 'top'].includes(i.role)) b.role = i.role;
    }
    d.items.push(b);
  };
  its.filter(i => MODELES[i.t].fam === 'volume').forEach(lit);
  its.filter(i => MODELES[i.t].fam !== 'volume').forEach(lit);
  return d;
}
