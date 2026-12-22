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
const T = {
  peint: toile(512, 512, g => { g.fillStyle = '#fff'; g.fillRect(0, 0, 512, 512); for (let i = 0; i < 5000; i++) { g.fillStyle = `rgba(0,0,0,${Math.random() * .05})`; g.fillRect(Math.random() * 512, Math.random() * 512, 3, 3); } inserts(g); }),
  bois: toile(512, 512, g => {
    g.fillStyle = '#dcb988'; g.fillRect(0, 0, 512, 512);
    for (let i = 0; i < 130; i++) { const y = Math.random() * 512, a = Math.random() * 9; g.strokeStyle = `rgba(140,90,45,${.05 + Math.random() * .15})`; g.lineWidth = 1 + Math.random() * 2; g.beginPath(); for (let x = 0; x <= 512; x += 16) g.lineTo(x, y + Math.sin(x / 512 * 2 * Math.PI) * a); g.stroke(); }
    inserts(g);
  }),
  tapis: toile(256, 256, g => { g.fillStyle = '#fff'; g.fillRect(0, 0, 256, 256); g.strokeStyle = 'rgba(0,0,0,.28)'; g.lineWidth = 3; g.strokeRect(0, 0, 256, 256); }),
  grain: toile(128, 128, g => { for (let i = 0; i < 16384; i++) { const v = 90 + Math.random() * 165 | 0; g.fillStyle = `rgb(${v},${v},${v})`; g.fillRect(i % 128, i / 128 | 0, 1, 1); } }),
};
T.grain.colorSpace = THREE.NoColorSpace; T.grain.repeat.set(3, 3);

const mats = new Map();
const garde = (k, f) => { if (!mats.has(k)) mats.set(k, f()); return mats.get(k); };
const mat = (c, r = .8, plus = {}) => garde(`${c}|${r}|${JSON.stringify(plus)}`, () => new THREE.MeshStandardMaterial({ color: c, roughness: r, ...plus }));
const matMur = c => garde('mur' + c, () => new THREE.MeshStandardMaterial({ color: c === 'bois' ? '#fff' : c, map: c === 'bois' ? T.bois : T.peint, roughness: .85 }));
function matPrise(c, fin, pale) {
  const un = lisse => garde(`p${c}${lisse}${pale}`, () => new THREE.MeshStandardMaterial({ color: c, roughness: lisse ? .18 : .9, bumpMap: lisse ? null : T.grain, bumpScale: 1.2, transparent: pale, opacity: pale ? .13 : 1, depthWrite: !pale }));
  return [un(fin !== 'grain'), un(fin === 'lisse')];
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
  if (choisi) { const e = new THREE.LineSegments(new THREE.EdgesGeometry(corps), garde('ligne', () => new THREE.LineBasicMaterial({ color: ACCENT, depthTest: false }))); e.userData.jeter = 1; e.renderOrder = 5; G.add(e); }
  return G;
}

const base = new THREE.Matrix4(), X = new THREE.Vector3(), Y = new THREE.Vector3(), Z = new THREE.Vector3(), tour = new THREE.Quaternion(), axeZ = new THREE.Vector3(0, 0, 1);
export function placeItem(g, it, mur, parent) { // z = sortie du mur, y = vers le haut du pan
  if (mur) {
    const p = pans(mur)[Math.min(it.seg, pans(mur).length - 1)], [u, v] = borne(mur, Math.min(it.seg, pans(mur).length - 1), it.u, it.v);
    g.position.set(u, p.y + v * p.k, p.z + v * p.s); g.rotation.set(Math.atan2(p.s, p.k), 0, 0);
  } else {
    g.position.fromArray(it.p).multiplyScalar(parent.s); Z.fromArray(it.n).normalize();
    Y.set(0, 1, 0); if (Math.abs(Z.y) > .95) Y.set(0, 0, -1);
    X.crossVectors(Y, Z).normalize(); Y.crossVectors(Z, X); g.quaternion.setFromRotationMatrix(base.makeBasis(X, Y, Z));
  }
  g.quaternion.multiply(tour.setFromAxisAngle(axeZ, rad(it.r)));
}

const vis = garde('vis', () => new THREE.CylinderGeometry(.008, .008, .006, 12).rotateX(Math.PI / 2));
function etiquette(txt, c) {
  return garde('et' + txt + c, () => {
    const t = toile(256, 96, g => { g.fillStyle = '#fff'; g.fillRect(0, 0, 256, 96); g.fillStyle = c; g.fillRect(0, 0, 26, 96); g.fillStyle = '#17203a'; g.font = '700 50px "Barlow Semi Condensed",sans-serif'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(txt, 141, 52, 215); });
    return new THREE.MeshStandardMaterial({ map: t, roughness: .6 });
  });
}
const plan = garde('plan', () => new THREE.PlaneGeometry(1, 1));

export function creeItem(it, bloc, choisi, pale) {
  const G = new THREE.Group(), mo = MODELES[it.t], g = geometrie(it.t), v = mo.fam === 'volume';
  const o = maille(g, v ? garde('v' + it.c, () => new THREE.MeshStandardMaterial({ color: it.c, roughness: .85, bumpMap: T.grain, bumpScale: .6 })) : matPrise(bloc.c, it.fin, pale));
  o.scale.setScalar(it.s); if (it.m) { o.scale.x *= -1; } if (pale) o.castShadow = false;
  o.userData = { type: v ? 'volume' : 'prise', id: it.id }; G.add(o);
  if (!v && !pale) {
    const b = maille(vis, mat('#2a2c30', .4, { metalness: .6 }), 0, 0, g.userData.vis * it.s); b.castShadow = false; G.add(b);
    if (it.role) {
      const e = new THREE.Mesh(plan, etiquette(it.role === 'top' ? 'TOP' : 'DÉPART ' + bloc.cot, bloc.c)), P = new THREE.Group();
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
  grimpeur: { nom: 'Grimpeur 1,75 m', f: c => {
    const p = mat('#c98f6b', .8), t = mat(c, .9), j = mat('#39435f', .9), tete = maille(garde('tete', () => new THREE.SphereGeometry(.105, 20, 16)), p, 0, 1.63), ch = maille(garde('chev', () => new THREE.SphereGeometry(.115, 20, 12, 0, 7, 0, 1.6)), mat('#3a2a20'), 0, 1.645, -.012);
    return [tete, ch, cyl(.045, .1, p, 0, 1.5, 0), caps(.135, .34, t, 0, 1.2, 0), caps(.045, .5, p, -.235, 1.13, 0, -.12), caps(.045, .5, p, .235, 1.13, 0, .12), caps(.075, .68, j, -.09, .47, 0), caps(.075, .68, j, .09, .47, 0), bloc(.09, .07, .24, mat('#d92b3a'), -.09, .035, .04), bloc(.09, .07, .24, mat('#d92b3a'), .09, .035, .04), bloc(.16, .16, .1, mat('#f4c414'), 0, .98, -.17)];
  } },
};
export const niveau = (s, z) => z > -s.p / 2 + s.tp ? -.3 : 0;
export function creeDeco(d, s, choisi) {
  const G = new THREE.Group(); G.position.set(d.x, niveau(s, d.z), d.z); G.rotation.y = rad(d.ry);
  for (const o of DECOS[d.t].f(d.c)) { o.userData = { type: 'deco', id: d.id }; G.add(o); }
  if (choisi) { const a = new THREE.Mesh(garde('anneau', () => new THREE.RingGeometry(.92, 1, 48).rotateX(-Math.PI / 2)), garde('ma', () => new THREE.MeshBasicMaterial({ color: ACCENT }))); a.position.y = .02; a.scale.setScalar(d.t === 'comptoir' ? 1.6 : d.t === 'banc' ? 1.1 : d.t === 'etagere' ? 1 : .5); G.add(a); }
  return G;
}

// La pièce : les faces ne se voient que de l'intérieur, pour regarder dedans depuis dehors.
export function creePiece(e) {
  const s = e.salle, G = new THREE.Group(), H = 6, X = s.l / 2, Z = s.p / 2, m = mat(s.mur, .95), soir = s.lum === 'soir';
  const pl = (w, h, mt, x, y, z, rx, ry) => { const o = new THREE.Mesh(plan, mt); o.scale.set(w, h, 1); o.position.set(x, y, z); o.rotation.set(rx, ry, 0); o.receiveShadow = true; G.add(o); return o; };
  const q = Math.PI / 2, y = H / 2 - .3;
  pl(s.l, s.p, mat(s.sol, .75), 0, -.3, 0, -q, 0);
  pl(s.l, H, m, 0, y, -Z, 0, 0); pl(s.l, H, m, 0, y, Z, 0, Math.PI); pl(s.p, H, m, -X, y, 0, 0, q); pl(s.p, H, m, X, y, 0, 0, -q);
  pl(s.l, s.p, mat(soir ? '#3a3b48' : '#d8d5cd', .95), 0, H - .3, 0, q, 0).receiveShadow = false;
  for (let i = 0; i < 4; i++) pl(.16, s.p * .7, garde('neon', () => new THREE.MeshBasicMaterial({ color: '#fffaf0' })), -X + s.l * (i + .5) / 4, H - .32, 0, q, 0);
  const tg = new THREE.BoxGeometry(s.l, .3, s.tp), uv = tg.attributes.uv; // la face du dessus commence au sommet 8
  for (let i = 8; i < 12; i++) uv.setXY(i, uv.getX(i) * Math.round(s.l / 2), uv.getY(i) * Math.round(s.tp / 2));
  const t = maille(tg, garde('tapis' + s.tapis, () => new THREE.MeshStandardMaterial({ color: s.tapis, map: T.tapis, roughness: .7 })), 0, -.15, -Z + s.tp / 2); t.castShadow = false; t.userData.jeter = 1; G.add(t);
  const f = new THREE.Color(s.mur), fonce = f.r * .3 + f.g * .6 + f.b * .1 > .25, k = 'nom' + e.nom + fonce;
  const ens = garde(k, () => { const tx = toile(2048, 256, g => { g.fillStyle = fonce ? '#17203a' : '#fff'; g.font = '800 200px "Barlow Semi Condensed",sans-serif'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(e.nom, 1024, 138, 2000); }); return new THREE.MeshStandardMaterial({ map: tx, transparent: true, roughness: .8 }); });
  const lw = Math.min(s.l * .9, 8); pl(lw, lw / 8, ens, 0, 5.05, -Z + .02, 0, 0);
  return G;
}
export const oublieEtiquettes = () => { for (const k of mats.keys()) if (/^(et|nom)/.test(k)) mats.delete(k); };
