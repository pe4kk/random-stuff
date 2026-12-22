// Construit les objets 3D à partir des données. Aucune logique de jeu ici.
import * as THREE from 'three';
import { MODELES, geometrie } from './prises.js';

const rad = d => d * Math.PI / 180;
export const ACCENT = '#00b8f0';

// Textures dessinées
function toile(w, h, f) {
  const c = document.createElement('canvas'); c.width = w; c.height = h; f(c.getContext('2d'));
  const t = new THREE.CanvasTexture(c); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 8; return t;
}
const inserts = g => { // trous filetés tous les 20 cm, joints de panneaux tous les 1,20 m
  g.fillStyle = 'rgba(30,25,20,.6)';
  for (let x = 0; x < 6; x++) for (let y = 0; y < 6; y++) { g.beginPath(); g.arc(43 + x * 85.33, 43 + y * 85.33, 3.2, 0, 7); g.fill(); }
  g.strokeStyle = 'rgba(30,25,20,.3)'; g.lineWidth = 2; g.strokeRect(0, 0, 512, 512);
};
const veines = (fond, trait, n) => toile(512, 512, g => {
  g.fillStyle = fond; g.fillRect(0, 0, 512, 512);
  for (let i = 0; i < n; i++) { const y = Math.random() * 512, a = Math.random() * 9; g.strokeStyle = `rgba(${trait},${.05 + Math.random() * .15})`; g.lineWidth = 1 + Math.random() * 2; g.beginPath(); for (let x = 0; x <= 512; x += 16) g.lineTo(x, y + Math.sin(x / 512 * 2 * Math.PI) * a); g.stroke(); }
  inserts(g);
});
const T = {
  noyer: veines('#54382a', '20,8,2', 260),
  parquet: toile(512, 512, g => { for (let y = 0; y < 8; y++) for (let x = 0; x < 2; x++) { const v = 205 + Math.random() * 50 | 0, d = (y * 197) % 256; g.fillStyle = `rgb(${v},${v},${v})`; for (const o of [-512, 0]) g.fillRect(x * 256 + d + o, y * 64, 254, 62.5); } g.globalCompositeOperation = 'destination-over'; g.fillStyle = '#666'; g.fillRect(0, 0, 512, 512); }),
  beton: toile(512, 512, g => { g.fillStyle = '#fff'; g.fillRect(0, 0, 512, 512); for (let i = 0; i < 2500; i++) { g.fillStyle = `rgba(0,0,0,${Math.random() * .09})`; g.beginPath(); g.arc(Math.random() * 512, Math.random() * 512, 1 + Math.random() * 7, 0, 7); g.fill(); } }),
  tasseaux: toile(128, 16, g => { g.fillStyle = '#fff'; g.fillRect(0, 0, 128, 16); g.fillStyle = 'rgba(40,20,5,.75)'; for (let i = 0; i < 4; i++) g.fillRect(i * 32, 0, 11, 16); }),
  maille: toile(64, 64, g => { g.fillStyle = '#fff'; g.fillRect(0, 0, 64, 64); g.strokeStyle = 'rgba(60,40,20,.45)'; g.lineWidth = 5; for (const y of [0, 32, 64]) { g.beginPath(); g.moveTo(0, y); g.lineTo(32, y + 16); g.lineTo(64, y); g.stroke(); } }),
  persan: toile(512, 320, g => { g.fillStyle = '#fff'; g.fillRect(0, 0, 512, 320); for (let i = 0; i < 900; i++) { g.fillStyle = `rgba(60,70,85,${Math.random() * .3})`; g.beginPath(); g.ellipse(Math.random() * 512, Math.random() * 320, Math.random() * 16, 3, Math.random() * 3, 0, 7); g.fill(); } g.strokeStyle = 'rgba(60,70,85,.5)'; g.lineWidth = 5; g.strokeRect(22, 22, 468, 276); g.strokeRect(38, 38, 436, 244); }),
  peint: toile(512, 512, g => { g.fillStyle = '#fff'; g.fillRect(0, 0, 512, 512); for (let i = 0; i < 5000; i++) { g.fillStyle = `rgba(0,0,0,${Math.random() * .05})`; g.fillRect(Math.random() * 512, Math.random() * 512, 3, 3); } inserts(g); }),
  bois: veines('#e2c597', '140,90,45', 130),
  tapis: toile(256, 256, g => { g.fillStyle = '#fff'; g.fillRect(0, 0, 256, 256); g.strokeStyle = 'rgba(0,0,0,.28)'; g.lineWidth = 3; g.strokeRect(0, 0, 256, 256); }),
  grain: toile(128, 128, g => { for (let i = 0; i < 16384; i++) { const v = 90 + Math.random() * 165 | 0; g.fillStyle = `rgb(${v},${v},${v})`; g.fillRect(i % 128, i / 128 | 0, 1, 1); } }),
};
T.grain.colorSpace = THREE.NoColorSpace; T.grain.repeat.set(3, 3);

const mats = new Map();
const garde = (k, f) => { if (!mats.has(k)) mats.set(k, f()); return mats.get(k); };
const mat = (c, r = .8, plus = {}) => garde(`${c}|${r}|${JSON.stringify(plus)}`, () => new THREE.MeshStandardMaterial({ color: c, roughness: r, ...plus }));
const BOIS = new Set(['bois', 'noyer']), tisse = (c, t, ro = .85) => garde('t' + t + c, () => new THREE.MeshStandardMaterial({ color: c, map: T[t], roughness: ro }));
const matMur = c => garde('mur' + c, () => new THREE.MeshStandardMaterial({ color: BOIS.has(c) ? '#fff' : c, map: BOIS.has(c) ? T[c] : T.peint, roughness: .85 }));
function matPrise(c, fin, pale) {
  const un = lisse => garde(`p${c}${lisse}${pale}`, () => new THREE.MeshStandardMaterial({ color: c, roughness: lisse ? .18 : .9, bumpMap: lisse ? null : T.grain, bumpScale: 1.2, transparent: pale, opacity: pale ? .13 : 1, depthWrite: !pale }));
  return fin === 'duo' ? [un(true), un(false)] : un(fin === 'lisse');
}
const contour = new THREE.MeshBasicMaterial({ color: ACCENT, side: THREE.BackSide });
const maille = (g, m, x = 0, y = 0, z = 0) => { const o = new THREE.Mesh(g, m); o.position.set(x, y, z); o.castShadow = o.receiveShadow = true; return o; };
const boite = garde('boite', () => new THREE.BoxGeometry(1, 1, 1));
const bloc = (w, h, d, m, x = 0, y = 0, z = 0) => { const o = maille(boite, m, x, y, z); o.scale.set(w, h, d); return o; };

// Un mur = un ou deux pans. Angle 0 : vertical ; négatif : dalle ; positif : dévers ; 90 : toit.
export function pans(m) {
  const r = []; let y = 0, z = 0;
  for (const [l, a, c] of [[m.l1, m.a1, m.c1], [m.l2, m.a2, m.c2]]) if (l > 0) {
    const s = Math.sin(rad(a)), k = Math.cos(rad(a)); r.push({ y, z, l, s, k, c }); y += l * k; z += l * s;
  }
  return r;
}
export const hauteur = m => pans(m).reduce((h, p) => h + p.l * p.k, 0);
export function borne(m, seg, u, v) { const l = pans(m)[seg].l; return [Math.max(-m.w / 2, Math.min(m.w / 2, u)), Math.max(0, Math.min(l, v))]; }

export function creeMur(m, choisi) {
  const G = new THREE.Group(), ps = pans(m), w = m.w; G.position.set(m.x, 0, m.z); G.rotation.y = rad(m.ry);
  const pts = [[0, 0]]; ps.forEach(p => pts.push([p.z + p.l * p.s, p.y + p.l * p.k]));
  const [zh, yh] = pts.at(-1), fond = Math.min(...pts.map(p => p[0])) - .18;
  const forme = new THREE.Shape([...pts, [zh, yh + .12], [fond, yh + .12], [fond, 0]].map(([z, y]) => new THREE.Vector2(-z, y)));
  const corps = new THREE.ExtrudeGeometry(forme, { depth: w, bevelEnabled: false }); // x de la forme = -z du mur
  corps.rotateY(Math.PI / 2); corps.translate(-w / 2, 0, 0);
  const c = maille(corps, mat('#a98a63', .9)); c.userData = { type: 'mur', id: m.id, jeter: 1 }; G.add(c);
  ps.forEach((p, i) => {
    const g = new THREE.PlaneGeometry(w, p.l), uv = g.attributes.uv;
    for (let j = 0; j < 4; j++) uv.setXY(j, uv.getX(j) * w / 1.2, uv.getY(j) * p.l / 1.2);
    const f = maille(g, matMur(p.c)); f.rotation.x = Math.atan2(p.s, p.k);
    f.position.set(0, p.y + p.l / 2 * p.k - p.s * .004, p.z + p.l / 2 * p.s + p.k * .004);
    f.userData = { type: 'mur', id: m.id, seg: i, l: p.l, jeter: 1 }; G.add(f);
  });
  for (const [i, c] of bandes(m, ps)) {
    const p = ps[i], g = new THREE.ShapeGeometry(new THREE.Shape(c)), uv = g.attributes.uv; for (let j = 0; j < uv.count; j++) uv.setXY(j, (uv.getX(j) + w / 2) / 1.2, (uv.getY(j) + p.l / 2) / 1.2);
    const f = new THREE.Mesh(g, matMur(m.c3 || 'noyer')); f.receiveShadow = true; f.rotation.x = Math.atan2(p.s, p.k); f.position.set(0, p.y + p.l / 2 * p.k - p.s * .009, p.z + p.l / 2 * p.s + p.k * .009);
    f.userData = { type: 'mur', id: m.id, seg: i, l: p.l, jeter: 1 }; G.add(f);
  }
  G.userData.mur = m;
  if (choisi) { const e = new THREE.LineSegments(new THREE.EdgesGeometry(corps), garde('ligne', () => new THREE.LineBasicMaterial({ color: ACCENT, depthTest: false }))); e.userData.jeter = 1; e.renderOrder = 5; G.add(e); }
  return G;
}

// Bande de couleur en diagonale, du bas d'un bord au haut de l'autre ; découpée sur chaque pan.
function bandes(m, ps) {
  const h = ps.reduce((a, p) => a + p.l, 0), W = m.w / 2, t = 1.3, H = h - .75, q = (a, ya, b, yb) => [[a, ya - t / 2], [b, yb - t / 2], [b, yb + t / 2], [a, ya + t / 2]];
  const L = { monte: [q(-W, 0, W, H)], descend: [q(-W, H, W, 0)], chevron: [q(-W, 0, 0, H), q(0, H, W, 0)] }[m.bd] || [], r = [];
  const coupe = (P, f) => P.flatMap((a, i) => { const b = P[(i + 1) % P.length], fa = f(a[1]), fb = f(b[1]), o = fa >= 0 ? [a] : []; if (fa * fb < 0) { const k = fa / (fa - fb); o.push([a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k]); } return o; });
  let s = 0; ps.forEach((p, seg) => { for (const Q of L) { const c = coupe(coupe(Q, v => v - s), v => s + p.l - v); if (c.length > 2) r.push([seg, c.map(([u, v]) => new THREE.Vector2(u, v - s - p.l / 2))]); } s += p.l; });
  return r;
}

const base = new THREE.Matrix4(), X = new THREE.Vector3(), Y = new THREE.Vector3(), Z = new THREE.Vector3(), tour = new THREE.Quaternion(), axeZ = new THREE.Vector3(0, 0, 1);
export function placeItem(g, it, mur, parent) { // z = sortie du mur, y = vers le haut du pan
  if (mur) {
    const p = pans(mur)[Math.min(it.seg, pans(mur).length - 1)], [u, v] = borne(mur, Math.min(it.seg, pans(mur).length - 1), it.u, it.v);
    g.position.set(u, p.y + v * p.k, p.z + v * p.s); g.rotation.set(Math.atan2(p.s, p.k), 0, 0);
  } else {
    g.position.fromArray(it.p).multiplyScalar(parent.s); Z.fromArray(it.n).normalize();
    Y.set(Math.sin(rad(parent.r)), Math.cos(rad(parent.r)), 0); if (Math.abs(Z.dot(Y)) > .95) Y.set(0, 0, -1); // le haut reste celui du mur, même si le volume est tourné
    X.crossVectors(Y, Z).normalize(); Y.crossVectors(Z, X); g.quaternion.setFromRotationMatrix(base.makeBasis(X, Y, Z));
  }
  g.quaternion.multiply(tour.setFromAxisAngle(axeZ, rad(it.r)));
}

const vis = garde('vis', () => new THREE.CylinderGeometry(.008, .008, .006, 12).rotateX(Math.PI / 2));
export function creeVis(G) { // toutes les vis d'un mur en un seul objet, pour alléger le rendu
  const l = [], inv = G.matrixWorld.clone().invert(); G.traverse(o => { if (o.userData.vis !== undefined) l.push(inv.clone().multiply(o.matrixWorld).multiply(new THREE.Matrix4().makeTranslation(0, 0, o.userData.vis))); });
  const I = new THREE.InstancedMesh(vis, mat('#2a2c30', .4, { metalness: .6 }), l.length); l.forEach((m, i) => I.setMatrixAt(i, m)); I.frustumCulled = false; G.add(I);
}
function etiquette(txt, c) {
  return garde('et' + txt + c, () => {
    const t = toile(256, 96, g => { g.fillStyle = '#fff'; g.fillRect(0, 0, 256, 96); g.fillStyle = c; g.fillRect(0, 0, 26, 96); g.fillStyle = '#17203a'; g.font = '700 50px "Barlow Semi Condensed",sans-serif'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(txt, 141, 52, 215); });
    return new THREE.MeshStandardMaterial({ map: t, roughness: .6 });
  });
}
const plan = garde('plan', () => new THREE.PlaneGeometry(1, 1));

const lum = c => { const k = new THREE.Color(BOIS.has(c) ? { bois: '#e2c597', noyer: '#54382a' }[c] : c); return .2126 * k.r + .7152 * k.g + .0722 * k.b + .05; };
const contraste = (a, b) => { const x = lum(a), y = lum(b); return Math.max(x, y) / Math.min(x, y); };
const cerne = new THREE.MeshBasicMaterial({ color: '#4b4f5a', side: THREE.BackSide });
export function creePanneau(txt, c, k = 1) { // petite étiquette toujours face à la caméra
  const s = new THREE.Sprite(garde('pn' + txt + c, () => new THREE.SpriteMaterial({ depthTest: false, map: toile(256, 96, g => { g.fillStyle = c; g.beginPath(); g.roundRect(4, 4, 248, 88, 30); g.fill(); g.fillStyle = '#fff'; g.font = '700 54px "Barlow Semi Condensed",sans-serif'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(txt, 128, 52, 232); }) }))); s.scale.set(.32 * k, .12 * k, 1); s.renderOrder = 9; return s;
}
export function creeItem(it, bloc, choisi, pale, fond) {
  const G = new THREE.Group(), mo = MODELES[it.t], g = geometrie(it.t), v = mo.fam === 'volume';
  const o = maille(g, v ? garde('v' + it.c, () => new THREE.MeshStandardMaterial({ color: it.c, roughness: .85, bumpMap: T.grain, bumpScale: .6 })) : matPrise(it.c || bloc.c, it.fin, pale));
  o.scale.setScalar(it.s); if (it.m) { o.scale.x *= -1; } if (pale) o.castShadow = false;
  o.userData = { type: v ? 'volume' : 'prise', id: it.id }; G.add(o);
  if (!pale && fond && contraste(it.c || bloc?.c, fond) < 1.4) { const h = new THREE.Mesh(g, cerne); h.scale.copy(o.scale).multiplyScalar(1 + .006 / (Math.min(mo.dim[0], mo.dim[1]) / 200 * it.s)); G.add(h); } // sinon la prise se confond avec le mur
  if (!v && !pale) {
    G.userData.vis = g.userData.vis * it.s;
    if (it.role && it.role !== 'pied') {
      const e = new THREE.Mesh(plan, etiquette({ top: 'TOP', zone: 'ZONE', depart: 'DÉPART ' + bloc.cot }[it.role], bloc.c)), P = new THREE.Group();
      e.scale.set(.2, .075, 1); e.position.set(0, -mo.dim[1] / 200 * it.s - .09, .006); P.add(e); P.rotation.z = -rad(it.r); G.add(P);
      e.position.y = -Math.max(mo.dim[1], Math.abs(Math.sin(rad(it.r))) * mo.dim[0]) / 200 * it.s - .08;
    }
  }
  if (choisi) { const h = new THREE.Mesh(g, contour); h.scale.copy(o.scale).multiplyScalar(1 + .014 / (Math.min(mo.dim[0], mo.dim[1]) / 200 * it.s)); G.add(h); }
  return G;
}

const cyl = (r, h, m, x, y, z, r2 = r) => maille(garde(`c${r}${h}${r2}`, () => new THREE.CylinderGeometry(r2, r, h, 20)), m, x, y, z);
const caps = (r, l, m, x, y, z, rz = 0) => { const o = maille(garde(`k${r}${l}`, () => new THREE.CapsuleGeometry(r, l, 6, 14)), m, x, y, z); o.rotation.z = rz; return o; };
const clair = mat('#d9b483', .7), sombre = mat('#2b2e36', .6);
export const DECOS = {
  banc: { nom: 'Banc', f: c => [bloc(1.8, .07, .42, mat(c), 0, .45), bloc(.07, .42, .36, sombre, -.7, .21), bloc(.07, .42, .36, sombre, .7, .21)] },
  plante: { nom: 'Plante', f: c => {
    const l = [cyl(.17, .4, mat(c), 0, .2, 0, .23), cyl(.2, .02, mat('#4a3626'), 0, .4, 0)], g = garde('feuille', () => new THREE.SphereGeometry(1, 10, 8));
    for (let i = 0; i < 15; i++) { const a = i * 2.4, e = .25 + (i % 5) * .16, f = maille(g, mat(i % 2 ? '#2f7d4a' : '#48a05e', .7), Math.cos(a) * (.26 - e * .1), .5 + e, Math.sin(a) * (.26 - e * .1)); f.scale.set(.07, .27, .025); f.rotation.set(Math.sin(a) * .7, -a, -Math.cos(a) * .7); l.push(f); }
    return l;
  } },
  comptoir: { nom: 'Accueil', f: c => [bloc(2.6, 1, .6, mat(c), 0, .5), bloc(2.75, .06, .75, clair, 0, 1.03), bloc(.42, .28, .03, sombre, -.6, 1.27, -.1), bloc(.05, .12, .05, sombre, -.6, 1.1, -.1), cyl(.045, .1, mat('#fff'), .5, 1.11, 0)] },
  etagere: { nom: 'Chaussons', f: c => {
    const m = mat(c), l = [bloc(.05, 1.5, .34, m, -.8, .75), bloc(.05, 1.5, .34, m, .8, .75)], cs = ['#d92b3a', '#f4c414', '#22a6c7', '#23252b'];
    for (let y = 0; y < 4; y++) { l.push(bloc(1.6, .04, .34, m, 0, .12 + y * .44)); if (y < 3) for (let i = 0; i < 5; i++) for (const d of [-.05, .05]) { const s = caps(.04, .15, mat(cs[(i + y) % 4]), -.62 + i * .31 + d, .19 + y * .44, 0); s.rotation.x = Math.PI / 2; l.push(s); } }
    return l;
  } },
  canape: { nom: 'Canapé', f: c => [bloc(2.1, .16, .85, mat(c, .95), 0, .36), bloc(2.1, .5, .2, mat(c, .95), 0, .66, -.36), bloc(1, .12, .62, mat(c, .9), -.52, .49, .08), bloc(1, .12, .62, mat(c, .9), .52, .49, .08), bloc(2.15, .07, .8, mat('#8a4b25', .6), 0, .25), ...[-.95, .95].flatMap(x => [-.3, .3].map(z => bloc(.06, .22, .06, mat('#8a4b25', .6), x, .11, z)))] },
  pouf: { nom: 'Pouf', f: c => { const o = maille(garde('pouf', () => { const g = new THREE.SphereGeometry(.34, 24, 16), u = g.attributes.uv; for (let i = 0; i < u.count; i++) u.setXY(i, u.getX(i) * 14, u.getY(i) * 7); return g; }), tisse(c, 'maille', 1), 0, .22); o.scale.y = .65; return [o]; } },
  tablebasse: { nom: 'Table basse', f: c => [cyl(.42, .03, mat(c, .5), 0, .42, 0), ...[0, 2.1, 4.2].map(a => cyl(.014, .42, mat(c, .5), Math.cos(a) * .3, .21, Math.sin(a) * .3))] },
  grandtapis: { nom: 'Tapis de salon', f: c => { const o = maille(plan, tisse(c, 'persan', 1), 0, .012); o.scale.set(4.6, 2.9, 1); o.rotation.x = -Math.PI / 2; o.castShadow = false; return [o]; } },
  cheval: { nom: 'Banc en cuir', f: c => [bloc(1.7, .34, .36, mat(c, .45), 0, .57), bloc(.5, .345, .365, mat('#4b2214', .45), 0, .57), ...[-.7, .7].flatMap(x => [-.11, .11].map(z => bloc(.09, .4, .09, clair, x, .2, z)))] },
  bar: { nom: 'Bar en tasseaux', f: c => {
    const o = maille(garde('tass', () => { const g = new THREE.BoxGeometry(3.6, 1.05, .6), u = g.attributes.uv; for (let i = 0; i < u.count; i++) u.setX(i, u.getX(i) * (i < 8 ? 1.5 : 9)); return g; }), tisse(c, 'tasseaux', .7), 0, .525), h = maille(o.geometry, o.material, 0, 2.75); h.scale.y = .8;
    const cs = ['#8a5a36', '#1f6b4a', '#d9a441', '#7b2d26'], b = [...Array(9)].map((_, i) => cyl(.035, .24, mat(cs[i % 4], .25), -1.5 + i * .37, 1.6 + .15, -.95, .03));
    return [o, h, bloc(3.75, .07, .75, mat('#8a4b25', .4), 0, 1.09), bloc(3.6, 2.3, .06, mat('#1d2326'), 0, 1.15, -1.12), bloc(3.5, .04, .24, clair, 0, 1.61, -.98), ...b, bloc(.6, .4, .4, mat('#b9bcc0', .25, { metalness: .8 }), 1, 1.33, -.08), ...[-1.2, -.4, .4].flatMap(x => [cyl(.17, .05, mat('#8a4b25', .5), x, .74, .72), cyl(.02, .72, sombre, x, .36, .72), cyl(.16, .02, sombre, x, .01, .72)])];
  } },
  lampes: { nom: 'Suspensions', f: (c, H) => [[-1.5, 2.9, -.3], [-.8, 3.3, .4], [-.1, 2.8, -.1], [.6, 3.2, .35], [1.3, 2.95, -.35], [1.8, 3.4, .2]].flatMap(([x, y, z]) => {
    const v = cyl(.17, .3, garde('ambre' + c, () => new THREE.MeshStandardMaterial({ color: c, emissive: c, emissiveIntensity: .5, transparent: true, opacity: .62, roughness: .1 })), x, y, z, .07), a = maille(garde('ampoule', () => new THREE.SphereGeometry(.05, 12, 10)), garde('feu', () => new THREE.MeshBasicMaterial({ color: '#fff3cf' })), x, y - .02, z), f = cyl(.006, H - .05 - y, sombre, x, (H - .05 + y) / 2 + .1, z);
    v.castShadow = a.castShadow = f.castShadow = false; return [v, a, f];
  }) },
  tremie: { nom: 'Escalier', f: c => {
    const m = mat(c, .5), [w, d] = TREMIE, l = [], trou = maille(boite, garde('trou', () => new THREE.MeshStandardMaterial({ color: '#2b3a48', roughness: .9, side: THREE.BackSide })), 0, -1.4); trou.scale.set(w, 2.8, d); trou.castShadow = false; l.push(trou);
    for (let i = 0; i < 10; i++) l.push(bloc(.3, .05, 1.1, clair, w / 2 - .2 - i * .3, -.1 - i * .2, -d / 2 + .6));
    const barreau = (x1, z1, x2, z2) => { const L = Math.hypot(x2 - x1, z2 - z1), n = Math.round(L / 1.2); for (let i = 0; i <= n; i++) l.push(bloc(.045, 1.05, .045, m, x1 + (x2 - x1) * i / n, .52, z1 + (z2 - z1) * i / n)); for (const y of [.3, .52, .74, 1.05]) { const e = y > 1 ? .05 : .018; l.push(bloc(x1 === x2 ? e : L, e, x1 === x2 ? L : e, m, (x1 + x2) / 2, y, (z1 + z2) / 2)); } };
    barreau(-w / 2, -d / 2, w / 2, -d / 2); barreau(-w / 2, d / 2, w / 2, d / 2); barreau(-w / 2, -d / 2, -w / 2, d / 2); barreau(w / 2, 0, w / 2, d / 2); return l;
  } },
  rack: { nom: 'Cage de force', f: c => { const m = mat(c, .4), l = [bloc(1.9, .03, 1.9, mat('#1b1c1f', 1), 0, .015)]; for (const x of [-.6, .6]) { for (const z of [-.6, .6]) l.push(bloc(.07, 2.4, .07, m, x, 1.2, z)); l.push(bloc(.07, .07, 1.2, m, x, 2.37), bloc(.07, .07, 1.2, m, x, .06)); } l.push(bloc(1.2, .07, .07, m, 0, 2.37, -.6), bloc(1.2, .05, .05, m, 0, 2.37, .6)); const b = cyl(.015, 2.1, mat('#c4c7cc', .2, { metalness: .9 }), 0, 1.35, .68); b.rotation.z = Math.PI / 2; l.push(b); for (const x of [-.85, .85]) { const p = cyl(.21, .06, mat('#d92b3a'), x, 1.35, .68); p.rotation.z = Math.PI / 2; l.push(p); } return l; } },
  grimpeur: { nom: 'Grimpeur 1,75 m', f: c => {
    const p = mat('#c98f6b', .8), t = mat(c, .9), j = mat('#39435f', .9), tete = maille(garde('tete', () => new THREE.SphereGeometry(.105, 20, 16)), p, 0, 1.63), ch = maille(garde('chev', () => new THREE.SphereGeometry(.115, 20, 12, 0, 7, 0, 1.6)), mat('#3a2a20'), 0, 1.645, -.012);
    return [tete, ch, cyl(.045, .1, p, 0, 1.5, 0), caps(.135, .34, t, 0, 1.2, 0), caps(.045, .5, p, -.235, 1.13, 0, -.12), caps(.045, .5, p, .235, 1.13, 0, .12), caps(.075, .68, j, -.09, .47, 0), caps(.075, .68, j, .09, .47, 0), bloc(.09, .07, .24, mat('#d92b3a'), -.09, .035, .04), bloc(.09, .07, .24, mat('#d92b3a'), .09, .035, .04), bloc(.16, .16, .1, mat('#f4c414'), 0, .98, -.17)];
  } },
};
const TREMIE = [4.4, 2.6];
export const EMPRISE = { banc: [1.8, .42], plante: [.45, .45], comptoir: [2.75, .75], etagere: [1.65, .34], canape: [2.15, .85], tablebasse: [.85, .85], pouf: [.7, .7], cheval: [1.7, .4], bar: [3.75, 2], tremie: TREMIE, rack: [1.4, 1.4] }; // place au sol, en mètres
export const profTapis = s => Math.min(s.tp, s.tf === 'tour' ? Math.min(s.l, s.p) / 2 - 1 : s.p);
export const niveau = (s, x, z) => (s.tf === 'tour' ? Math.abs(x) < s.l / 2 - profTapis(s) && Math.abs(z) < s.p / 2 - profTapis(s) : z > -s.p / 2 + profTapis(s)) ? -.3 : 0;
export function creeDeco(d, s, choisi) {
  const G = new THREE.Group(); G.position.set(d.x, niveau(s, d.x, d.z), d.z); G.rotation.y = rad(d.ry); G.userData.deco = d;
  for (const o of DECOS[d.t].f(d.c, s.h)) { o.userData = { type: 'deco', id: d.id }; G.add(o); }
  if (choisi) { const a = new THREE.Mesh(garde('anneau', () => new THREE.RingGeometry(.92, 1, 48).rotateX(-Math.PI / 2)), garde('ma', () => new THREE.MeshBasicMaterial({ color: ACCENT }))); a.position.y = .02; a.scale.setScalar({ comptoir: 1.6, banc: 1.1, etagere: 1, canape: 1.3, cheval: 1.1, bar: 2.1, lampes: 2, tremie: 2.7, grandtapis: 2.8, rack: 1.4 }[d.t] || .5); G.add(a); }
  return G;
}

// La pièce : les faces ne se voient que de l'intérieur, pour regarder dedans depuis dehors.
export function creePiece(e, dedans, sansMeubles) {
  const s = e.salle, G = new THREE.Group(), H = s.h, TP = profTapis(s), X = s.l / 2, Z = s.p / 2, m = mat(s.mur, .95), soir = s.lum === 'soir';
  const pl = (w, h, mt, x, y, z, rx, ry) => { const o = new THREE.Mesh(plan, mt); o.scale.set(w, h, 1); o.position.set(x, y, z); o.rotation.set(rx, ry, 0); o.receiveShadow = true; G.add(o); return o; };
  const q = Math.PI / 2, y = H / 2 - .3;
  const fs = new THREE.Shape([[-X, -Z], [X, -Z], [X, Z], [-X, Z]].map(p => new THREE.Vector2(...p)));
  if (!sansMeubles) for (const d of e.deco) if (d.t === 'tremie') { // vrai trou dans le sol sous l'escalier
    const a = rad(d.ry), [w, p] = TREMIE, c = [[-1, -1], [1, -1], [1, 1], [-1, 1]].map(([i, j]) => { const x = i * w / 2, z = j * p / 2; return new THREE.Vector2(d.x + x * Math.cos(a) + z * Math.sin(a), -(d.z - x * Math.sin(a) + z * Math.cos(a))); });
    if (c.every(v => Math.abs(v.x) < X && Math.abs(v.y) < Z)) fs.holes.push(new THREE.Path(c));
  }
  const sg = new THREE.ShapeGeometry(fs), so = new THREE.Mesh(sg, tisse(s.sol, 'parquet', .55)), su = sg.attributes.uv; for (let i = 0; i < su.count; i++) su.setXY(i, su.getX(i) / 2.4, su.getY(i) / 1.2);
  so.rotation.x = -q; so.position.y = -.3; so.receiveShadow = true; so.userData.jeter = 1; G.add(so);
  pl(s.l, H, m, 0, y, -Z, 0, 0); pl(s.l, H, m, 0, y, Z, 0, Math.PI); pl(s.p, H, m, -X, y, 0, 0, q); pl(s.p, H, m, X, y, 0, 0, -q);
  const brut = s.plaf === 'beton', bet = brut && garde('beton', () => { T.beton.repeat.set(6, 5); return new THREE.MeshStandardMaterial({ color: '#77787a', map: T.beton, roughness: 1 }); });
  pl(s.l, s.p, bet || mat(soir ? '#3a3b48' : '#d8d5cd', .95), 0, H - .3, 0, q, 0).receiveShadow = false;
  if (brut && dedans) { // poutres et gaines : seulement en visite, sinon elles cachent la salle
    const al = mat('#a9adb2', .35, { metalness: .75 }), aj = o => { o.castShadow = o.receiveShadow = false; G.add(o); return o; };
    for (let i = 1; i < 6; i++) aj(bloc(.35, .4, s.p, bet, -X + s.l * i / 6, H - .5, 0));
    for (const z of [-Z * .45, Z * .45]) { aj(cyl(.26, s.l * .86, al, 0, H - 1.05, z)).rotation.z = q; for (let i = -4; i < 5; i++) aj(cyl(.28, .05, al, i * s.l * .09, H - 1.05, z)).rotation.z = q; }
  }
  for (let i = 0; i < 4; i++) pl(.16, s.p * .7, garde('neon', () => new THREE.MeshBasicMaterial({ color: '#fffaf0' })), -X + s.l * (i + .5) / 4, H - .32, 0, q, 0);
  const tm = garde('tapis' + s.tapis, () => new THREE.MeshStandardMaterial({ color: s.tapis, map: T.tapis, bumpMap: T.grain, bumpScale: .6, roughness: .95 })), pose = (w, d, x, z) => { // un tapis
    const g = new THREE.BoxGeometry(w, .3, d), uv = g.attributes.uv; for (let i = 8; i < 12; i++) uv.setXY(i, uv.getX(i) * Math.max(1, Math.round(w / 2)), uv.getY(i) * Math.max(1, Math.round(d / 2)));
    const bo = s.tf === 'tour' ? matMur('bois') : tm, t = maille(g, [bo, bo, tm, tm, bo, bo], x, -.15, z); t.castShadow = false; t.userData.jeter = 1; G.add(t);
  };
  if (s.tf === 'tour') { const t = TP, d = s.p - 2 * t; pose(s.l, t, 0, t / 2 - Z); pose(s.l, t, 0, Z - t / 2); pose(t, d, t / 2 - X, 0); pose(t, d, X - t / 2, 0); } else pose(s.l, TP, 0, -Z + TP / 2);
  const f = new THREE.Color(s.mur), fonce = f.r * .3 + f.g * .6 + f.b * .1 > .25, k = 'nom' + e.nom + fonce;
  const ens = garde(k, () => { const tx = toile(2048, 256, g => { g.fillStyle = fonce ? '#17203a' : '#fff'; g.font = '800 200px "Barlow Semi Condensed",sans-serif'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(e.nom, 1024, 138, 2000); }); return new THREE.MeshStandardMaterial({ map: tx, transparent: true, roughness: .8 }); });
  const lw = Math.min(s.l * .9, 8); pl(lw, lw / 8, ens, 0, H - .95, -Z + .02, 0, 0);
  return G;
}
export const oublieEtiquettes = () => { for (const k of mats.keys()) if (/^(et|nom|pn)/.test(k)) mats.delete(k); };
