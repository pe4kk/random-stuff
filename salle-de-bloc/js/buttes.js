// Salle inspirée des photos publiques de Climbing District Buttes-Chaumont (niveau d'escalade).
// Interprétation : le plan, les cotes et les blocs sont inventés, seul le style est repris.
import { MODELES } from './prises.js';

export function buttes(vide) {
  const s = vide(); s.nom = 'Buttes-Chaumont';
  s.salle = { l: 24, p: 18, tp: 4.6, tf: 'tour', sol: '#6b5546', tapis: '#3d4048', mur: '#2c3438', lum: 'jour', plaf: 'beton' };
  const N = 'noyer', B = 'bois';
  const mur = (id, x, z, ry, w, l1, a1, l2, a2, bd = '', c1 = B, c2 = B) => s.murs.push({ id, x, z, ry, w, l1, a1, l2, a2, c1, c2, bd, c3: N });
  // à gauche, du devant vers le fond
  mur('G1', -11.5, 6.3, 90, 4.2, 4.6, -6, 0, 0); mur('G2', -11.5, 2.1, 90, 4.2, 4.6, 9, 0, 0, 'monte');
  mur('G3', -11.5, -2.1, 90, 4.2, 4.6, 9, 0, 0); mur('G4', -11.5, -6.3, 90, 4.2, .6, 0, 4.4, 26, 'descend');
  // au fond : le pan, un passage sombre, un grand mur
  mur('P1', -8.5, -8.4, 0, 6, 4.6, 8, 0, 0, 'chevron'); mur('PAN', -2.25, -8.4, 0, 6.5, .9, 0, 4, 30); mur('P3', 7.75, -8.4, 0, 7.5, 2.1, 0, 2.7, 20, 'monte');
  // à droite, du fond vers le devant
  mur('D1', 11.5, -6.3, -90, 4.2, 4.6, 0, 0, 0, 'descend'); mur('D2', 11.5, -2.1, -90, 4.2, 4.6, 14, 0, 0);
  mur('D3', 11.5, 2.1, -90, 4.2, 4.6, 14, 0, 0, 'monte'); mur('D4', 11.5, 6.3, -90, 4.2, 2.3, 5, 2.4, 52, '', B, N);
  // devant : la grande montagne de bois foncé
  mur('M1', 8.6, 8.4, 180, 5.8, 4.6, 16, 0, 0); mur('M2', 2.85, 8.4, 180, 5.7, 4.6, 5, 0, 0, 'monte');
  mur('M3', -2.85, 8.4, 180, 5.7, 4.6, 5, 0, 0, 'descend'); mur('M4', -8.6, 8.4, 180, 5.8, 4.6, -8, 0, 0);
  const M = Object.fromEntries(s.murs.map(m => [m.id, m]));

  let g = 19; const al = () => { g = (g * 16807) % 2147483647; return g / 2147483647; }, de = l => l[al() * l.length | 0]; // hasard fixe
  const poses = []; s.blocs = [];
  const libre = (par, u, h, r) => !poses.some(p => p.par === par && Math.hypot(p.u - u, p.h - h) < (p.r + r) * (par === 'PAN' ? .8 : 1));
  function pose(t, par, u, h, plus, k = 1, force) { // h : distance depuis le bas du mur, le long du mur
    const m = M[par], r = Math.max(...MODELES[t].dim.slice(0, 2)) / 220 * k; let v = h, seg = 0;
    if (m.l2 && h > m.l1) { v = h - m.l1; seg = 1; }
    if (Math.abs(u) > m.w / 2 - r || (!force && !libre(par, u, h, r))) return false;
    if (m.l2 && Math.abs(h - m.l1) < r * .8) return false;
    poses.push({ par, u, h, r });
    s.items.push({ id: 'i' + s.items.length, t, par, seg, u: +u.toFixed(3), v: +v.toFixed(3), r: 0, s: k, ...plus }); return true;
  }
  // volumes gris anguleux, en petits groupes
  for (const [par, u, h, r, t = 'vol-eclat', k = 1, c = '#8d929a'] of [['G2', -1.2, 2.6, 20], ['G2', -.9, 1.5, 200], ['G3', .9, 3.4, -30], ['G3', 1.1, 2.3, 150], ['G3', .4, 1.4, 60, 'vol-eclat', .8], ['P1', 1.9, 2.9, 10], ['P3', -2.4, 1.4, 100], ['P3', 2.6, 3.3, 0, 'vol-pyramide', 1, '#8d929a'],
    ['D1', .7, 3.1, 160], ['D2', -.9, 1.5, 30, 'vol-pyramide', 1.1], ['D2', .8, 3.2, 10, 'vol-dome', .9, '#2a2c31'], ['D3', 1.1, 1.6, -60], ['M1', -.9, 2.1, 20, 'vol-pyramide', 1.2, '#dcb988'], ['M1', 1.2, 3.3, 190], ['M2', -1.4, 3.1, 40], ['M2', 1.6, 3.2, 200, 'vol-eclat', .7], ['M3', -1.6, 3, 10, 'vol-eclat', .8], ['M3', 1.3, 3.4, 130], ['M4', .3, 2.4, 0, 'vol-hexagone', 1, '#dcb988'], ['G1', -.4, 2.5, 20, 'vol-diamant', 1, '#dcb988']])
    if (pose(t, par, u, h, { c }, k)) s.items.at(-1).r = r;

  const STYLES = {
    facile: { m: ['bac-classique', 'bac-large', 'bac-mini', 'trou-anneau'], fin: 'grain', pas: .5 },
    reglette: { m: ['reglette-plate', 'reglette-arc', 'reglette-micro', 'trou-bidoigt'], fin: 'duo', pas: .6 },
    macro: { m: ['macro-os', 'macro-haricot', 'macro-dune', 'aplat-lune'], fin: 'lisse', pas: .85 },
    pince: { m: ['pince-sablier', 'pince-droite', 'colonnette', 'aplat-galet'], fin: 'duo', pas: .62 },
    boule: { m: ['aplat-boule', 'aplat-galet', 'macro-disque', 'aplat-lune'], fin: 'grain', pas: .7 },
  };
  function bloc(nom, c, cot, par, u, derive, style) {
    const id = 'b' + (s.blocs.length + 1), S = STYLES[style], m = M[par], haut = m.l1 + m.l2 - .35; s.blocs.push({ id, nom, c, cot });
    const met = (t, h, du, plus = {}, k = 1) => { const x = Math.max(-m.w / 2 + .4, Math.min(m.w / 2 - .4, u + derive * (h - 1) / 3 + du)); for (let e = 0; e < 14; e++) if (pose(t, par, x + (al() - .5) * e * .09, h + (al() - .5) * e * .06, { bloc: id, fin: S.fin, ...plus }, k * (t.startsWith('pied') ? 1 : 1.25))) { s.items.at(-1).r = Math.round((al() - .5) * 50 / 5) * 5; return s.items.at(-1); } };
    const d = met(S.m[0], 1.05, 0, { role: 'depart' }); if (d) d.r = 0;
    let cote = 1; for (let h = 1.05 + S.pas; h < haut - .3; h += S.pas) { met(de(S.m), h, cote * (.2 + al() * .22)); cote = -cote; }
    const t = met(style === 'macro' ? 'aplat-lune' : 'bac-large', haut, 0, { role: 'top' }); if (t) t.r = 0;
    for (const h of [.35, .5, 1.5, 2.2]) met(de(['pied-jib', 'pied-lame']), h, (al() - .5) * 1.1);
  }
  const V = '#7a3fb0', R = '#d92b3a', K = '#23252b', J = '#f4c414', G = '#1f8a5a', C = '#2070c9', W = '#f3f1ea', O = '#ef6a1f', P = '#f07fb0';
  bloc('Rue de Meaux', J, '4', 'G1', -1.2, .3, 'facile'); bloc('Première séance', G, '4+', 'G1', 1.2, -.2, 'facile');
  bloc('Diagonale', V, '6A', 'G2', -.9, 1.6, 'pince'); bloc('Canal', C, '5+', 'G2', 1.3, -.4, 'boule'); bloc('Les os rouges', R, '6C', 'G3', -1, .2, 'macro'); bloc('Jaurès', G, '5', 'G3', 1.2, .1, 'boule');
  bloc('Projecteur', K, '7A', 'G4', -.9, .4, 'reglette'); bloc('Contre-plongée', O, '6B+', 'G4', 1, -.3, 'facile');
  bloc('Petite montagne', P, '5+', 'P1', -1.9, .5, 'boule'); bloc('Entracte', C, '6A+', 'P1', .6, .3, 'pince');
  bloc('Double séance', R, '6B', 'P3', -1.6, .3, 'macro'); bloc('Bobine', J, '5', 'P3', .6, -.3, 'facile'); bloc('Générique', V, '6C+', 'P3', 3, -.4, 'reglette');
  bloc('Rideau', K, '6B', 'D1', -1.1, .4, 'macro'); bloc('Strapontin', J, '4+', 'D1', 1.4, 0, 'facile'); bloc('Grande ourse', V, '6C', 'D2', 0, .4, 'macro');
  bloc('Bergeyre', R, '6A', 'D3', -1.2, .9, 'pince'); bloc('La cabine', G, '7A+', 'D4', -.8, .3, 'pince'); bloc('Plafonnier', W, '7B', 'D4', 1, -.2, 'reglette');
  bloc('Belvédère', O, '5+', 'M1', -2, .3, 'facile'); bloc('Le lac', C, '6B', 'M1', 1.1, .2, 'boule');
  bloc('Face nord', V, '6A+', 'M2', -1.4, 1.9, 'macro'); bloc('Le sommet', K, '6C+', 'M3', -1, -.6, 'macro'); bloc('Face sud', R, '5', 'M3', 1.5, -.5, 'facile');
  bloc('Temple de la Sibylle', P, '4', 'M4', -1.7, .4, 'facile'); bloc('Passerelle', G, '6A', 'M4', 1.6, -.4, 'reglette');
  // le pan, couvert de prises bleues, noires et blanches
  s.blocs.push({ id: 'pan', nom: 'Le pan', c: C, cot: '7A' });
  const T = ['macro-haricot', 'macro-os', 'aplat-lune', 'aplat-galet', 'pince-sablier', 'bac-large', 'bac-classique', 'aplat-boule', 'reglette-arc', 'bac-mini', 'trou-anneau', 'pince-droite', 'reglette-plate', 'pied-jib'];
  for (let i = 0; i < 620; i++) { const t = T[Math.min(13, i / 620 * 6 + al() * 9 | 0)]; if (pose(t, 'PAN', (al() - .5) * 6.2, 1.3 + al() * 3.4, { bloc: 'pan', fin: de(['grain', 'grain', 'lisse', 'duo']), c: de([C, C, K, W, W]) }, i < 200 ? 1.3 : 1.1)) s.items.at(-1).r = Math.round((al() - .5) * 70) * 5; }
  s.actif = 'b5';

  s.deco = [['tremie', 1.6, -1.5, 0, '#22262b'], ['grandtapis', -.2, 2.5, 0, '#cfc6b4'], ['canape', -1.4, 1.5, 0, '#8d7a62'], ['canape', 1.3, 1.5, 0, '#8d7a62'], ['tablebasse', 0, 2.6, 0, '#23252b'], ['pouf', -1.3, 3.3, 0, '#d9ccb3'], ['cheval', -2.4, -1.5, 90, '#6e3520'], ['cheval', 1.6, 3.7, 180, '#a9825a'],
    ['bar', 6.3, -.2, -90, '#d9b483'], ['lampes', 5, -.2, 90, '#ffb347'], ['lampes', 0, 2.5, 0, '#ffb347'], ['plante', 6.7, 2.4, 0, '#f2efe8'], ['plante', -3.3, 1.4, 40, '#f2efe8'], ['plante', 6.7, -2.6, 80, '#f2efe8'],
    ['rack', -5.7, -2.6, 90, '#23252b'], ['etagere', -7, 2.2, 90, '#c99f6b'], ['grimpeur', -3.6, 6.2, 10, '#22a6c7'], ['grimpeur', -8.2, -1.6, -80, '#d92b3a'], ['grimpeur', 7.9, -5.6, 200, '#f4c414']]
    .map(([t, x, z, ry, c], i) => ({ id: 'd' + i, t, x, z, ry, c }));
  return s;
}
