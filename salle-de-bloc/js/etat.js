// Données d'une salle : création, contrôles, conversions, lecture d'une sauvegarde.
import { MODELES } from './prises.js';
import { DECOS, pans, hauteur } from './scene.js';
import { buttes } from './buttes.js';

export const COTATIONS = ['3', '4', '4+', '5', '5+', '6A', '6A+', '6B', '6B+', '6C', '6C+', '7A', '7A+', '7B', '7B+', '7C', '7C+', '8A', '8A+', '8B'];
export const NIVEAUX = [['3 à 4+', 0, 2], ['5, 5+', 3, 4], ['6A à 6B+', 5, 8], ['6C à 7A+', 9, 12], ['7B et +', 13, 19]];
export const STYLES = ['Équilibre', 'Technique', 'Force', 'Coordination', 'Continuité'];
export const ETATS = ['Idée', 'À monter', 'Ouvert', 'À brosser', 'À démonter'];
export const COULEURS = ['#f4c414', '#ef6a1f', '#d92b3a', '#f07fb0', '#7a3fb0', '#2059c9', '#22a6c7', '#1f9d55', '#a5cf2a', '#f3f1ea', '#23252b', '#8a5a36'];
export const NOMS_COULEURS = ['Jaune', 'Orange', 'Rouge', 'Rose', 'Violet', 'Bleu', 'Turquoise', 'Vert', 'Vert clair', 'Blanc', 'Noir', 'Marron'];
export const FINITIONS = { grain: 'grainée', lisse: 'lisse', duo: 'bi-matière' };
export const TAILLES = [['XS', .6], ['S', .8], ['M', 1], ['L', 1.3], ['XL', 1.6]];
export const PROFILS = {
  Dalle: { l1: 4.2, a1: -12, l2: 0, a2: 0 }, Vertical: { l1: 4, a1: 0, l2: 0, a2: 0 }, 'Léger dévers': { l1: 4.2, a1: 15, l2: 0, a2: 0 },
  'Gros dévers': { l1: .5, a1: 0, l2: 4.4, a2: 40 }, Cassé: { l1: 2, a1: -5, l2: 2.4, a2: 25 }, Toit: { l1: 2.4, a1: 5, l2: 1.8, a2: 85 },
};
export const MAX = { murs: 100, items: 2000, deco: 200, blocs: 400 };
let n = 0;
export const uid = () => 'x' + Date.now().toString(36) + (n++).toString(36);
export const estVol = i => MODELES[i.t].fam === 'volume', estPied = i => i.role === 'pied' || MODELES[i.t].fam === 'pied';
export const GESTES = ['Croisé', 'Jeté', 'Talon', 'Contrepointe', 'Adhérence', 'Rejoint'];
export const nomMur = (E, m) => m.sect || `Mur ${E.murs.indexOf(m) + 1}`;
export const cote = (m, i) => (i.seg ? m.l1 : 0) + i.v; // distance depuis le bas, le long du mur
export function pan(m, h) { return m.l2 > 0 && h > m.l1 ? { seg: 1, v: Math.min(h - m.l1, m.l2) } : { seg: 0, v: Math.max(0, Math.min(h, m.l1)) }; }
export function murDe(E, i) { for (let k = 0; i && k < 9; k++) { const m = E.murs.find(m => m.id === i.par); if (m) return m; i = E.items.find(x => x.id === i.par); } return null; }

export const vide = () => ({
  v: 2, nom: 'Ma salle', salle: { l: 14, p: 11, h: 6, tp: 7.5, tf: 'fond', plaf: 'clair', sol: '#d3b48c', tapis: '#27407f', mur: '#e9e4da', lum: 'jour' },
  murs: [], deco: [], items: [], blocs: [{ id: 'b1', nom: 'Premier bloc', c: '#d92b3a', cot: '5', seq: [] }], actif: 'b1',
});

// Géométrie au sol
export const bords = m => { const a = m.ry * Math.PI / 180, c = Math.cos(a) * m.w / 2, s = Math.sin(a) * m.w / 2; return [[m.x - c, m.z + s], [m.x + c, m.z - s]]; };
function croise(a, b) { // deux murs se traversent-ils au sol ? (20 cm de tolérance aux bouts)
  const r = m => { const [p, q] = bords(m), k = Math.min(.45, .2 / m.w); return [[p[0] + (q[0] - p[0]) * k, p[1] + (q[1] - p[1]) * k], [q[0] + (p[0] - q[0]) * k, q[1] + (p[1] - q[1]) * k]]; };
  const [p, q] = r(a), [s, t] = r(b), o = (u, v, w) => (v[0] - u[0]) * (w[1] - u[1]) - (v[1] - u[1]) * (w[0] - u[0]);
  if (o(p, q, s) * o(p, q, t) < 0 && o(s, t, p) * o(s, t, q) < 0) return true;
  const pres = (u, x, y) => { const L = (y[0] - x[0]) ** 2 + (y[1] - x[1]) ** 2, k = Math.max(0, Math.min(1, ((u[0] - x[0]) * (y[0] - x[0]) + (u[1] - x[1]) * (y[1] - x[1])) / L)); return Math.hypot(u[0] - x[0] - k * (y[0] - x[0]), u[1] - x[1] - k * (y[1] - x[1])) < .15; };
  return pres(p, s, t) || pres(q, s, t) || pres(s, p, q) || pres(t, p, q);
}
export function alertes(E) {
  const l = [], s = E.salle;
  E.murs.forEach((m, i) => {
    if (hauteur(m) > s.h - .35) l.push(`${nomMur(E, m)} dépasse le plafond (${hauteur(m).toFixed(1).replace('.', ',')} m pour ${(s.h - .3).toFixed(1).replace('.', ',')} m).`);
    if (bords(m).some(([x, z]) => Math.abs(x) > s.l / 2 + .05 || Math.abs(z) > s.p / 2 + .05)) l.push(`${nomMur(E, m)} sort de la pièce.`);
    E.murs.slice(i + 1).forEach(o => { if (croise(m, o)) l.push(`${nomMur(E, m)} et ${nomMur(E, o)} se chevauchent (murs ${i + 1} et ${E.murs.indexOf(o) + 1}).`); });
  });
  return l;
}
export function placeLibre(E, m) { // premier emplacement sans chevauchement, du centre vers les bords
  const s = E.salle, c = []; for (let x = -s.l / 2 + m.w / 2; x <= s.l / 2 - m.w / 2 + .01; x += .5) for (let z = -s.p / 2 + 1.2; z <= s.p / 2 - .5; z += .8) c.push([x, z]);
  const loin = (x, z) => E.murs.every(o => { const [p, q] = bords(o); for (let k = 0; k <= 6; k++) for (const u of [-.5, -.25, 0, .25, .5]) if (Math.hypot(p[0] + (q[0] - p[0]) * k / 6 - x - u * m.w, p[1] + (q[1] - p[1]) * k / 6 - z) < 1.1) return false; return true; });
  const t = c.sort((a, b) => Math.hypot(...a) - Math.hypot(...b)).find(([x, z]) => loin(x, z)); [m.x, m.z] = t || [0, 0]; return !!t;
}
export function rentre(E) { // ramène dans la pièce ce qui en sort ; renvoie le nombre d'éléments déplacés
  let k = 0; const X = E.salle.l / 2 - .2, Z = E.salle.p / 2 - .2;
  for (const o of [...E.murs, ...E.deco]) { const x = Math.max(-X, Math.min(X, o.x)), z = Math.max(-Z, Math.min(Z, o.z)); if (x !== o.x || z !== o.z) { o.x = x; o.z = z; k++; } } return k;
}
// Après un changement de forme du mur, chaque prise garde sa distance au bas. Renvoie le nombre de prises ramenées au bord.
export function remappe(items, avant, mur, base) {
  let k = 0;
  for (const i of items) if (i.par === mur.id) {
    const b = base.get(i.id); if (!b || b.seg === undefined) continue; const h = cote(avant, b), W = mur.w / 2 - .05, u = Math.max(-W, Math.min(W, b.u)), p = pan(mur, h);
    if (Math.abs(u - b.u) > .01 && Math.abs(b.u) > mur.w / 2 || h > mur.l1 + mur.l2 + .01) k++;
    i.u = u; i.seg = p.seg; i.v = p.v;
  } return k;
}

export const SALLES = { buttes: () => buttes(vide), exemple, vide: () => ({ ...vide(), nom: 'Nouvelle salle' }) };
function exemple() {
  const s = vide(), mur = (id, x, z, ry, w, prof, sect, c1, c2) => s.murs.push({ id, x, z, ry, w, ...PROFILS[prof], sect, c1, c2: c2 || c1 });
  s.nom = 'Petite salle';
  mur('A', -4.5, -3.9, 0, 3, 'Dalle', 'La dalle', '#f2efe8'); mur('B', -1.5, -3.9, 0, 3, 'Cassé', 'Le cassé', '#f2efe8', '#e8836b'); mur('C', 1.5, -3.9, 0, 3, 'Gros dévers', 'Le dévers', '#27407f', 'bois');
  mur('E', 4.1, -3.55, -17.7, 2.31, 'Vertical', 'L\'angle', '#e8836b'); mur('D', 5.2, -1.2, -90, 4, 'Toit', 'Le toit', '#f2efe8', '#27407f'); mur('F', -6.05, -1.8, 90, 4, 'Léger dévers', 'Le bois', 'bois');
  const vol = (id, t, par, seg, u, v, r, k, c) => s.items.push({ id, t, par, seg, u, v, r, s: k, c });
  vol('v1', 'vol-pyramide', 'A', 0, .5, 1.9, 0, 1, '#27407f'); vol('v2', 'vol-diamant', 'B', 1, -.7, 1.1, 20, 1, '#f2efe8'); vol('v3', 'vol-hexagone', 'F', 0, -.5, 2.3, 0, 1.1, '#e8836b'); vol('v4', 'vol-aile', 'E', 0, 0, 2.2, 25, 1, '#f2efe8');
  s.blocs = [];
  const bloc = (id, nom, c, cot, style, par, fin, l, seq = []) => {
    s.blocs.push({ id, nom, c, cot, style, etat: 'Ouvert', seq: seq.map(([m, i]) => ({ m, i: id + i })) });
    l.forEach(([t, seg, u, v, r = 0, k = 1, role], i) => s.items.push({ id: id + i, t, par, seg, u, v, r, s: k, bloc: id, role, fin }));
  };
  bloc('b1', 'Petit poucet', '#f4c414', '4', 'Équilibre', 'A', 'grain', [
    ['bac-classique', 0, -1, 1.1, 0, 1, 'depart'], ['pied-jib', 0, -1.1, .4], ['pied-jib', 0, -.6, .55], ['bac-mini', 0, -.55, 1.65, -15], ['reglette-arc', 0, -1, 2.15], ['bac-classique', 0, -.45, 2.65, 10], ['pied-lame', 0, -1.15, 1.6], ['bac-mini', 0, -.95, 3.1], ['bac-large', 0, -.4, 3.65, 0, 1, 'top']]);
  bloc('b2', 'Équilibre', '#1f9d55', '6A', 'Équilibre', 'A', 'duo', [
    ['aplat-galet', 0, .5, 1.05, 0, 1, 'depart'], ['pied-lame', 0, .3, .4], ['pied-jib', 0, .8, .5], ['reglette-micro', 0, 1.15, 1.7, 20], ['aplat-boule', 0, .55, 2.75], ['reglette-plate', 0, 1.1, 3.05, -10], ['aplat-lune', 0, .7, 3.7, 0, 1, 'top']]);
  bloc('b3', 'La vague', '#2059c9', '6B', 'Coordination', 'B', 'duo', [
    ['pince-sablier', 0, .2, 1, 0, 1, 'depart'], ['pied-jib', 0, 0, .35], ['pied-jib', 0, .6, .5], ['reglette-arc', 0, .7, 1.6], ['macro-haricot', 1, .65, .5, -20], ['pince-droite', 1, .1, 1.05, 15], ['aplat-boule', 1, .8, 1.45], ['bac-large', 1, .3, 2.1, 0, 1, 'top']]);
  bloc('b4', 'Gros bras', '#d92b3a', '6C+', 'Force', 'C', 'grain', [
    ['bac-large', 1, -.8, .55, 0, 1, 'depart'], ['pied-lame', 0, -1, .25], ['pied-jib', 0, -.5, .3], ['bac-classique', 1, -.2, 1.15, -20], ['pince-droite', 1, .45, 1.6, 30], ['colonnette', 1, -.3, 2.1, -10], ['trou-anneau', 1, .5, 2.65], ['bac-mini', 1, -.1, 3.2], ['pied-jib', 1, .1, .7], ['bac-large', 1, .6, 3.85, 0, 1, 'top']],
    [['MG', 0], ['MD', 0], ['PG', 1], ['PD', 2], ['MD', 3], ['PD', 8], ['MG', 5], ['MD', 4], ['PG', 0], ['MD', 6], ['PD', 3], ['MG', 7], ['PG', 5], ['MD', 9], ['MG', 9]]);
  bloc('b5', 'Sous le toit', '#f07fb0', '7A', 'Force', 'D', 'lisse', [
    ['reglette-plate', 0, .9, .9, 0, 1, 'depart'], ['pied-jib', 0, .6, .4], ['pied-jib', 0, 1.2, .45], ['pince-sablier', 0, .3, 1.5, 20], ['macro-dune', 0, -.6, 1.95], ['bac-classique', 1, -.3, .45], ['trou-bidoigt', 1, .3, .8], ['bac-large', 1, -.2, 1.45, 0, 1, 'top']]);
  bloc('b6', 'Grand écart', '#7a3fb0', '5+', 'Technique', 'F', 'grain', [
    ['bac-classique', 0, 1.1, 1, 0, 1, 'depart'], ['pied-jib', 0, .9, .4], ['pied-lame', 0, 1.4, .45], ['aplat-galet', 0, .75, 1.7, 15], ['bac-mini', 0, 1.3, 2.2], ['reglette-arc', 0, .7, 2.75, -10], ['bac-classique', 0, 1.2, 3.2], ['bac-large', 0, .7, 3.85, 0, 1, 'top']]);
  s.deco = [{ id: 'd1', t: 'comptoir', x: -4.3, z: 4.3, ry: 180, c: '#e8836b' }, { id: 'd2', t: 'banc', x: 0, z: 2.9, ry: 180, c: '#c99f6b' }, { id: 'd3', t: 'etagere', x: 6.6, z: 3.6, ry: -90, c: '#c99f6b' }, { id: 'd4', t: 'plante', x: -6.3, z: 2.7, ry: 0, c: '#f2efe8' }, { id: 'd5', t: 'plante', x: 6.4, z: 5, ry: 60, c: '#e8836b' }, { id: 'd6', t: 'grimpeur', x: .3, z: -1.1, ry: 150, c: '#22a6c7' }];
  s.actif = 'b4'; return s;
}

// Une sauvegarde collée par quelqu'un n'est pas fiable : on ne garde que ce qu'on connaît, et on renumérote ce qui est douteux.
export function nettoie(o) {
  if (!o || typeof o !== 'object' || !Array.isArray(o.murs)) throw Error('format');
  const d = vide(), S = o.salle || {};
  const num = (v, a, b, def) => v !== null && v !== '' && Number.isFinite(+v) ? Math.min(b, Math.max(a, +v)) : def;
  const col = (v, def) => typeof v === 'string' && /^#[0-9a-f]{6}$/i.test(v) ? v : def, colm = (v, def) => v === 'bois' || v === 'noyer' ? v : col(v, def);
  const txt = (v, def, m = 40) => typeof v === 'string' && v.trim() ? v.slice(0, m) : def, dans = (v, l) => l.includes(v) ? v : undefined, date = v => typeof v === 'string' && /^\d{4}-\d\d-\d\d$/.test(v) ? v : undefined;
  const li = (v, m) => Array.isArray(v) ? v.filter(x => x && typeof x === 'object').slice(0, m) : [];
  const vec = v => Array.isArray(v) && v.length === 3 && v.every(x => typeof x === 'number' && Number.isFinite(x)) ? v : null;
  const pris = new Set(), registre = () => { const m = new Map(); return { neuf(x) { const s = typeof x === 'string' && /^\w{1,30}$/.test(x) && !pris.has(x) ? x : uid(); pris.add(s); if (x !== undefined && !m.has(x)) m.set(x, s); return s; }, lit: x => m.get(x) }; };
  const l = num(S.l, 8, 24, 14), p = num(S.p, 7, 18, 11), X = l / 2, Z = p / 2, rm = registre(), rb = registre(), ri = registre();
  d.nom = txt(o.nom, d.nom);
  d.salle = { l, p, h: num(S.h, 4, 9, 6), tp: num(S.tp, 3, 18, 7.5), tf: S.tf === 'tour' ? 'tour' : 'fond', plaf: S.plaf === 'beton' ? 'beton' : 'clair', sol: col(S.sol, d.salle.sol), tapis: col(S.tapis, d.salle.tapis), mur: col(S.mur, d.salle.mur), lum: S.lum === 'soir' ? 'soir' : 'jour' };
  d.murs = li(o.murs, MAX.murs).map(m => ({ id: rm.neuf(m.id), x: num(m.x, -X, X, 0), z: num(m.z, -Z, Z, 0), ry: num(m.ry, -360, 360, 0), w: num(m.w, 1, 8, 3), l1: num(m.l1, .3, 5, 4), a1: num(m.a1, -30, 60, 0), l2: num(m.l2, 0, 5, 0), a2: num(m.a2, -30, 90, 0),
    c1: colm(m.c1, '#f2efe8'), c2: colm(m.c2, '#f2efe8'), bd: dans(m.bd, ['monte', 'descend', 'chevron']) || '', c3: colm(m.c3, 'noyer'), sect: txt(m.sect, undefined) }));
  d.deco = li(o.deco, MAX.deco).filter(x => Object.hasOwn(DECOS, x.t)).map(x => ({ id: ri.neuf(x.id), t: x.t, x: num(x.x, -X, X, 0), z: num(x.z, -Z, Z, 0), ry: num(x.ry, -360, 360, 0), c: col(x.c, '#c99f6b') }));
  const blocs = li(o.blocs, MAX.blocs).map(b => ({ id: rb.neuf(b.id), nom: txt(b.nom, 'Bloc'), c: col(b.c, '#d92b3a'), cot: dans(b.cot, COTATIONS) || '5', style: dans(b.style, STYLES), etat: dans(b.etat, ETATS), ouvreur: txt(b.ouvreur, undefined), ouvert: date(b.ouvert), demonte: date(b.demonte), notes: txt(b.notes, undefined, 1000), pan: b.pan ? 1 : undefined, seqBrute: li(b.seq, 80) }));
  if (blocs.length) d.blocs = blocs;
  d.actif = d.blocs.find(b => b.id === rb.lit(o.actif))?.id || d.blocs[0].id;
  const connus = li(o.items, MAX.items), avantTri = connus.length;
  let reste = connus.filter(i => Object.hasOwn(MODELES, i.t)).sort((a, b) => estVol(b) - estVol(a)), vols = new Map();
  const inconnus = avantTri - reste.length;
  for (let tour = 0; tour < 6 && reste.length; tour++) reste = reste.filter(i => { // un volume avant ce qu'il porte
    const v = estVol(i), b = { t: i.t, r: num(i.r, -360, 360, 0), s: num(i.s, .5, 2, 1), m: i.m ? 1 : 0 }, m = d.murs.find(m => m.id === rm.lit(i.par)), pv = vols.get(i.par);
    if (m) Object.assign(b, { par: m.id, seg: i.seg && m.l2 ? 1 : 0, u: num(i.u, -4, 4, 0), v: num(i.v, 0, 5, 1) });
    else if (pv && vec(i.p) && vec(i.n) && Math.hypot(...i.n) > .1) Object.assign(b, { par: pv.id, p: i.p.map(x => Math.min(1, Math.max(-1, x))), n: i.n });
    else return true;
    if (pv && !m && o.v !== 2) b.r += pv.r; // avant la version 2, la prise suivait la rotation du volume
    b.id = ri.neuf(i.id);
    if (v) { b.c = col(i.c, '#f2efe8'); if (i.id !== undefined) vols.set(i.id, b); }
    else { b.bloc = rb.lit(i.bloc) || d.actif; b.fin = Object.hasOwn(FINITIONS, i.fin) ? i.fin : 'grain'; b.role = dans(i.role, ['depart', 'top', 'zone', 'pied']); if (col(i.c, '')) b.c = i.c; }
    d.items.push(b); return false;
  });
  const ids = new Set(d.items.map(i => i.id));
  for (const b of d.blocs) { b.seq = (b.seqBrute || []).filter(e => ['MG', 'MD', 'PG', 'PD'].includes(e.m) && (ids.has(ri.lit(e.i)) || (e.i === '' && e.m[0] === 'P'))).map(e => ({ m: e.m, i: ri.lit(e.i) || '', g: dans(e.g, GESTES) })); delete b.seqBrute; }
  const perdus = reste.length + inconnus, trop = Math.max(0, o.murs.length - MAX.murs) + Math.max(0, (o.items?.length || 0) - MAX.items);
  if (trop) Object.defineProperty(d, 'trop', { value: trop, enumerable: false });
  if (perdus) Object.defineProperty(d, 'perdus', { value: perdus, enumerable: false });
  return d;
}
