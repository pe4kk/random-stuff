// CATALOGUE DES PRISES
//
// Pour ajouter une vraie prise, ajouter une ligne à PRISES :
//   id      identifiant unique, à ne plus changer ensuite (il est dans les sauvegardes)
//   nom     nom affiché ; marque et ref sont facultatifs (affichés sous le nom)
//   fam     famille : bac, reglette, aplat, pince, trou, pied, macro
//   dim     [largeur, hauteur, profondeur] en centimètres, telles que données par le fabricant
//   forme   une des FORMES ci-dessous
//   et les réglages de cette forme (carre, creux, taille, courbe, bosses...)
import * as THREE from 'three';

export const FAMILLES = { bac: 'Bacs', reglette: 'Réglettes', aplat: 'Aplats', pince: 'Pinces', trou: 'Trous', pied: 'Pieds', macro: 'Macros', volume: 'Volumes' };

export const PRISES = [
  { id: 'bac-classique', nom: 'Bac classique', fam: 'bac', dim: [15, 10, 7], forme: 'bac', creux: .8 },
  { id: 'bac-large', nom: 'Bac large', fam: 'bac', dim: [24, 11, 8], forme: 'bac', creux: .8, carre: 3 },
  { id: 'bac-mini', nom: 'Mini bac', fam: 'bac', dim: [10, 8, 5], forme: 'bac', creux: .7 },
  { id: 'reglette-plate', nom: 'Réglette plate', fam: 'reglette', dim: [15, 5, 2.6], forme: 'reglette', carre: 4 },
  { id: 'reglette-arc', nom: 'Réglette arquée', fam: 'reglette', dim: [17, 6, 3.4], forme: 'reglette', carre: 3, courbe: .5 },
  { id: 'reglette-micro', nom: 'Micro réglette', fam: 'reglette', dim: [8, 3.5, 1.6], forme: 'reglette', carre: 4 },
  { id: 'aplat-boule', nom: 'Boule', fam: 'aplat', dim: [22, 22, 11], forme: 'dome' },
  { id: 'aplat-galet', nom: 'Galet', fam: 'aplat', dim: [28, 19, 7], forme: 'dome', bosses: .12 },
  { id: 'aplat-lune', nom: 'Demi-lune', fam: 'aplat', dim: [30, 15, 9], forme: 'reglette', carre: 2.2, courbe: -.35 },
  { id: 'pince-droite', nom: 'Pince droite', fam: 'pince', dim: [8, 18, 7], forme: 'dome', carre: 3.4 },
  { id: 'pince-sablier', nom: 'Pince sablier', fam: 'pince', dim: [13, 22, 7.5], forme: 'dome', carre: 3, taille: .45 },
  { id: 'colonnette', nom: 'Colonnette', fam: 'pince', dim: [9, 38, 7], forme: 'colonnette' },
  { id: 'trou-bidoigt', nom: 'Bidoigt', fam: 'trou', dim: [11, 10, 5.5], forme: 'trou', creux: .85, trou: .36 },
  { id: 'trou-anneau', nom: 'Anneau', fam: 'trou', dim: [19, 19, 7], forme: 'trou', creux: .95, trou: .5 },
  { id: 'bac-poignee', nom: 'Poignée', fam: 'bac', dim: [20, 9, 9], forme: 'bac', creux: .9, carre: 3.4 },
  { id: 'reglette-inversee', nom: 'Inversée', fam: 'reglette', dim: [16, 7, 5], forme: 'inversee', carre: 3 },
  { id: 'aplat-savon', nom: 'Savon', fam: 'aplat', dim: [20, 11, 6], forme: 'dome', carre: 3.6, plat: 3.4 },
  { id: 'pied-jib', nom: 'Jib', fam: 'pied', dim: [5, 4, 2.2], forme: 'dome', bosses: .1 },
  { id: 'pied-lame', nom: 'Lame', fam: 'pied', dim: [8, 3.2, 1.8], forme: 'reglette', carre: 3 },
  { id: 'macro-haricot', nom: 'Haricot', fam: 'macro', dim: [62, 30, 15], forme: 'haricot' },
  { id: 'macro-dune', nom: 'Dune', fam: 'macro', dim: [70, 34, 17], forme: 'reglette', carre: 2.3, courbe: .25 },
  { id: 'macro-os', nom: 'Os', fam: 'macro', dim: [52, 34, 14], forme: 'os', carre: 2.6 },
  { id: 'macro-savon', nom: 'Grand savon', fam: 'macro', dim: [64, 26, 15], forme: 'dome', carre: 3.4 },
  { id: 'macro-corne', nom: 'Corne', fam: 'macro', dim: [24, 72, 16], forme: 'colonnette' },
  { id: 'macro-disque', nom: 'Disque', fam: 'macro', dim: [48, 48, 11], forme: 'dome', carre: 2, plat: 5 },
];

const rond = n => [...Array(n)].map((_, i) => [Math.cos(i / n * 2 * Math.PI) / 2, Math.sin(i / n * 2 * Math.PI) / 2]);
// Volumes : une base et un sommet reliés par des faces planes, en fraction de dim.
export const VOLUMES = [
  { id: 'vol-pyramide', nom: 'Pyramide', dim: [90, 80, 32], base: [[-.5, -.45], [.5, -.45], [0, .5]], haut: [[0, -.1]] },
  { id: 'vol-diamant', nom: 'Diamant', dim: [70, 110, 28], base: [[0, -.5], [.5, .1], [0, .5], [-.5, .1]], haut: [[0, .1]] },
  { id: 'vol-eclat', nom: 'Éclat', dim: [75, 85, 30], base: [[-.5, .3], [.1, -.5], [.5, .5]], haut: [[.12, .12]] },
  { id: 'vol-poutre', nom: 'Poutre', dim: [18, 130, 14], base: [[-.5, -.5], [.5, -.5], [.5, .5], [-.5, .5]], haut: [[-.38, -.46], [.38, -.46], [.38, .46], [-.38, .46]] },
  { id: 'vol-hexagone', nom: 'Hexagone', dim: [90, 80, 24], base: rond(6), haut: rond(6).map(p => p.map(c => c * .5)) },
  { id: 'vol-aile', nom: 'Aile', dim: [120, 50, 30], base: [[-.5, -.5], [.5, -.3], [.5, .3], [-.5, .5]], haut: [[-.35, .1], [.4, 0], [.4, .2], [-.35, .4]] },
  { id: 'vol-dome', nom: 'Dôme', dim: [80, 80, 26], base: rond(16), haut: rond(16).map(p => p.map(c => c * .45)) },
].map(v => ({ ...v, fam: 'volume' }));

export const MODELES = Object.fromEntries([...PRISES, ...VOLUMES].map(m => [m.id, m]));

const cloche = (d, l) => Math.exp(-(d * d) / (l * l));

// Chaque forme donne la hauteur (0 à 1) au point (x, y) de la prise ; r va de 0 au centre à 1 au bord.
// `pli` déplace ensuite le point, ce qui permet les creux derrière une lèvre.
const FORMES = {
  dome: { h: () => 1 },
  bac: { h: (x, y, r, m) => 1 - m.creux * cloche(x, .75) * cloche(y - .42, .3), pli: (p, z) => { p[1] += .5 * z * z; } },
  reglette: {
    h: (x, y) => .3 + .7 * Math.max(0, (y + 1) / 2),
    pli: (p, z, m) => { p[1] += .22 * z - (m.courbe || 0) * (p[0] * p[0] - .4); },
  },
  inversee: { h: (x, y) => .3 + .7 * Math.max(0, (1 - y) / 2), pli: (p, z) => { p[1] -= .3 * z; } },
  trou: { h: (x, y, r, m) => 1 - m.creux / (1 + Math.exp((r - m.trou) * 22)) },
  colonnette: {
    h: (x, y) => (.62 + .38 * Math.cos(y * 4 + .5)) * (1 - .35 * Math.abs(x)),
    pli: p => { const y = p[1]; p[0] = p[0] * (.75 + .2 * Math.sin(y * 5)) + .4 * Math.sin(y * 2.2); },
  },
  os: { h: x => .72 + .28 * x * x, pli: p => { p[1] *= 1 - .5 * (1 - Math.min(1, p[0] * p[0])); } },
  haricot: { h: (x, y) => 1 - .5 * cloche(x, .5) * cloche(y - .75, .5), pli: p => { p[1] += .45 * p[0] * p[0] - .2; } },
};

const cache = new Map();
export function geometrie(id) {
  if (!cache.has(id)) { const m = MODELES[id]; cache.set(id, m.fam === 'volume' ? geoVolume(m) : geoPrise(m)); }
  return cache.get(id);
}

function geoPrise(m) {
  const [L, H, P] = m.dim.map(c => c / 100), f = FORMES[m.forme];
  const petit = L < .13, N = petit ? 26 : 42, K = petit ? 9 : 15, bord = petit ? 3 : 6, e = m.carre || 2.3, pos = [], uv = [], idx = [[], []];
  for (let k = 0; k <= K; k++) {
    const r = k === K ? 0 : Math.cos(k / K * Math.PI / 2); // anneaux serrés près du bord
    for (let i = 0; i < N; i++) {
      const a = i / N * 2 * Math.PI, c = Math.cos(a), s = Math.sin(a);
      let R = r / Math.pow(Math.abs(c) ** e + Math.abs(s) ** e, 1 / e);
      if (m.bosses) R *= 1 + m.bosses * (Math.sin(2 * a + 1) * .6 + Math.sin(3 * a) * .5);
      const p = [R * c, R * s];
      if (m.taille) p[0] *= 1 - m.taille * (1 - Math.min(1, p[1] * p[1]));
      const z = Math.pow(1 - r ** (m.plat || 2.6), .5) * Math.max(.05, f.h(p[0], p[1], r, m));
      f.pli?.(p, z, m);
      pos.push(p[0] * L / 2, p[1] * H / 2, z * P - .003);
      uv.push(p[0] * L * 4, p[1] * H * 4);
      if (k < K) {
        const o = k * N + i, o2 = k * N + (i + 1) % N;
        idx[k < bord ? 0 : 1].push(o, o2, o + N, o2, o2 + N, o + N);
      }
    }
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
  g.setIndex([...idx[0], ...idx[1]]);
  g.addGroup(0, idx[0].length, 0);                 // le tour
  g.addGroup(idx[0].length, idx[1].length, 1);     // le dessus
  g.computeVertexNormals();
  g.userData.vis = pos[pos.length - 1];            // hauteur de la vis, au centre
  return g;
}

function geoVolume(m) {
  const [L, H, P] = m.dim.map(c => c / 100), pos = [], n = m.base.length;
  const b = m.base.map(([x, y]) => [x * L, y * H, 0]), t = m.haut.map(([x, y]) => [x * L, y * H, P]);
  for (let i = 0; i < n; i++) {
    const j = (i + 1) % n;
    if (t.length === 1) pos.push(...b[i], ...b[j], ...t[0]);
    else pos.push(...b[i], ...b[j], ...t[j], ...b[i], ...t[j], ...t[i]);
  }
  for (let i = 1; i < t.length - 1; i++) pos.push(...t[0], ...t[i], ...t[i + 1]);
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g.setAttribute('uv', new THREE.Float32BufferAttribute(pos.flatMap((v, i) => i % 3 === 2 ? [] : [v * 2]), 2));
  g.computeVertexNormals();
  return g;
}
