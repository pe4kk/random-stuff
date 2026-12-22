import * as THREE from 'three';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';
import { PRISES, VOLUMES, MODELES, FAMILLES, geometrie } from './prises.js';
import { creeMur, creeItem, creeDeco, creePiece, creeVis, creePanneau, placeItem, pans, borne, hauteur, oublieEtiquettes, niveau, profTapis, DECOS, EMPRISE } from './scene.js';
import * as D from './etat.js';
import * as stock from './stock.js';
import { juge, cm, REPERES, MEMBRES, position, verdict, dessineGrimpeur } from './mesure.js';

const $ = i => document.getElementById(i), { uid, estVol, estPied, COTATIONS, COULEURS, FINITIONS, PROFILS, MAX } = D;
const esc = t => String(t ?? '').replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
const pince = (v, a, b) => Math.min(b, Math.max(a, v)), rad = d => d * Math.PI / 180, tourA = r => ((r + 180) % 360 + 360) % 360 - 180;
const nb = (v, d = 2) => (+v).toLocaleString('fr-FR', { maximumFractionDigits: d }), pl = (n, m) => `${n} ${m}${n > 1 ? 's' : ''}`;

// ---------- État, annulation, enregistrement
let E, salleId, mode = 'ouverture', onglet = 'prises', sel = null, arme = null, poseR = 0, fam = 'tout', isole = false, sale = true, plus = false, finActive = 'grain';
let face = null, etape = -1, membre = 'MG', vu = null; // vue de face, étape du grimpeur, membre à placer, bloc regardé en visite
let confSeq = false; // remplacement de la séquence à confirmer
const TEINTE = { MG: '#1f5fd0', MD: '#c8202f', PG: '#16777b', PD: '#8a4b00' };
const filtre = { niveau: '', style: '', sect: '', etat: '', tri: '' }, prefs = stock.prefs();
const passe = [], futur = []; let present, avantCache = null;
const fige = () => JSON.stringify(E, (k, v) => k === 'actif' ? undefined : v); // choisir un bloc n'est pas une modification
const lit = t => { try { return D.nettoie(JSON.parse(t)); } catch { return null; } };
let pleinDit = false;
function enregistre() { if (!stock.sauve(salleId, E.nom, JSON.stringify(E)) && !pleinDit) { pleinDit = true; setTimeout(() => aide('Attention : ce navigateur refuse d\'enregistrer. Copie le code dans « Mes salles » pour ne rien perdre.'), 50); } }
let minuteur = 0; // une saisie en cours s'enregistre sans attendre la sortie du champ
const saisie = () => { clearTimeout(minuteur); minuteur = setTimeout(() => { minuteur = 0; enregistre(); }, 400); };
addEventListener('pagehide', () => { if (minuteur) { clearTimeout(minuteur); minuteur = 0; enregistre(); } });
addEventListener('storage', e => { // la même salle est ouverte dans un autre onglet
  if (e.key !== 'sdb-s-' + salleId) return; if (!e.newValue) return aide('Cette salle a été supprimée dans un autre onglet. Elle sera recréée à ta prochaine modification.');
  const n = lit(e.newValue); if (!n) return; lacheTout(true); clearTimeout(minuteur); minuteur = 0; const a = E.actif, vieux = E; E = n; const s = fige(); if (s === present) { E = vieux; return; }
  passe.push(present); futur.length = 0; present = s; E.actif = bloc(a) ? a : E.blocs[0].id; if (sel && !choisi()) sel = null; etape = Math.min(etape, actif().seq.length - 1); sale = true; dessine(); boutons(); aide('Salle mise à jour : elle a été modifiée dans un autre onglet.');
});
function valide() { // à appeler après chaque changement terminé
  const s = fige(); sale = true;
  if (s !== present) { passe.push(present); if (passe.length > 100) passe.shift(); futur.length = 0; present = s; enregistre(); }
  boutons();
}
const avant = () => avantCache?.s === present ? avantCache.e : (avantCache = { s: present, e: JSON.parse(present) }).e; // dernier état validé
function voyage(de, vers) {
  if (!de.length || geste?.o) return;
  const a = E.actif; vers.push(present); present = de.pop(); E = JSON.parse(present); E.actif = E.blocs.some(b => b.id === a) ? a : E.blocs[0].id;
  if (sel && !choisi()) sel = null; etape = Math.min(etape, actif().seq.length - 1); enregistre(); sale = true; dessine(); boutons();
}
const boutons = () => { $('annuler').disabled = !passe.length; $('retablir').disabled = !futur.length; };
function ouvreSalle(id, etat) { // etat fourni : nouvelle salle ; sinon on la relit
  const e = etat || lit(stock.charge(id)); if (!e) return false;
  salleId = id; E = e; stock.ouvre(id); sel = arme = face = vu = null; etape = -1; isole = false; passe.length = futur.length = 0; present = fige(); enregistre(); sale = true;
  for (const k in filtre) filtre[k] = ''; if (mode === 'visite') departVisite(); else recadre(); dessine(); boutons();
  const mots = [e.trop && `${pl(e.trop, 'élément')} au-delà de la limite de ${MAX.items} prises et ${MAX.murs} murs`, e.perdus && `${pl(e.perdus, 'élément')} illisible${e.perdus > 1 ? 's' : ''}`].filter(Boolean); if (mots.length) aide(`Salle ouverte, sans ${mots.join(' ni ')}.`); return true;
}

const mur = id => E.murs.find(m => m.id === id), item = id => E.items.find(i => i.id === id), deco = id => E.deco.find(d => d.id === id), bloc = id => E.blocs.find(b => b.id === id);
const actif = () => bloc(E.actif), choisi = () => sel && ({ mur, deco }[sel.type] || item)(sel.id), duBloc = b => E.items.filter(i => i.bloc === b.id);
const enfants = id => { const l = E.items.filter(i => i.par === id); return l.concat(l.flatMap(i => enfants(i.id))); };
const place = (n = 1) => E.items.length + n <= MAX.items || (aide(`Limite atteinte : ${MAX.items} prises et volumes par salle.`), false);

// ---------- Rendu
const vue = $('vue');
const R = new THREE.WebGLRenderer({ antialias: true, powerPreference: 'high-performance' });
R.setPixelRatio(Math.min(devicePixelRatio, 2)); R.shadowMap.enabled = true; R.shadowMap.autoUpdate = false; R.shadowMap.type = THREE.PCFSoftShadowMap; R.toneMapping = THREE.NeutralToneMapping;
R.domElement.setAttribute('aria-label', 'Vue 3D de la salle'); vue.prepend(R.domElement);
const scene = new THREE.Scene(), cam = new THREE.PerspectiveCamera(45, 1, .05, 120);
scene.background = new THREE.Color('#c9d3dc');
const pm = new THREE.PMREMGenerator(R); scene.environment = pm.fromScene(new RoomEnvironment(), .04).texture;
const ciel = new THREE.HemisphereLight('#fff', '#d8d2cc', 1), soleil = new THREE.DirectionalLight('#fff', 2);
soleil.castShadow = true; soleil.shadow.mapSize.set(2048, 2048); soleil.shadow.bias = -.0004; soleil.shadow.normalBias = .02; soleil.position.set(-7, 20, 12); scene.add(ciel, soleil);
const orb = new OrbitControls(cam, R.domElement);
orb.minDistance = .8; orb.maxDistance = 45; orb.enableDamping = true; orb.dampingFactor = .15;
let monde = new THREE.Group(), aRendre = true, groupes = new Map(), outils = new THREE.Group(); scene.add(monde, outils);
orb.addEventListener('change', () => { aRendre = true; });

function construit(net) { // net : sans sélection ni repères, pour la photo de la fiche
  monde.traverse(o => { if (o.userData.jeter) o.geometry.dispose(); if (o.isInstancedMesh) o.dispose(); }); scene.remove(monde);
  const sansMeubles = net || (mode !== 'visite' && !!face), est = id => !net && sel?.id === id && mode !== 'visite';
  monde = new THREE.Group(); groupes = new Map(); monde.add(creePiece(E, mode === 'visite', sansMeubles));
  for (const m of E.murs) { const g = creeMur(m, est(m.id)); groupes.set(m.id, g); monde.add(g); }
  const seul = net || (isole && mode === 'ouverture') ? E.actif : mode === 'visite' ? vu : null, parId = new Map(E.items.map(i => [i.id, i]));
  let reste = [...E.items];
  for (let t = 0; t < 7 && reste.length; t++) reste = reste.filter(i => {
    const p = groupes.get(i.par); if (!p) return true; const m = mur(i.par), v = estVol(i);
    const fond = m ? pans(m)[Math.min(i.seg, m.l2 ? 1 : 0)].c : parId.get(i.par).c;
    const g = creeItem(i, bloc(i.bloc), est(i.id), !!seul && !v && i.bloc !== seul, fond); placeItem(g, i, m, parId.get(i.par)); p.add(g); groupes.set(i.id, g); return false;
  });
  if (!sansMeubles) for (const d of E.deco) monde.add(creeDeco(d, E.salle, est(d.id)));
  const soir = E.salle.lum === 'soir';
  ciel.intensity = soir ? .45 : 1.25; soleil.intensity = soir ? 1.7 : 1.75; soleil.color.set(soir ? '#ffc48a' : '#fff6ea'); scene.environmentIntensity = soir ? .3 : .6;
  scene.background.set(soir ? '#2b3050' : '#c9d3dc'); scene.add(monde); monde.updateMatrixWorld(true); monde.children.forEach(g => { if (g.userData.mur) creeVis(g); });
  const o = Math.hypot(E.salle.l, E.salle.p) / 2 + 1, c = soleil.shadow.camera; if (c.right !== o) { Object.assign(c, { left: -o, right: o, top: o, bottom: -o, near: 1, far: 50 }); c.updateProjectionMatrix(); }
  repere(net); R.shadowMap.needsUpdate = true;
}
const lieu = (id, sortie = .05) => { const g = groupes.get(id); return g && new THREE.Vector3(0, 0, sortie).applyMatrix4(g.matrixWorld); };
const normale = id => new THREE.Vector3(0, 0, 1).transformDirection(groupes.get(id).matrixWorld);
const ecart = (a, b) => { const p = lieu(a), q = lieu(b); return p && q ? p.distanceTo(q) : 0; };

function repere(net) { // distances, allonge, numéros de la séquence et grimpeur
  scene.remove(outils); outils.traverse(o => { if (o.userData.jeter) { o.geometry.dispose(); o.material.dispose(); } }); outils = new THREE.Group(); scene.add(outils);
  if (mode !== 'ouverture' && !net) return;
  const b = actif(), i = !net && choisi(), trait = (p, q, c) => { const o = new THREE.Mesh(new THREE.CylinderGeometry(.009, .009, p.distanceTo(q), 6), new THREE.MeshBasicMaterial({ color: c, depthTest: false })); o.position.addVectors(p, q).multiplyScalar(.5); o.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), q.clone().sub(p).normalize()); o.renderOrder = 7; o.userData.jeter = 1; outils.add(o); };
  if (i && prefs.mesures && !estVol(i) && onglet !== 'seq') {
    const p = lieu(i.id), v = duBloc(bloc(i.bloc)).filter(x => x !== i && !estPied(x)).map(x => ({ x, q: lieu(x.id) })).map(o => ({ ...o, d: p.distanceTo(o.q) })).sort((a, b) => a.d - b.d).slice(0, 3);
    for (const { q, d } of v) { const j = juge(d, prefs.taille); trait(p, q, j.c); const s = creePanneau(cm(d), j.c); s.position.addVectors(p, q).multiplyScalar(.5).addScaledVector(normale(i.id), .12); outils.add(s); }
    for (const [r, c] of [[REPERES.confort, '#1f9d55'], [REPERES.long, '#d97a00']]) { const R0 = r * prefs.taille / 100, a = new THREE.Mesh(new THREE.RingGeometry(R0 - .008, R0 + .008, 72), new THREE.MeshBasicMaterial({ color: c, side: 2, transparent: true, opacity: .75 })); a.position.copy(lieu(i.id, .02)); a.quaternion.setFromUnitVectors(new THREE.Vector3(0, 0, 1), normale(i.id)); a.userData.jeter = 1; outils.add(a); }
  }
  if ((onglet === 'seq' || net) && b.seq.length) {
    const pose1 = (id, txt, c, dx, dy, k) => { const p = lieu(id, .03), n = normale(id), dr = new THREE.Vector3(n.z, 0, -n.x); if (dr.length() < .1) dr.set(1, 0, 0); dr.normalize(); const q = p.clone().addScaledVector(dr, dx).addScaledVector(n, .1); q.y += dy; trait(p, q, c); const s = creePanneau(txt, c, k); s.position.copy(q); outils.add(s); };
    if (net) { const par = new Map(); b.seq.forEach((e, k) => { if (groupes.has(e.i)) par.set(e.i, [...(par.get(e.i) || []), k + 1]); }); for (const [id, l] of par) pose1(id, l.slice(0, 5).join(' · '), '#17203a', .24, .14, .7); }
    else { const n = {}; b.seq.forEach((e, k) => { if (!groupes.has(e.i) || (etape >= 0 && (k < etape - 1 || k > etape + 2))) return; const r = n[e.i] = (n[e.i] || 0) + 1, g = e.m[1] === 'G' ? -1 : 1; pose1(e.i, `${k + 1} ${e.m}`, TEINTE[e.m], g * .27, (e.m[0] === 'M' ? .1 : -.1) + (e.m[0] === 'M' ? .13 : -.13) * (r - 1), k === etape ? .95 : .7); }); }
    if (!net && etape >= 0) { const g = grimpeurA(etape); if (g) outils.add(dessineGrimpeur(g)); }
  }
}
function grimpeurA(k, T = prefs.taille, p = position(actif().seq, k)) {
  const pts = {}, n = new THREE.Vector3(); for (const m in p) if (groupes.has(p[m])) { pts[m] = lieu(p[m], .06); n.add(normale(p[m])); }
  return n.length() ? verdict(pts, n, T) : null;
}
let genants = new Set(); // murs placés entre la caméra et le bloc regardé de face
function degage(q, p) {
  genants = new Set(); const l = q.b ? duBloc(q.b).filter(i => groupes.has(i.id)) : [], r = new THREE.Raycaster(), siens = new Set(l.map(i => D.murDe(E, i)?.id)); if (q.m) siens.add(q.m.id);
  const pts = l.map(i => lieu(i.id)); if (q.m) for (const u of [-.4, 0, .4]) for (const h of [.4, q.m.l1 * .8]) pts.push(new THREE.Vector3(u * q.m.w, h * Math.cos(rad(q.m.a1)), h * Math.sin(rad(q.m.a1)) + .05).applyMatrix4(groupes.get(q.m.id).matrixWorld));
  const autres = monde.children.filter(g => g.userData.mur && !siens.has(g.userData.mur.id));
  for (const x of pts) { const d = x.clone().sub(p); r.set(p, d.clone().normalize()); r.far = d.length() - .05; for (const h of r.intersectObjects(autres, true)) { let o = h.object; while (o && !o.userData.mur) o = o.parent; if (o) genants.add(o.userData.mur.id); } }
}
function masque() { // les murs qui nous tournent le dos au bord de la salle s'effacent
  const s = E.salle;
  for (const g of monde.children) {
    const dc = g.userData.deco; if (dc?.t === 'grimpeur') g.visible = mode !== 'visite' || Math.hypot(cam.position.x - dc.x, cam.position.z - dc.z) > 3;
    const m = g.userData.mur; if (!m) continue; const x = Math.sin(rad(m.ry)), z = Math.cos(rad(m.ry));
    const dos = (cam.position.x - m.x) * x + (cam.position.z - m.z) * z < 0, bord = Math.abs(m.x - x * 2.2) > s.l / 2 || Math.abs(m.z - z * 2.2) > s.p / 2, v = mode === 'visite' || (sel?.id === m.id && !face) || !((dos && (bord || face)) || (face && genants.has(m.id)));
    if (v !== g.visible) { g.visible = v; R.shadowMap.needsUpdate = true; }
  }
}
function recadre() {
  const s = E.salle, portrait = cam.aspect < 1; if (face) { face = null; sale = true; }
  const tz = s.tf === 'tour' ? -s.p * .1 : -s.p / 4; orb.target.set(0, 1.5, tz); const d = Math.max(s.l * (portrait ? .62 : .84) / Math.min(cam.aspect, 1.5), 7) + 3.5;
  cam.position.set(d * .16, 1.5 + d * .42, tz + d * .86); orb.update(); aRendre = true;
}
function cadreFace({ m, b }, asp = cam.aspect) { // position de caméra perpendiculaire au pan, qui contient tout le bloc
  const boite = new THREE.Box3(), n = new THREE.Vector3(), l = b ? duBloc(b).filter(i => groupes.has(i.id)) : [];
  if (l.length) { l.forEach(i => { boite.expandByPoint(lieu(i.id)); const mu = D.murDe(E, i); if (mu) { const g = groupes.get(mu.id), p = pans(mu); n.add(new THREE.Vector3(0, -p.at(-1).s * .6 - p[0].s * .4, p.at(-1).k * .6 + p[0].k * .4).transformDirection(g.matrixWorld)); } }); }
  else { const w = m || E.murs[0]; if (!w) return null; const g = groupes.get(w.id), p = pans(w), f = p.at(-1); for (const u of [-w.w / 2, w.w / 2]) for (const [y, z] of [[0, 0], [f.y + f.l * f.k, f.z + f.l * f.s]]) boite.expandByPoint(new THREE.Vector3(u, y, z).applyMatrix4(g.matrixWorld)); n.set(0, -f.s, f.k).transformDirection(g.matrixWorld); }
  n.normalize(); if (n.y < -.75) { const w = m || D.murDe(E, l[0]) || E.murs[0]; n.set(Math.sin(rad(w.ry)), -.9, Math.cos(rad(w.ry))).normalize(); }
  const c = boite.getCenter(new THREE.Vector3()), t = boite.getSize(new THREE.Vector3()), dr = new THREE.Vector3(n.z, 0, -n.x).normalize(), L = Math.abs(t.x * dr.x) + Math.abs(t.z * dr.z) + 1.1, H = Math.hypot(t.y, Math.abs(t.x * n.x) + Math.abs(t.z * n.z)) + 1.7, f = Math.tan(rad((asp < 1 ? 55 : 45) / 2));
  const d = pince(Math.max(H / 2 / f, L / 2 / f / asp), 2.5, 14), p = c.clone().addScaledVector(n, d); if (p.y < .5) { const h = c.clone().sub(p); p.y = .5; const k = Math.sqrt(Math.max(.2, d * d - (c.y - .5) ** 2)) / (Math.hypot(h.x, h.z) || 1); p.x = c.x - h.x * k; p.z = c.z - h.z * k; }
  return { p, c, n };
}
function deFace(q) { q = { m: q.m && mur(q.m.id), b: q.b && bloc(q.b.id) }; if (!q.m && !q.b) return recadre(); if (sale) { face = q; sale = false; construit(); } const v = cadreFace(q); if (!v) return recadre(); face = q; degage(q, v.p); v.c.y += cam.aspect < 1 ? .3 : .12; cam.position.copy(v.p); orb.target.copy(v.c); orb.maxPolarAngle = Math.PI; orb.update(); sale = true; }
const focale = () => { cam.fov = mode === 'visite' ? 68 : cam.aspect < 1 ? 55 : 45; cam.updateProjectionMatrix(); aRendre = true; };
const taille = new ResizeObserver(() => { const w = vue.clientWidth, h = vue.clientHeight; if (!w || !h) return; const a = cam.aspect; R.setSize(w, h); cam.aspect = w / h; focale(); if (E && Math.abs(a / cam.aspect - 1) > .25 && mode !== 'visite') face ? deFace(face) : recadre(); });

// ---------- Vignettes du catalogue
const vign = new Map(); let photo;
function vignette(id, c) {
  const k = id + c; if (vign.has(k)) return vign.get(k);
  if (!photo) {
    const r = new THREE.WebGLRenderer({ alpha: true, antialias: true, preserveDrawingBuffer: true }), s = new THREE.Scene(), l = new THREE.DirectionalLight('#fff', 3);
    r.setSize(160, 160, false); r.toneMapping = THREE.NeutralToneMapping; l.position.set(-1, 3, 2); s.add(l, new THREE.HemisphereLight('#fff', '#889', 1.6));
    const m = new THREE.Mesh(new THREE.BufferGeometry(), new THREE.MeshStandardMaterial({ roughness: .6 })), k2 = new THREE.PerspectiveCamera(28, 1, .01, 20); s.add(m); photo = { r, s, m, k: k2 };
  }
  const { r, s, m, k: ca } = photo, g = geometrie(id); g.computeBoundingSphere(); m.geometry = g; m.material.color.set(c);
  const { center: ce, radius: ra } = g.boundingSphere; ca.position.set(ce.x + ra * 1.1, ce.y + ra * 2, ce.z + ra * 3.7); ca.lookAt(ce); r.render(s, ca);
  const u = r.domElement.toDataURL(); vign.set(k, u); return u;
}

// ---------- Panneau
const curseur = (k, nom, a, b, pas, u, v) => `<label>${nom}<output>${lisible(v, u)}</output><input type="range" id="f-${k}" data-f="${k}" data-u="${u}" min="${a}" max="${b}" step="${pas}" value="${v}"></label>`;
const lisible = (v, u) => nb(v) + (u === '°' ? '°' : ' ' + u);
const nomCoul = c => ({ bois: 'Bois clair', noyer: 'Bois foncé' })[c] || D.NOMS_COULEURS[COULEURS.indexOf(c)] || 'Couleur ' + c;
const couleurs = (k, nom, v, bois) => `<div class="doux">${nom}</div><div class="couls" data-c="${k}">${[...COULEURS, ...(bois ? ['bois', 'noyer'] : [])].map(c => `<button data-v="${c}" ${c[0] === '#' ? `style="background:${c}"` : `class="${c}"`} aria-pressed="${v === c}" aria-label="${nom} : ${nomCoul(c)}" title="${nomCoul(c)}"></button>`).join('')}<label title="Autre couleur"><input type="color" data-perso aria-label="${nom}, autre couleur" value="${{ bois: '#e2c597', noyer: '#54382a' }[v] || v}"></label></div>`;
const bt = (a, t, v = '', p, cl = '') => `<button data-a="${a}" data-v="${esc(v)}" class="${cl}" ${p === undefined ? '' : `aria-pressed="${!!p}"`}>${t}</button>`;
const choix = (id, nom, l, v, vide) => `<label>${nom}<select id="${id}">${vide === undefined ? '' : `<option value="">${vide}</option>`}${l.map(x => { const [a, b] = Array.isArray(x) ? x : [x, x]; return `<option value="${esc(a)}" ${a === v ? 'selected' : ''}>${esc(b)}</option>`; }).join('')}</select></label>`;
const angle = a => a < 0 ? 'dalle' : a === 0 ? 'vertical' : a < 60 ? 'dévers' : 'toit';
const secteurs = () => [...new Set(E.murs.map(m => D.nomMur(E, m)))];
const secteurDe = b => { const n = {}; duBloc(b).forEach(i => { const m = D.murDe(E, i); if (m) { const s = D.nomMur(E, m); n[s] = (n[s] || 0) + 1; } }); return Object.entries(n).sort((a, b) => b[1] - a[1])[0]?.[0] || ''; };
const point = c => `<i style="background:${c}"></i>`;

function panSalle() {
  const o = choisi(), s = E.salle;
  if (sel?.type === 'mur') { const k = enfants(o.id).length; return `<h3>${esc(D.nomMur(E, o))}</h3><p class="doux">Fais-le glisser dans la vue. Les bords s'accrochent aux murs voisins. Sommet à ${lisible(hauteur(o), 'm')}${k ? `, ${pl(k, 'prise')} et volumes dessus` : ''}.</p>${avis()}
    <div class="rang">${bt('fini', 'Terminé', '', undefined, 'fort')}${bt('facemur', 'Voir de face', o.id)}</div>
    <label>Secteur<input type="text" id="f-sect" maxlength="40" list="l-sect" placeholder="Mur ${E.murs.indexOf(o) + 1}" value="${esc(o.sect)}"></label><datalist id="l-sect">${secteurs().map(x => `<option value="${esc(x)}">`).join('')}</datalist>
    <div class="doux">Repartir d'un profil</div><div class="rang">${Object.keys(PROFILS).map(p => bt('profil', p, p)).join('')}</div>
    ${curseur('w', 'Largeur', 1, 8, .1, 'm', o.w)}${curseur('ry', 'Orientation', -180, 180, 5, '°', tourA(o.ry))}
    ${curseur('l1', 'Longueur du pan bas', .3, 5, .1, 'm', o.l1)}${curseur('a1', `Inclinaison du bas (${angle(o.a1)})`, -30, 60, 1, '°', o.a1)}
    ${curseur('l2', 'Longueur du pan haut', 0, 5, .1, 'm', o.l2)}${o.l2 ? curseur('a2', `Inclinaison du haut (${angle(o.a2)})`, -30, 90, 1, '°', o.a2) : ''}
    ${couleurs('c1', 'Couleur du bas', o.c1, 1)}${o.l2 ? couleurs('c2', 'Couleur du haut', o.c2, 1) : ''}
    <div class="doux">Bande décorative</div><div class="rang">${Object.entries({ '': 'Aucune', monte: 'Montante', descend: 'Descendante', chevron: 'Montagne' }).map(([k, n]) => bt('bande', n, k, (o.bd || '') === k)).join('')}</div>${o.bd ? couleurs('c3', 'Couleur de la bande', o.c3 || 'noyer', 1) : ''}
    <div class="rang">${bt('dupliquer', 'Dupliquer')}${k ? bt('dupliquertout', 'Dupliquer avec ses blocs') : ''}${bt('supprimer', 'Supprimer')}</div>`; }
  if (sel?.type === 'deco') return `<h3>${DECOS[o.t].nom}</h3><p class="doux">Fais-le glisser dans la vue pour le déplacer.</p>${curseur('ry', 'Orientation', -180, 180, 5, '°', tourA(o.ry))}${couleurs('c', 'Couleur', o.c)}
    <div class="rang">${bt('fini', 'Terminé', '', undefined, 'fort')}${bt('dupliquer', 'Dupliquer')}${bt('supprimer', 'Supprimer')}</div>`;
  return `${avis()}<h3>Ajouter un mur</h3><div class="rang">${Object.keys(PROFILS).map(p => bt('mur', p, p)).join('')}</div>
    <h3>Ajouter un objet</h3><div class="rang">${Object.entries(DECOS).map(([k, d]) => bt('deco', d.nom, k)).join('')}</div>
    <h3>La salle</h3><label>Nom, affiché au mur<input type="text" id="f-nom" maxlength="40" value="${esc(E.nom)}"></label>
    <div class="rang">${bt('lum', 'Lumière de jour', 'jour', s.lum === 'jour')}${bt('lum', 'Ambiance du soir', 'soir', s.lum === 'soir')}</div>
    ${curseur('l', 'Largeur', 8, 24, .5, 'm', s.l)}${curseur('p', 'Profondeur', 7, 18, .5, 'm', s.p)}${curseur('h', 'Hauteur sous plafond', 4, 9, .1, 'm', s.h)}${curseur('tp', 'Profondeur des tapis', 3, s.tf === 'tour' ? Math.min(s.l, s.p) / 2 - 1 : s.p, .1, 'm', profTapis(s))}
    <div class="rang">${bt('tf', 'Tapis au fond', 'fond', s.tf === 'fond')}${bt('tf', 'Tapis tout autour', 'tour', s.tf === 'tour')}${bt('plaf', 'Plafond clair', 'clair', s.plaf === 'clair')}${bt('plaf', 'Plafond en béton', 'beton', s.plaf === 'beton')}</div>
    ${couleurs('tapis', 'Tapis', s.tapis)}${couleurs('mur', 'Murs de la pièce', s.mur)}${couleurs('sol', 'Sol', s.sol)}`;
}
function avis() { const l = D.alertes(E); return `<div id="avis">${l.length ? `<div class="alerte">À vérifier<ul>${l.slice(0, 5).map(x => `<li>${esc(x)}</li>`).join('')}</ul>${l.length > 5 ? `et ${l.length - 5} autres.` : ''}</div>` : ''}</div>`; }
function etatBloc(b) {
  const l = duBloc(b), dep = l.some(i => i.role === 'depart'), top = l.some(i => i.role === 'top'), pr = pl(l.length, 'prise');
  if (!l.length) return 'Aucune prise. Choisis-en une ci-dessous, puis touche un mur.';
  return b.pan ? `${pr}, pan d'entraînement.` : !dep && !top ? `${pr}. Il manque le départ et le top.` : !dep ? `${pr}. Il manque le départ.` : !top ? `${pr}. Il manque le top.` : `${pr}, départ et top en place.`;
}
const listeMurs = () => E.murs.map((m, i) => [m.id, `${D.nomMur(E, m)}${m.sect ? ` (mur ${i + 1})` : ''}`]);
function detail() { // réglages fins de la prise choisie, dans le panneau pour ne pas cacher le mur
  const i = choisi(), v = estVol(i);
  return `<h3>${esc(nomPrise(i))}</h3><div class="rang">${v ? '' : bt('zone', 'Zone', '', i.role === 'zone') + bt('pied', 'Pied seulement', '', i.role === 'pied') + bt('fin', 'Finition : ' + FINITIONS[i.fin])}${bt('dupliquer', v && enfants(i.id).length ? 'Copier avec ses prises' : 'Copier')}</div>
    <label>Angle<output id="o-r">${Math.round(tourA(i.r))}°</output><input type="range" id="i-r" min="-180" max="180" step="1" value="${tourA(i.r)}"></label>
    <div class="deux">${v ? '' : choix('i-bloc', 'Bloc', E.blocs.map(x => [x.id, x.nom]), i.bloc)}<label>Couleur<input type="color" id="i-c" value="${i.c || bloc(i.bloc)?.c}"></label></div><div class="rang">${bt('deplier', 'Fermer ces réglages')}</div>`;
}
const deplie = () => plus && sel?.type === 'item' && mode === 'ouverture';
function panOuverture() {
  const b = actif();
  return `${deplie() ? `<div id="detail">${detail()}</div>` : ''}<div class="actif">${point(b.c)}<span>${esc(b.nom)}</span><b>${b.cot}</b></div><p class="doux" id="etatBloc" style="margin-top:2px">${etatBloc(b)}</p>
    <div class="rang">${bt('faceactif', 'De face', '', !!face)}${bt('isoler', 'Isoler', '', isole)}${bt('nouveau', 'Nouveau bloc', '', undefined, 'fort')}</div>
    <div class="onglets">${Object.entries({ prises: 'Prises', bloc: 'Réglages', seq: 'Séquence', liste: `Blocs (${E.blocs.length})` }).map(([k, n]) => bt('onglet', n, k, onglet === k)).join('')}</div>${{ prises: ongPrises, bloc: ongBloc, seq: ongSeq, liste: ongListe }[onglet](b)}`;
}
function ongPrises(b) {
  return `<div class="rang familles">${Object.entries({ tout: 'Tout', ...FAMILLES }).map(([k, n]) => bt('fam', n, k, fam === k)).join('')}</div>
    <div class="prises">${[...PRISES, ...VOLUMES].filter(p => fam === 'tout' || p.fam === fam).map(p => `<button data-a="arme" data-v="${p.id}" aria-pressed="${arme === p.id}"><img alt="" src="${vignette(p.id, p.fam === 'volume' ? '#dcb988' : b.c)}">${esc(p.nom)}<small>${esc([p.marque, p.ref].filter(Boolean).join(' ') || `${nb(p.dim[0])} × ${nb(p.dim[1])} cm`)}</small></button>`).join('')}</div>
    <h3>Aides à la pose</h3><label class="coche"><input type="checkbox" id="p-inserts" ${prefs.inserts ? 'checked' : ''}>Caler les prises sur les inserts (tous les 20 cm)</label><label class="coche"><input type="checkbox" id="p-mesures" ${prefs.mesures ? 'checked' : ''}>Afficher les écarts et l'allonge</label>${reglTaille()}
    ${choix('f-voirmur', 'Se placer face à un mur', listeMurs(), '', 'Choisir un mur')}`;
}
const reglTaille = () => `<label>Taille du grimpeur<output>${prefs.taille} cm</output><input type="range" id="p-taille" min="140" max="200" step="1" value="${prefs.taille}"></label><p class="doux">De main à main : vert jusqu'à ${cm(REPERES.confort * prefs.taille / 100)}, orange jusqu'à ${cm(REPERES.long * prefs.taille / 100)}, rouge au-delà. Ce sont des repères, pas une mesure exacte.</p>`;
function ongBloc(b) {
  const propres = duBloc(b).filter(i => i.c).length;
  return `<label>Nom du bloc<input type="text" id="f-bnom" maxlength="40" value="${esc(b.nom)}"></label>
    <div class="deux">${choix('f-cot', 'Cotation', COTATIONS, b.cot)}${choix('b-style', 'Style', D.STYLES, b.style, 'À choisir')}${choix('b-etat', 'État', D.ETATS, b.etat, 'À choisir')}<label>Ouvreur<input type="text" id="b-ouvreur" maxlength="40" value="${esc(b.ouvreur)}"></label><label>Ouvert le<input type="date" id="b-ouvert" value="${b.ouvert || ''}"></label><label>À démonter le<input type="date" id="b-demonte" value="${b.demonte || ''}"></label></div>
    ${couleurs('bc', 'Couleur des prises', b.c)}${propres ? `<p class="doux">${pl(propres, 'prise')} de ce bloc ${propres > 1 ? 'ont leur' : 'a sa'} propre couleur.</p><div class="rang">${bt('unifier', 'Tout mettre à la couleur du bloc')}</div>` : ''}
    <label>Notes<textarea id="b-notes" maxlength="1000" placeholder="Intention, méthode, retours de l'équipe">${esc(b.notes)}</textarea></label>
    <label class="coche"><input type="checkbox" id="b-pan" ${b.pan ? 'checked' : ''}>Pan d'entraînement, sans départ ni top</label>
    <div class="rang">${bt('fiche', 'Fiche du bloc', '', undefined, 'fort')}${bt('miroirbloc', 'Retourner en miroir')}</div>
    ${choix('f-copiebloc', 'Copier ce bloc sur un mur', listeMurs(), '', 'Choisir un mur')}<div class="rang">${bt('suppbloc', 'Supprimer ce bloc')}</div>`;
}
function gestes(b) { // pour chaque étape, l'écart avec l'autre main
  return b.seq.map((e, k) => { const p = position(b.seq, k), o = { MG: 'MD', MD: 'MG' }[e.m]; if (!o || !p[o] || !groupes.has(p[o]) || !groupes.has(e.i)) return null; const d = ecart(e.i, p[o]); return { d, ...juge(d, prefs.taille) }; });
}
const nomPrise = i => MODELES[i.t].nom;
const bon = (g, e) => g.total < .01 || e.g === 'Jeté';
function phrase(g, e) {
  const T = nb(prefs.taille / 100) + ' m'; if (e.g === 'Jeté' && g.total > .01) return `Jeté : il faut aller chercher environ ${cm(g.total)} de plus que l'allonge, pour ${T}.`;
  if (g.total < .01) return `Allonge suffisante pour ${T}.${g.groupe ? ' Position très ramassée : un pied est haut, vérifie que ça se grimpe.' : ''}`;
  const c = g.causes.map(m => MEMBRES[m].toLowerCase()); return `Trop loin d'environ ${cm(g.total)} pour ${T}. ${c.length ? `Un seul appui à changer : ${c.join(' ou ')}.` : 'Il faut changer au moins deux appuis.'}`;
}
function ajoute(m, i) { const b = actif(); if (b.seq.length >= 80) return aide('80 étapes au maximum.'); b.seq.push({ m, i }); etape = b.seq.length - 1; if (m === 'MG' || m === 'MD') membre = m === 'MG' ? 'MD' : 'MG'; valide(); dessine(); }
function ongSeq(b) {
  const g = gestes(b), e = b.seq[etape], cl = e ? grimpeurA(etape) : null;
  const gab = b.seq.length ? [...new Set([155, 170, 185, prefs.taille])].sort((a, b) => a - b).map(T => { const l = b.seq.flatMap((x, k) => { const q = grimpeurA(k, T); return q && !bon(q, x) ? [k + 1] : []; }); return `<tr><th>${nb(T / 100)} m</th><td>${l.length ? `Trop loin : étape${l.length > 1 ? 's' : ''} ${l.join(', ')}` : 'Tout est à portée'}</td></tr>`; }).join('') : '';
  return `<p class="doux">Choisis un membre, puis touche les prises dans l'ordre. Le grimpeur se place à chaque étape.</p><div class="rang membres">${Object.entries(MEMBRES).map(([k, n]) => bt('membre', `<i style="background:${TEINTE[k]}"></i>${n}`, k, membre === k)).join('')}</div>
    <div class="rang">${membre[0] === 'P' ? bt('libre', 'Laisser ce pied libre', membre) : ''}${bt('autoseq', confSeq ? 'Remplacer ma séquence ?' : b.seq.length ? 'Refaire une proposition' : 'Proposer une séquence', '', undefined, confSeq ? 'fort' : '')}${b.seq.length ? bt('videseq', 'Tout effacer') : ''}</div>
    ${cl ? `<p class="${bon(cl, e) ? 'doux' : 'alerte'}">${phrase(cl, e)}</p>${choix('s-geste', `Geste de l'étape ${etape + 1}`, D.GESTES, e.g, 'Simple')}` : ''}
    <ol id="seq">${b.seq.map((e, k) => `<li><button data-a="etape" data-v="${k}" aria-pressed="${etape === k}"><i style="background:${TEINTE[e.m]}"></i>${k + 1}. ${MEMBRES[e.m]}${e.g ? ', ' + e.g.toLowerCase() : ''}<small>${item(e.i) ? esc(nomPrise(item(e.i))) : 'Libre'}${g[k] ? ` · ${cm(g[k].d)}, ${g[k].n}` : ''}</small></button><button data-a="otepas" data-v="${k}" aria-label="Retirer l'étape ${k + 1}">×</button></li>`).join('')}</ol>${gab ? `<h3>Selon la taille</h3><table class="gab">${gab}</table>` : ''}${reglTaille()}`;
}
function ongListe() {
  const ni = b => { const k = COTATIONS.indexOf(b.cot); return D.NIVEAUX.findIndex(n => k >= n[1] && k <= n[2]); }, S = secteurs(), J = new Date(Date.now() + 6048e5).toISOString().slice(0, 10), info = E.blocs.map(b => ({ b, n: ni(b), s: secteurDe(b) })), f = filtre;
  if (f.sect && !S.includes(f.sect)) f.sect = '';
  const l = info.filter(x => (f.niveau === '' || x.n === +f.niveau) && (!f.style || x.b.style === f.style) && (!f.sect || x.s === f.sect) && (!f.etat || (f.etat === 'bientot' ? x.b.demonte && x.b.demonte <= J : x.b.etat === f.etat))).sort((a, b) => f.tri ? (a.b[f.tri] || '9').localeCompare(b.b[f.tri] || '9') : COTATIONS.indexOf(a.b.cot) - COTATIONS.indexOf(b.b.cot));
  const st = D.STYLES.map(s => [s, E.blocs.filter(b => b.style === s).length]), mx = Math.max(1, ...st.map(x => x[1])), sans = E.blocs.filter(b => !b.style).length;
  return `<div class="deux">${choix('q-niveau', 'Niveau', D.NIVEAUX.map((n, i) => [String(i), n[0]]), f.niveau, 'Tous')}${choix('q-style', 'Style', D.STYLES, f.style, 'Tous')}${choix('q-sect', 'Secteur', S, f.sect, 'Tous')}${choix('q-etat', 'État', [...D.ETATS, ['bientot', 'À démonter sous 7 jours']], f.etat, 'Tous')}</div>${choix('q-tri', 'Trier par', [['ouvert', 'Date d\'ouverture'], ['demonte', 'Date de démontage']], f.tri, 'Cotation')}
    <div id="blocs">${l.map(({ b, s }) => `<button data-a="bloc" data-v="${b.id}" aria-pressed="${b.id === E.actif}">${point(b.c)}<span>${esc(b.nom)}<small>${esc([s, b.style, b.etat, f.tri && b[f.tri] && jour(b[f.tri])].filter(Boolean).join(' · '))}</small></span>${b.cot}</button>`).join('') || '<p class="doux">Aucun bloc avec ces filtres.</p>'}</div>
    <h3>Répartition</h3><table class="rep"><tr><th>Secteur</th>${D.NIVEAUX.map(n => `<th>${n[0]}</th>`).join('')}</tr>${S.map(s => `<tr><th>${esc(s)}</th>${D.NIVEAUX.map((_, k) => { const n = info.filter(x => x.s === s && x.n === k).length; return `<td>${n || '·'}</td>`; }).join('')}</tr>`).join('')}<tr><th>Total</th>${D.NIVEAUX.map((_, k) => { const n = info.filter(x => x.n === k).length; return `<td class="${n ? '' : 'trou'}"><b>${n}</b></td>`; }).join('')}</tr></table>
    ${st.map(([s, n]) => `<div class="jauge"><span>${s}</span><b style="width:${n / mx * 100}%"></b>${n}</div>`).join('')}${sans ? `<p class="doux">${pl(sans, 'bloc')} sans style.</p>` : ''}`;
}
const panVisite = () => `<h3>${esc(E.nom)}</h3><p class="doux">Fais glisser la vue pour regarder autour de toi, et avance avec les flèches. Touche un bloc pour te placer devant ; les autres s'estompent.</p><div id="blocs">${E.blocs.map(b => `<button data-a="voir" data-v="${b.id}" aria-pressed="${vu === b.id}">${point(b.c)}<span>${esc(b.nom)}<small>${esc(secteurDe(b))}</small></span>${b.cot}</button>`).join('')}</div>`;

let dernier = '';
const cle = e => e?.id ? '#' + e.id : e?.dataset?.a ? `[data-a="${e.dataset.a}"][data-v="${CSS.escape(e.dataset.v || '')}"]` : e?.closest?.('[data-c]') ? `[data-c="${e.closest('[data-c]').dataset.c}"] ${e.dataset.v ? `[data-v="${CSS.escape(e.dataset.v)}"]` : 'input'}` : '';
function garde(zone, f) { const a = document.activeElement, k = zone.contains(a) ? cle(a) : ''; f(); if (k) zone.querySelector(k)?.focus({ preventScroll: true }); } // le focus survit au rafraîchissement
function dessine() {
  const P = $('panneau'), ou = mode + (mode === 'salle' ? sel?.id : mode === 'ouverture' ? onglet + deplie() : ''), y = ou === dernier ? P.scrollTop : 0; dernier = ou;
  if (sale) { sale = false; construit(); aRendre = true; } // les écarts affichés viennent de la scène à jour
  garde(P, () => { P.innerHTML = { salle: panSalle, ouverture: panOuverture, visite: panVisite }[mode](); }); P.scrollTop = y;
  document.querySelectorAll('nav button').forEach(b => b.setAttribute('aria-current', b.dataset.mode === mode));
  $('pave').hidden = mode !== 'visite'; $('recadrer').hidden = mode === 'visite'; barre(); aide();
}
let secret = 0, efface; // un message reste quelques secondes, puis laisse la place à la consigne
function aide(t) {
  if (t) { secret = performance.now() + 6000; $('aide').textContent = t; clearTimeout(efface); efface = setTimeout(() => { secret = 0; aide(); }, 6000); return; } if (performance.now() < secret) return;
  $('aide').textContent = mode === 'visite' ? '' : mode === 'salle' ? (sel ? '' : 'Touche un mur ou un objet pour le modifier.')
    : onglet === 'seq' ? `${MEMBRES[membre]} : touche une prise du bloc.` : arme ? `${MODELES[arme].nom} : touche un mur pour la poser.` : sel ? '' : 'Choisis une prise dans la liste, ou touche une prise du mur.';
}
const tailleDe = s => D.TAILLES.reduce((a, b) => Math.abs(b[1] - s) < Math.abs(a[1] - s) ? b : a);
function barre() {
  const B = $('barre'), i = mode === 'ouverture' && choisi(), poser = mode === 'ouverture' && arme && !i; B.hidden = !i && !poser;
  const b = (a, t, n, p) => `<button data-a="${a}" data-v="" ${n ? `class="ic" aria-label="${n}" title="${n}"` : ''} ${p === undefined ? '' : `aria-pressed="${!!p}"`}>${t}</button>`;
  const S = mode === 'ouverture' && onglet === 'seq' && !i && actif().seq.length; if (S) B.hidden = false; const De = $('detail'); if (De && i) garde(De, () => { De.innerHTML = detail(); });
  garde(B, () => {
    if (S) { const e = actif().seq[etape]; B.innerHTML = `<div class="grp">${bt('pas', '◀', -1, undefined, 'ic" aria-label="Étape précédente')}<output>${e ? `Étape ${etape + 1} sur ${S}<small>${MEMBRES[e.m]}${e.g ? ', ' + e.g.toLowerCase() : ''}</small>` : `${S} étapes`}</output>${bt('pas', '▶', 1, undefined, 'ic" aria-label="Étape suivante')}</div>`; return; }
    if (poser) { B.innerHTML = b('tg', '↺', 'Tourner à gauche avant la pose') + `<output>${poseR}°</output>` + b('td', '↻', 'Tourner à droite avant la pose (R)') + b('centre', 'Poser au centre du mur') + b('range', 'Ranger'); return; }
    if (!i) { B.innerHTML = ''; return; }
    const v = estVol(i), d = MODELES[i.t].dim, [n] = tailleDe(i.s);
    B.innerHTML = `<div class="grp">${b('tg', '↺', 'Tourner de 15° à gauche (Maj+R)')}${b('td', '↻', 'Tourner de 15° à droite (R)')}${b('moins', '−', 'Taille en dessous')}<output>${n}<small>${nb(d[0] * i.s, 0)} × ${nb(d[1] * i.s, 0)} cm</small></output>${b('plus', '+', 'Taille au-dessus')}${b('miroir', '⇋', 'Retourner en miroir')}</div>
      <div class="grp">${v ? '' : b('depart', 'Départ', '', i.role === 'depart') + b('top', 'Top', '', i.role === 'top')}${b('supprimer', 'Supprimer')}${b('deplier', plus ? 'Moins' : 'Plus…', '', plus)}</div>`;
  });
}

// ---------- Actions
function choisit(s) { if (sel?.id === s?.id) return; sel = s; if (s) { arme = null; fantome(null); } sale = true; if (s && mode === 'ouverture') { const i = choisi(); if (i.bloc && i.bloc !== E.actif) prendBloc(i.bloc); } dessine(); }
function prendBloc(id) { E.actif = id; etape = -1; enregistre(); }
function change(m) {
  const vf = vu; if (m === mode) return; lacheTout(true); secret = 0; sel = null; arme = null; fantome(null); const avantM = mode; mode = m; sale = true;
  if (m === 'visite') { departVisite(); if (avantM === 'ouverture' && face?.b) { construit(); devant(E.actif); } } else { touchesK.clear(); orb.enabled = true; vu = null; if (avantM === 'visite' || m === 'salle') recadre(); }
  focale(); if (avantM === 'visite' && m === 'ouverture' && vf) { prendBloc(vf); construit(); deFace({ b: actif() }); } dessine();
}
function retire(ids) { E.items = E.items.filter(x => !ids.has(x.id)); E.blocs.forEach(b => { if (b.seq.some(e => ids.has(e.i))) b.seq = b.seq.filter(e => !ids.has(e.i)); }); etape = Math.min(etape, actif().seq.length - 1); }
function supprime() {
  const o = choisi(); if (!o) return;
  if (sel.type === 'deco') E.deco = E.deco.filter(d => d !== o); else { retire(new Set([o.id, ...enfants(o.id).map(i => i.id)])); E.murs = E.murs.filter(x => x !== o); }
  sel = null; valide(); dessine();
}
function clone(i, plus = {}, ids, garde) { // copie une prise ou un volume avec ce qu'il porte ; ids : ancien vers nouveau, en gardant les rôles
  const c = { ...i, id: uid(), ...plus }; if (!ids && (c.role === 'depart' || c.role === 'top')) delete c.role; ids?.set(i.id, c.id); const l = [c];
  for (const e of E.items.filter(x => x.par === i.id && (!garde || garde(x)))) l.push(...clone(e, { par: c.id }, ids, garde)); return l;
}
const suitSeq = (seq, ids) => seq.filter(e => !e.i || ids.has(e.i)).map(e => ({ ...e, i: e.i && ids.get(e.i) }));
const rayon = i => Math.max(...MODELES[i.t].dim.slice(0, 2)) / 200 * i.s;
function duplique(tout) {
  const o = choisi(); if (!o) return;
  if (sel.type === 'deco') { if (E.deco.length >= MAX.deco) return aide('Limite d\'objets atteinte.'); const c = { ...o, id: uid(), x: pince(o.x + .8, -E.salle.l / 2 + .3, E.salle.l / 2 - .3), z: pince(o.z + .8, -E.salle.p / 2 + .3, E.salle.p / 2 - .3) }; E.deco.push(c); sel = { type: 'deco', id: c.id }; }
  else if (sel.type === 'mur') {
    if (E.murs.length >= MAX.murs) return aide(`Limite de ${MAX.murs} murs atteinte.`); if (tout && !place(enfants(o.id).length)) return;
    const c = { ...o, id: uid() }; D.placeLibre(E, c);
    if (tout) {
      const ids = new Map(), nv = new Map(), l = E.items.filter(i => i.par === o.id).flatMap(i => clone(i, { par: c.id }, ids)), an = [...new Set(l.map(i => i.bloc).filter(Boolean))]; if (E.blocs.length + an.length > MAX.blocs) return aide('Limite de blocs atteinte.');
      for (const a of an) { const b = bloc(a), k = { ...b, id: uid(), nom: b.nom.slice(0, 32) + ' (copie)', seq: suitSeq(b.seq, ids) }; nv.set(a, k.id); E.blocs.push(k); } for (const i of l) if (i.bloc) i.bloc = nv.get(i.bloc); E.items.push(...l);
    }
    E.murs.push(c); sel = { type: 'mur', id: c.id };
  } else {
    if (!place(1 + enfants(o.id).length)) return; const c = clone(o), n = c[0], m = mur(o.par), libre = (par, u, h) => { const w = mur(par); return Math.abs(u) <= w.w / 2 - rayon(n) * .6 && h >= .1 && h <= w.l1 + w.l2 - .1 && !E.items.some(x => x.par === par && x.u !== undefined && Math.hypot(x.u - u, D.cote(w, x) - h) < (rayon(x) + rayon(n)) * .85); };
    const pas = rayon(n) * 2 + .05, autour = (par, u, h) => { for (const k of [1, 1.5, 2, 3, 4]) for (let a = 0; a < 8; a++) { const x = u + Math.cos(a * Math.PI / 4) * pas * k, y = h + Math.sin(a * Math.PI / 4) * pas * k; if (libre(par, x, y)) return [x, y]; } return null; };
    let ok = false;
    if (m) { const q = autour(m.id, o.u, D.cote(m, o)); if (q) { n.u = q[0]; Object.assign(n, D.pan(m, q[1])); ok = true; } }
    else { const v = item(o.par), q = surVolume(v, o, n); if (q) { Object.assign(n, q); ok = true; } else { let r = v; while (!mur(r.par)) r = item(r.par); const w = mur(r.par), t = autour(w.id, r.u, D.cote(w, r)); if (t) { delete n.p; delete n.n; n.par = w.id; n.u = t[0]; Object.assign(n, D.pan(w, t[1])); ok = true; aide('Plus de place sur ce volume : la copie est posée sur le mur, à côté.'); } } }
    if (!ok) return aide('Pas de place libre à côté pour poser une copie.'); E.items.push(...c); sel = { type: sel.type, id: n.id };
  }
  valide(); dessine();
}
function surVolume(v, o, n) { // cherche une place sur la surface du volume, sans toucher les autres prises
  const me = new THREE.Mesh(geometrie(v.t)); me.scale.set(v.m ? -v.s : v.s, v.s, v.s); me.updateMatrixWorld(); const P = new THREE.Vector3(...o.p).multiplyScalar(v.s), N = new THREE.Vector3(...o.n).normalize(), A = new THREE.Vector3(0, 1, 0); if (Math.abs(N.y) > .9) A.set(1, 0, 0);
  const U = A.cross(N).normalize(), V = N.clone().cross(U), voisins = E.items.filter(x => x.par === v.id && x.p), r = new THREE.Raycaster();
  for (const k of [2.1, 3, 4.2, 5.5]) for (let a = 0; a < 12; a++) {
    const q = P.clone().addScaledVector(U, Math.cos(a * Math.PI / 6) * rayon(n) * k).addScaledVector(V, Math.sin(a * Math.PI / 6) * rayon(n) * k);
    for (const dir of [N, new THREE.Vector3(0, 0, 1)]) { r.set(q.clone().addScaledVector(dir, 1.5), dir.clone().negate()); const h = r.intersectObject(me)[0]; if (!h || h.point.z < .04 || voisins.some(x => new THREE.Vector3(...x.p).multiplyScalar(v.s).distanceTo(h.point) < (rayon(x) + rayon(n)) * .9)) continue; const nn = h.face.normal.clone(); if (v.m) nn.x *= -1; return { p: h.point.divideScalar(v.s).toArray(), n: nn.toArray() }; }
  } return null;
}
function tourne(d) {
  if (mode !== 'ouverture') return; const i = choisi(); if (i && arme) poseR = tourA(i.r + d); if (!i) { if (arme) { poseR = tourA(poseR + d); fantome(null); barre(); } return; }
  oriente(i, tourA(i.r + d)); valide(); barre();
}
function oriente(i, r) { const d = r - i.r; i.r = r; if (estVol(i)) enfants(i.id).forEach(x => { x.r = tourA(x.r + d); }); } // ce qui est vissé au volume tourne avec lui
function miroir(i, axe = i.r) { // retourne autour de son axe, avec tout ce qui est vissé dessus
  i.m = i.m ? 0 : 1; i.r = tourA(2 * axe - i.r); if (estVol(i)) E.items.forEach(x => { if (x.par === i.id) { x.p = [-x.p[0], x.p[1], x.p[2]]; x.n = [-x.n[0], x.n[1], x.n[2]]; miroir(x, axe); } });
}
function role(r) { const i = choisi(); i.role = i.role === r ? undefined : r; if (r === 'top' && i.role) E.items.forEach(x => { if (x !== i && x.bloc === i.bloc && x.role === 'top') delete x.role; }); valide(); dessine(); }
function taille1(s) { const i = choisi(), k = D.TAILLES.indexOf(tailleDe(i.s)); i.s = D.TAILLES[pince(k + s, 0, 4)][1]; valide(); barre(); }
function autoSeq(b) { // pour chaque prise de main : la meilleure main, et des pieds montés avant si l'allonge l'exige
  const l = duBloc(b).filter(i => groupes.has(i.id)).map(i => ({ i, id: i.id, p: lieu(i.id), y: lieu(i.id).y })).sort((a, z) => a.y - z.y), mains = l.filter(x => !estPied(x.i) && x.i.role !== 'pied'), marques = mains.filter(x => x.i.role === 'depart'), d = marques.length ? marques : mains.slice(0, 1); if (!d.length) return;
  const n = normale(d[0].id), cote = x => x.p.x * n.z - x.p.z * n.x, T = prefs.taille / 100, s = [], p = {}; d.sort((a, z) => cote(a) - cote(z));
  const cout = q => { const r = grimpeurA(0, prefs.taille - 6, q); return r ? (r.total > .01 ? 4 + r.total * 12 : 0) + (r.groupe ? .8 : 0) : 9; }, met = (m, x) => { if (p[m] !== x) { s.push({ m, i: x }); p[m] = x; } };
  function pieds(q, avant) { // q : mains visées ; avant : mains tenues pendant qu'on bouge les pieds
    const h = [q.MG, q.MD].map(k => l.find(x => x.id === k)), y = (h[0].y + h[1].y) / 2 - .78 * T, c0 = (cote(h[0]) + cote(h[1])) / 2, C = l.filter(x => x.y < Math.min(h[0].y, h[1].y) - .3 && x.y > y - .7).sort((a, z) => Math.abs(a.y - y) + Math.abs(cote(a) - c0) * .7 - Math.abs(z.y - y) - Math.abs(cote(z) - c0) * .7).slice(0, 6), L = [...C, null]; let best = null;
    for (const G of L) for (const Dr of L) { if (G && Dr && cote(G) > cote(Dr) + .12) continue; const k = { PG: G?.id || '', PD: Dr?.id || '' }, chg = (k.PG !== p.PG) + (k.PD !== p.PD), v = cout({ ...q, ...k }) + (avant && chg ? cout({ ...avant, ...k }) : 0) + chg * .22 + (!G) * .5 + (!Dr) * .5 + (G && G === Dr ? .25 : 0) + [G, Dr].reduce((t, x) => t + (x ? Math.abs(x.y - y) * .3 : 0), 0); if (!best || v < best.v) best = { v, k }; }
    return best;
  }
  const g0 = d[0].id, d0 = d.at(-1).id; met('MG', g0); met('MD', d0); const f0 = pieds({ MG: g0, MD: d0 }); met('PG', f0.k.PG); met('PD', f0.k.PD); let der = '';
  const va = (x, seule) => { const t = (seule ? [seule] : ['MG', 'MD']).map(m => { const q = { MG: p.MG, MD: p.MD, [m]: x.id }, f = pieds(q, { MG: p.MG, MD: p.MD }), a = l.find(z => z.id === q.MG), z = l.find(w => w.id === q.MD); return { m, f, v: f.v + (cote(a) > cote(z) + .1 ? .7 : 0) + (m === der ? .5 : 0) }; }).sort((a, z) => a.v - z.v)[0]; const K = t.f.k, chg = ['PG', 'PD'].filter(m => K[m] !== p[m]);
    if (chg.length === 2) { const c = chg.map(m => cout({ ...p, [m]: K[m] })), o = c[1] < c[0] ? [chg[1], chg[0]] : chg; if (Math.min(...c) >= 4) met(o[1], ''); o.forEach(m => met(m, K[m])); } else chg.forEach(m => met(m, K[m])); // si l'entre-deux est trop long, on lâche d'abord un pied
    met(t.m, x.id); der = t.m; };
  const suite = mains.filter(x => !d.includes(x) && x.y >= d[0].y - .1), top = suite.find(x => x.i.role === 'top'); if (top) { suite.splice(suite.indexOf(top), 1); suite.push(top); } for (const x of suite) va(x);
  if (suite.length) va(suite.at(-1), der === 'MG' ? 'MD' : 'MG'); b.seq = s.slice(0, 80);
}
const socle = i => { while (item(i.par)) i = item(i.par); return i; }; // ce qui est vissé directement au mur
function copieBloc(id) {
  const b = actif(), m = mur(id), garde = x => estVol(x) ? enfants(x.id).some(garde) : x.bloc === b.id, R = [...new Set(duBloc(b).map(socle))].filter(i => mur(i.par)); if (!R.length) return aide('Ce bloc n\'a pas encore de prise.'); if (E.blocs.length >= MAX.blocs) return aide('Limite de blocs atteinte.');
  // plusieurs murs : on les met bout à bout, de gauche à droite
  const a0 = rad(mur(R[0].par).ry), L = [...new Set(R.map(i => i.par))].map(mur).sort((p, q) => (p.x - q.x) * Math.cos(a0) - (p.z - q.z) * Math.sin(a0)), dep = new Map(); let x = 0; for (const w of L) { dep.set(w.id, x + w.w / 2); x += w.w; }
  const P = R.map(i => ({ i, u: dep.get(i.par) + i.u, h: D.cote(mur(i.par), i) })), us = P.map(p => p.u), g = Math.min(...us), d = Math.max(...us), haut = Math.max(...P.map(p => p.h)), W = m.w / 2 - .08;
  if (d - g > 2 * W || haut > m.l1 + m.l2 - .05) return aide(`Ce mur est trop petit : le bloc demande ${nb(d - g + .2, 1)} m de large et ${nb(haut + .1, 1)} m de haut.`);
  const la = E.items.filter(i => i.par === id).map(i => ({ u: i.u, h: D.cote(m, i), r: rayon(i) })), gene = s => P.reduce((n, p) => n + la.some(o => Math.hypot(o.u - p.u - s, o.h - p.h) < (o.r + rayon(p.i)) * .85), 0); let mieux = null;
  for (let s = -W - g; s <= W - d + 1e-6; s += Math.max(.02, (2 * W - d + g) / 60)) { const n = gene(s), c = Math.abs(s + (g + d) / 2); if (!mieux || n < mieux.n || (n === mieux.n && c < mieux.c)) mieux = { s, n, c }; }
  const n = { ...b, id: uid(), nom: b.nom.slice(0, 32) + ' (copie)', etat: 'Idée', ouvert: undefined, demonte: undefined }, ids = new Map(), l = P.flatMap(p => clone(p.i, { par: id, u: p.u + mieux.s, ...D.pan(m, p.h) }, ids, garde)); if (!place(l.length)) return;
  l.forEach(i => { if (i.bloc) i.bloc = n.id; }); n.seq = suitSeq(b.seq, ids); E.items.push(...l); E.blocs.push(n); E.actif = n.id; sel = null; etape = -1; valide(); construit(); deFace({ b: n }); dessine();
  const v = l.filter(estVol).length; aide(`Bloc copié sur ${D.nomMur(E, m)}${v ? ` avec ${v > 1 ? `ses ${v} volumes` : 'son volume'}` : ''}.${mieux.n ? ` Attention : ${pl(mieux.n, 'prise')} en touche${mieux.n > 1 ? 'nt' : ''} d'autres déjà là.` : ''}`);
}
function miroirBloc() { // les volumes qui ne servent qu'à ce bloc se retournent avec lui
  const b = actif(), l = duBloc(b); if (!l.length) return aide('Ce bloc n\'a pas encore de prise.'); const seul = i => !estVol(i) || enfants(i.id).every(x => estVol(x) || x.bloc === b.id), R = [...new Set(l.map(socle))].filter(i => mur(i.par)), ok = R.filter(seul), murs = new Map(); ok.forEach(i => murs.set(i.par, [...(murs.get(i.par) || []), i]));
  for (const L of murs.values()) { const us = L.map(i => i.u), c = Math.min(...us) + Math.max(...us); L.forEach(i => { i.u = c - i.u; miroir(i, 0); }); }
  b.seq.forEach(e => { e.m = { MG: 'MD', MD: 'MG', PG: 'PD', PD: 'PG' }[e.m]; }); valide(); dessine(); const f = R.length - ok.length; aide(`Bloc retourné.${f ? ` ${pl(f, 'volume')} partagé${f > 1 ? 's' : ''} avec un autre bloc ${f > 1 ? 'n\'ont' : 'n\'a'} pas bougé.` : ''}`);
}
function murRegarde() { ray.setFromCamera(pt.set(0, 0), cam); const u = touches()[0]?.object.userData; return (u && mur(support(u))) || (face?.m && mur(face.m.id)) || E.murs[0]; }
const actions = {
  profil: v => { const m = choisi(), a = avant().murs.find(x => x.id === m.id); Object.assign(m, PROFILS[v]); suit(m, a); valide(); dessine(); },
  mur: v => { if (E.murs.length >= MAX.murs) return aide(`Limite de ${MAX.murs} murs atteinte.`); const m = { id: uid(), x: 0, z: 0, ry: 0, w: 3, ...PROFILS[v], c1: '#f2efe8', c2: '#f2efe8', bd: '', c3: 'noyer' }, ok = D.placeLibre(E, m); E.murs.push(m); sel = { type: 'mur', id: m.id }; valide(); dessine(); if (!ok) aide('Plus de place libre au sol : le mur est posé au centre.'); },
  deco: v => { if (face) recadre(); if (E.deco.length >= MAX.deco) return aide('Limite d\'objets atteinte.'); const s = E.salle, z0 = s.tf === 'tour' ? 0 : pince(profTapis(s) - s.p / 2 + .8, 0, s.p / 2 - .5); let x = 0, z = z0; for (let k = 0; k < 60 && E.deco.some(d => Math.hypot(d.x - x, d.z - z) < 1.3); k++) { x = (k % 2 ? 1 : -1) * Math.ceil((k % 12 + 1) / 2) * 1.3; z = z0 + Math.floor(k / 12) * 1.2; } const d = { id: uid(), t: v, x: pince(x, -s.l / 2 + .5, s.l / 2 - .5), z: pince(z, -s.p / 2 + .5, s.p / 2 - .5), ry: 0, c: { plante: '#f2efe8', grimpeur: '#22a6c7', lampes: '#ffb347' }[v] || '#c99f6b' }; E.deco.push(d); sel = { type: 'deco', id: d.id }; valide(); dessine(); },
  lum: v => { E.salle.lum = v; valide(); dessine(); }, bande: v => { const m = choisi(); m.bd = v; m.c3 ||= 'noyer'; valide(); dessine(); }, tf: v => { E.salle.tf = v; valide(); dessine(); }, plaf: v => { E.salle.plaf = v; valide(); dessine(); },
  fini: () => choisit(null), dupliquer: () => duplique(false), dupliquertout: () => duplique(true), supprimer: supprime, facemur: v => { deFace({ m: mur(v) }); dessine(); },
  bloc: v => { prendBloc(v); sel = null; sale = true; if (duBloc(actif()).length) deFace({ b: actif() }); dessine(); },
  faceactif: () => { if (face) return recadre(), dessine(); const m = murRegarde(); if (!m) return aide('Ajoute d\'abord un mur, dans l\'onglet Salle.'); deFace(duBloc(actif()).length ? { b: actif() } : { m }); dessine(); },
  nouveau: () => { if (E.blocs.length >= MAX.blocs) return aide('Limite de blocs atteinte.'); const c = COULEURS.find(c => !E.blocs.some(b => b.c === c)) || COULEURS[E.blocs.length % 12]; let k = E.blocs.length + 1; while (E.blocs.some(b => b.nom === `Bloc ${k}`)) k++; const b = { id: uid(), nom: `Bloc ${k}`, c, cot: '5', etat: 'Idée', seq: [] }; E.blocs.push(b); E.actif = b.id; etape = -1; sel = null; onglet = 'prises'; valide(); dessine(); },
  isoler: () => { isole = !isole; sale = true; dessine(); }, onglet: v => { onglet = v; if (v === 'seq') { arme = null; fantome(null); sel = null; } sale = true; dessine(); },
  suppbloc: () => { const b = actif(); retire(new Set(duBloc(b).map(i => i.id))); E.blocs = E.blocs.filter(x => x !== b); if (!E.blocs.length) E.blocs.push({ id: uid(), nom: 'Bloc 1', c: '#d92b3a', cot: '5', seq: [] }); E.actif = E.blocs[0].id; sel = null; etape = -1; onglet = 'liste'; valide(); recadre(); dessine(); aide(`« ${b.nom} » est supprimé. La flèche ↶ le ramène.`); },
  unifier: () => { duBloc(actif()).forEach(i => delete i.c); valide(); dessine(); }, miroirbloc: miroirBloc, fiche: () => montreFiche(),
  fam: v => { fam = v; dessine(); }, arme: v => { arme = arme === v ? null : v; poseR = 0; sel = null; sale = true; fantome(null); dessine(); }, range: () => { arme = null; fantome(null); dessine(); },
  centre: () => { ray.setFromCamera(pt.set(0, 0), cam); const s = surface('', arme); if (s) pose1(s); else aide('Aucun mur au centre de la vue. Tourne la vue vers un mur.'); },
  voir: v => { vu = vu === v ? null : v; sale = true; dessine(); if (vu) devant(v); },
  tg: () => tourne(-15), td: () => tourne(15), moins: () => taille1(-1), plus: () => taille1(1), miroir: () => { miroir(choisi()); valide(); }, deplier: () => { plus = !plus; dessine(); },
  depart: () => role('depart'), top: () => role('top'), zone: () => role('zone'), pied: () => role('pied'),
  fin: () => { const i = choisi(), k = Object.keys(FINITIONS); i.fin = finActive = k[(k.indexOf(i.fin) + 1) % k.length]; valide(); barre(); },
  membre: v => { membre = v; dessine(); }, etape: v => { etape = +v; sale = true; dessine(); }, pas: v => { const n = actif().seq.length; etape = (etape + +v + n) % n; if (etape < 0) etape = 0; sale = true; dessine(); },
  otepas: v => { actif().seq.splice(+v, 1); etape = Math.min(etape, actif().seq.length - 1); valide(); dessine(); }, videseq: () => { actif().seq = []; etape = -1; valide(); dessine(); }, geste: () => {}, libre: v => { ajoute(v, ''); }, autoseq: () => { if (actif().seq.length && !confSeq) { confSeq = true; return dessine(); } confSeq = false; autoSeq(actif()); if (!actif().seq.length) return aide('Pose d\'abord quelques prises.'); etape = 0; valide(); if (!face) deFace({ b: actif() }); dessine(); },
};
document.addEventListener('click', e => { const b = e.target.closest('[data-a]'); if (!b) return; if (geste?.o) lacheTout(true); if (b.dataset.a !== 'autoseq' && confSeq) { confSeq = false; } actions[b.dataset.a](b.dataset.v); });
document.querySelectorAll('nav button').forEach(b => { b.onclick = () => change(b.dataset.mode); });
$('annuler').onclick = () => voyage(passe, futur); $('retablir').onclick = () => voyage(futur, passe); $('recadrer').onclick = () => { recadre(); dessine(); };

function suit(m, a) { // le mur change de forme : ses prises gardent leur place, un bord collé à un voisin reste collé
  const e = avant(), base = new Map(e.items.map(i => [i.id, i])), k = D.remappe(E.items, a, m, base);
  if (m.w !== a.w) { const v = e.murs.filter(x => x.id !== m.id).flatMap(D.bords), colle = D.bords(a).map(p => v.some(q => Math.hypot(p[0] - q[0], p[1] - q[1]) < .06)), s = colle[0] === colle[1] ? 0 : colle[0] ? 1 : -1, d = s * (m.w - a.w) / 2; m.x = a.x + d * Math.cos(rad(m.ry)); m.z = a.z - d * Math.sin(rad(m.ry)); const X = E.salle.l / 2 - .2, Z = E.salle.p / 2 - .2; m.x = pince(m.x, Math.min(-X, a.x), Math.max(X, a.x)); m.z = pince(m.z, Math.min(-Z, a.z), Math.max(Z, a.z)); }
  if (k) aide(`${pl(k, 'prise')} ne tenai${k > 1 ? 'en' : ''}t plus sur ce mur et ${k > 1 ? 'ont été ramenées' : 'a été ramenée'} au bord. La flèche ↶ annule.`); return k;
}
const cible = k => k === 'bc' ? [actif(), 'c'] : mode === 'salle' && sel ? [choisi(), k] : [E.salle, k];
function peint(k, v) { const [o, c] = cible(k); if (k === 'bc') { const a = avant().blocs.find(b => b.id === o.id)?.c; duBloc(o).forEach(i => { if (i.c === a) delete i.c; }); } o[c] = v; }
function regle(e, fini) { // aperçu pendant le geste, validation à la fin
  const t = e.target, k = t.dataset.f, id = t.id, v = t.type === 'checkbox' ? t.checked : t.value;
  if (id === 'code' || id === 'fichier') return;
  if (id.startsWith('p-')) { const p = id.slice(2); prefs[p] = p === 'taille' ? +v : v; if (p === 'taille') t.parentNode.querySelector('output').textContent = v + ' cm'; sale = true; if (fini) { stock.gardePrefs(prefs); dessine(); } return; }
  if (id.startsWith('q-')) { filtre[id.slice(2)] = v; if (fini) dessine(); return; }
  if (id === 'f-voirmur') { if (fini && v) { deFace({ m: mur(v) }); dessine(); } return; } if (id === 'f-copiebloc') { if (fini && v) copieBloc(v); return; }
  if (k) {
    const [o, c] = cible(k); o[c] = +v; t.parentNode.querySelector('output').textContent = lisible(v, t.dataset.u);
    if (sel?.type === 'mur' && ['w', 'l1', 'l2'].includes(k)) suit(o, avant().murs.find(m => m.id === o.id));
    if (fini && (k === 'l' || k === 'p')) { const n = D.rentre(E); if (n) aide(`${pl(n, 'élément')} ramené${n > 1 ? 's' : ''} dans la pièce. La flèche ↶ annule.`); }
  } else if ('perso' in t.dataset) peint(t.closest('[data-c]').dataset.c, v);
  else if (id === 'f-nom') E.nom = fini && !v.trim() ? avant().nom : v; else if (id === 'f-bnom') { const b = actif(); b.nom = fini && !v.trim() ? avant().blocs.find(x => x.id === b.id)?.nom || 'Bloc' : v; }
  else if (id === 'f-cot') actif().cot = v; else if (id === 'f-sect') choisi().sect = v.trim() || undefined; else if (id.startsWith('b-')) actif()[id.slice(2)] = v ? (v === true ? 1 : v) : undefined;
  else if (id === 'i-r') { oriente(choisi(), +v); $('o-r').textContent = v + '°'; } else if (id === 'i-c') choisi().c = v; else if (id === 'i-bloc') { if (!fini) return; const i = choisi(); E.blocs.forEach(b => { if (b.id !== v) b.seq = b.seq.filter(x => x.i !== i.id); }); i.bloc = v; if (i.role === 'top' && duBloc(bloc(v)).some(x => x !== i && x.role === 'top')) delete i.role; prendBloc(v); }
  else if (id === 's-geste') { if (actif().seq[etape]) actif().seq[etape].g = v || undefined; }
  else return;
  sale = true; if (!fini && t.matches('input[type=text],textarea')) saisie(); if (fini) { clearTimeout(minuteur); minuteur = 0; } if (fini) { valide(); t.matches('input[type=text],textarea') ? setTimeout(() => { if (!document.activeElement?.matches('#panneau input,#panneau textarea,#panneau select')) dessine(); }, 150) : dessine(); }
}
document.addEventListener('input', e => regle(e, false)); document.addEventListener('change', e => regle(e, true));
document.addEventListener('click', e => { const b = e.target.closest('.couls button'); if (!b) return; peint(b.closest('[data-c]').dataset.c, b.dataset.v); valide(); dessine(); });

// ---------- Pointeur
const ray = new THREE.Raycaster(), pt = new THREE.Vector2(), solP = new THREE.Plane(new THREE.Vector3(0, 1, 0), 0), v3 = new THREE.Vector3();
function vise(e, dx = 0, dy = 0) { const r = R.domElement.getBoundingClientRect(); pt.set((e.clientX + dx - r.left) / r.width * 2 - 1, 1 - (e.clientY + dy - r.top) / r.height * 2); ray.setFromCamera(pt, cam); }
const pale = u => u.type === 'prise' && isole && mode === 'ouverture' && item(u.id)?.bloc !== E.actif;
const touches = sauf => { const non = new Set(sauf ? [sauf, ...enfants(sauf).map(i => i.id)] : []); return ray.intersectObjects(monde.children.filter(g => g.visible), true).filter(h => h.object.isMesh && h.object.userData.type && !non.has(h.object.userData.id) && !pale(h.object.userData)); };
function surface(sauf, t) { // où une prise peut tenir sous le pointeur
  for (const h of touches(sauf)) {
    const u = h.object.userData;
    if (u.type === 'mur') { if (u.seg === undefined) return null; const l = h.object.worldToLocal(h.point.clone()); return { par: u.id, seg: u.seg, u: l.x, v: l.y + u.l / 2 }; }
    if (u.type === 'volume') { const v = item(u.id), l = groupes.get(v.id).worldToLocal(h.point.clone()).divideScalar(v.s), n = h.face.normal.clone(); if (v.m) n.x *= -1; return { par: v.id, p: l.toArray(), n: n.toArray() }; }
    if (u.type === 'deco') return null;
  } return null;
}
function fixe(i, s, libre) {
  for (const k of ['seg', 'u', 'v', 'p', 'n']) delete i[k]; Object.assign(i, s); if (s.seg === undefined) return; const m = mur(s.par);
  if (prefs.inserts && !libre && !estPied(i)) { const W = m.w / 2, L = pans(m)[s.seg].l; i.u = pince(Math.round((s.u + W - .1) / .2) * .2 + .1, .1, Math.max(.1, m.w - .1)) - W; i.v = pince(Math.round((s.v - .1) / .2) * .2 + .1, .1, Math.max(.1, L - .05)); } // les petits pieds se vissent n'importe où
  [i.u, i.v] = borne(m, s.seg, i.u, i.v).map(x => +x.toFixed(3));
}
function nouvelle(s) { const v = MODELES[arme].fam === 'volume', i = { id: uid(), t: arme, r: poseR, s: 1, m: 0 }; Object.assign(i, v ? { c: '#f2efe8' } : { bloc: E.actif, fin: finActive }); fixe(i, s); return i; }
function pose1(s) { if (!place()) return; const i = nouvelle(s); E.items.push(i); sel = { type: 'item', id: i.id }; fantome(null); valide(); const t = $('etatBloc'); if (t) t.textContent = etatBloc(actif()); barre(); aide(); }
function aimante(m) { // accroche les bords du mur à ceux des voisins
  let best = .35, dx = 0, dz = 0;
  for (const o of E.murs) if (o !== m) for (const a of D.bords(m)) for (const b of D.bords(o)) { const d = Math.hypot(a[0] - b[0], a[1] - b[1]); if (d < best) { best = d; dx = b[0] - a[0]; dz = b[1] - a[1]; } }
  m.x += dx; m.z += dz;
}
const racine = id => { let i = item(id); while (item(i?.par)) i = item(i.par); return i?.par; }, support = u => u.type === 'prise' || u.type === 'volume' ? racine(u.id) : u.id;
let geste = null; const doigts = new Set();
function lacheTout(annule) { // termine le geste en cours ; annule : remet l'objet où il était
  const g = geste; geste = null; orb.enabled = mode !== 'visite'; if (!g?.o || !g.bouge) return;
  if (annule) { const o = g.o; for (const k of ['par', 'seg', 'u', 'v', 'p', 'n', 'x', 'z']) delete o[k]; Object.assign(o, g.avant); sale = true; } else { valide(); dessine(); }
}
R.domElement.addEventListener('pointerdown', e => {
  if (e.rejoue) return; document.activeElement?.blur?.(); doigts.add(e.pointerId);
  if (doigts.size > 1) { // deuxième doigt : on rend la main à la caméra, premier doigt compris
    const g = geste, tenait = g && !orb.enabled && mode !== 'visite'; lacheTout(true);
    if (tenait) { const f = new PointerEvent('pointerdown', { pointerId: g.id, pointerType: 'touch', clientX: g.px ?? g.x, clientY: g.py ?? g.y, button: 0, buttons: 1, bubbles: true }); f.rejoue = true; R.domElement.dispatchEvent(f); } return;
  }
  if (e.button) return;
  geste = { x: e.clientX, y: e.clientY, id: e.pointerId }; try { R.domElement.setPointerCapture(e.pointerId); } catch { /* pointeur déjà parti */ }
  if (mode === 'visite') { geste.yaw = pied.yaw; geste.pitch = pied.pitch; return; }
  vise(e); const u = touches()[0]?.object.userData; geste.u = u; if (!u) return; const doigt = e.pointerType === 'touch';
  if (mode === 'ouverture' && onglet !== 'seq' && (u.type === 'prise' || (u.type === 'volume' && !arme))) { geste.objet = 1; if (!doigt || sel?.id === u.id) { const o = geste.o = item(u.id), r = R.domElement.getBoundingClientRect(), c = lieu(o.id, 0).project(cam); geste.dx = (c.x + 1) / 2 * r.width + r.left - e.clientX; geste.dy = (1 - c.y) / 2 * r.height + r.top - e.clientY; } }
  if (mode === 'salle' && sel?.id === support(u) && ray.ray.intersectPlane(solP, v3)) { const o = geste.o = choisi(); geste.dx = o.x - v3.x; geste.dz = o.z - v3.z; }
  if (geste.o) { geste.avant = structuredClone(geste.o); orb.enabled = false; }
}, true);
R.domElement.addEventListener('pointermove', e => {
  if (!geste || geste.id !== e.pointerId) { if (!geste && e.pointerType === 'mouse') survole(e); return; }
  if (e.pointerType === 'mouse' && !e.buttons) return lacheTout(); // bouton relâché ailleurs
  geste.px = e.clientX; geste.py = e.clientY; if (!geste.bouge && Math.hypot(e.clientX - geste.x, e.clientY - geste.y) < 6) return;
  geste.bouge = true; fantome(null);
  if (mode === 'visite') { pied.yaw = geste.yaw + (e.clientX - geste.x) * .005; pied.pitch = pince(geste.pitch + (e.clientY - geste.y) * .004, -1.3, 1.3); aRendre = true; return; }
  const o = geste.o; if (!o) return;
  if (mode === 'ouverture') {
    if (sel?.id !== o.id) choisit({ type: 'item', id: o.id }); vise(e, geste.dx, geste.dy); const s = surface(o.id); if (s) { fixe(o, s); sale = true; }
  } else { vise(e); if (!ray.ray.intersectPlane(solP, v3)) return; const s = E.salle, X = s.l / 2 - .2, Z = s.p / 2 - .2; o.x = +pince(v3.x + geste.dx, -X, X).toFixed(2); o.z = +pince(v3.z + geste.dz, -Z, Z).toFixed(2); if (sel.type === 'mur') aimante(o); sale = true; }
});
function lache(e) {
  doigts.delete(e.pointerId); const g = geste; if (!g || g.id !== e.pointerId) return; if (g.bouge || e.type === 'pointercancel') return lacheTout(e.type === 'pointercancel'); lacheTout(); if (mode === 'visite') return;
  const u = g.u; if (mode === 'salle') { const id = u && support(u); return choisit(id ? { type: mur(id) ? 'mur' : 'deco', id } : null); }
  if (onglet === 'seq') { const i = u?.type === 'prise' && item(u.id); if (!i) return; if (i.bloc !== E.actif) return aide('Cette prise appartient à un autre bloc.'); return ajoute(membre, i.id); }
  if (g.objet) return choisit({ type: 'item', id: u.id });
  if (arme) { vise(e); const s = surface(''); if (s) pose1(s); return; } choisit(null);
}
for (const t of ['pointerup', 'pointercancel']) addEventListener(t, lache, true); addEventListener('blur', () => { doigts.clear(); lacheTout(); touchesK.clear(); });
R.domElement.addEventListener('pointerleave', () => fantome(null));

let ombre = null; // aperçu de la prise sous la souris
function fantome(i) {
  if (ombre) { ombre.traverse(o => o.material?.dispose()); ombre.removeFromParent(); ombre = null; aRendre = true; } if (!i) return;
  const h = groupes.get(i.par); if (!h) return; ombre = new THREE.Group(); ombre.add(new THREE.Mesh(geometrie(i.t), new THREE.MeshStandardMaterial({ color: i.c || actif().c, transparent: true, opacity: .6 }))); placeItem(ombre, i, mur(i.par), item(i.par)); h.add(ombre); aRendre = true;
}
function survole(e) {
  if (mode === 'visite') return; vise(e); const t = touches()[0]?.object.userData.type;
  R.domElement.style.cursor = mode === 'ouverture' ? (onglet === 'seq' ? (t === 'prise' ? 'pointer' : '') : t === 'prise' || (t === 'volume' && !arme) ? 'grab' : arme ? 'crosshair' : '') : t ? 'pointer' : '';
  if (mode === 'ouverture' && arme && t !== 'prise') { const s = surface(''); fantome(s && nouvelle(s)); } else if (ombre) fantome(null);
}

// ---------- Visite à pied
const pied = { x: 0, z: 0, yaw: 0, pitch: 0 }, touchesK = new Set();
function bloque(x, z) { // murs et meubles ne se traversent pas
  for (const m of E.murs) { const a = rad(m.ry), dx = x - m.x, dz = z - m.z, u = dx * Math.cos(a) - dz * Math.sin(a), w = dx * Math.sin(a) + dz * Math.cos(a), pf = Math.min(0, ...pans(m).map(p => p.z + p.l * p.s)); if (Math.abs(u) < m.w / 2 + .25 && w < .35 && w > pf - .45) return true; }
  for (const d of E.deco) { const t = EMPRISE[d.t]; if (!t) continue; const a = rad(d.ry), dx = x - d.x, dz = z - d.z; if (Math.abs(dx * Math.cos(a) - dz * Math.sin(a)) < t[0] / 2 + .2 && Math.abs(dx * Math.sin(a) + dz * Math.cos(a)) < t[1] / 2 + .2) return true; } return false;
}
const dansSalle = () => { const s = E.salle; pied.x = pince(pied.x, .4 - s.l / 2, s.l / 2 - .4); pied.z = pince(pied.z, .4 - s.p / 2, s.p / 2 - .4); };
function libere() { dansSalle(); if (!bloque(pied.x, pied.z)) return; const { x, z } = pied; for (let r = .3; r < 12; r += .3) for (let a = 0; a < 6.28; a += .4) { pied.x = x + Math.cos(a) * r; pied.z = z + Math.sin(a) * r; const p = [pied.x, pied.z]; dansSalle(); if (p[0] === pied.x && p[1] === pied.z && !bloque(...p)) return; } pied.x = x; pied.z = z; }
function departVisite() { orb.enabled = false; const s = E.salle; Object.assign(pied, { x: 0, z: s.tf === 'tour' ? s.p / 2 - profTapis(s) : s.p / 2 - 1, yaw: 0, pitch: .05 }); libere(); }
function devant(id) {
  const c = new THREE.Vector3(), d = new THREE.Vector3(); let n = 0;
  for (const i of duBloc(bloc(id))) { const p = lieu(i.id), m = D.murDe(E, i); if (!p || !m) continue; c.add(p); d.add(v3.set(Math.sin(rad(m.ry)), 0, Math.cos(rad(m.ry)))); n++; }
  if (!n) return aide('Ce bloc n\'a pas encore de prise.'); c.divideScalar(n); d.normalize();
  const dur = []; monde.traverse(o => { if (o.isMesh && !o.isInstancedMesh && ['mur', 'volume', 'deco'].includes(o.userData.type)) dur.push(o); }); const pr = duBloc(bloc(id)).map(i => lieu(i.id, .08)).filter(Boolean).slice(0, 24), oeil = new THREE.Vector3(), r = new THREE.Raycaster(); let top = null;
  cherche: for (const D0 of [4.4, 5.4, 3.5, 6.5]) for (const t of [0, -1.2, 1.2, -2.4, 2.4]) { // l'endroit d'où l'on voit le plus de prises
    pied.x = c.x + d.x * D0 + d.z * t; pied.z = c.z + d.z * D0 - d.x * t; const x0 = pied.x, z0 = pied.z; dansSalle(); if (Math.hypot(pied.x - x0, pied.z - z0) > .6 || bloque(pied.x, pied.z)) continue;
    oeil.set(pied.x, 1.6 + niveau(E.salle, pied.x, pied.z), pied.z); let k = 0; for (const q of pr) { v3.subVectors(q, oeil); r.far = v3.length() - .06; r.set(oeil, v3.normalize()); if (!r.intersectObjects(dur, false).length) k++; }
    if (!top || k > top.k) top = { k, x: pied.x, z: pied.z }; if (k === pr.length) break cherche;
  }
  if (top) { pied.x = top.x; pied.z = top.z; } else { pied.x = c.x + d.x * 4.4; pied.z = c.z + d.z * 4.4; libere(); }
  pied.yaw = Math.atan2(pied.x - c.x, pied.z - c.z); pied.pitch = Math.atan2(c.y - 1.6, Math.hypot(pied.x - c.x, pied.z - c.z)); aRendre = true;
}
const CLES = { ArrowUp: 'av', KeyW: 'av', ArrowDown: 'ar', KeyS: 'ar', ArrowLeft: 'ga', KeyA: 'ga', ArrowRight: 'dr', KeyD: 'dr' };
$('pave').querySelectorAll('button').forEach(b => { b.onpointerdown = e => { b.setPointerCapture(e.pointerId); touchesK.add(b.dataset.k); }; b.onpointerup = b.onpointercancel = b.onlostpointercapture = () => touchesK.delete(b.dataset.k); b.oncontextmenu = e => e.preventDefault(); b.onclick = e => { if (!e.detail) { touchesK.add(b.dataset.k); setTimeout(() => touchesK.delete(b.dataset.k), 250); } }; });
addEventListener('keydown', e => {
  if (document.querySelector('dialog[open]')) return; const k = e.key.toLowerCase(), texte = e.target.matches('input:not([type=range],[type=checkbox],[type=color]),textarea');
  if ((e.ctrlKey || e.metaKey) && (k === 'z' || k === 'y')) { if (texte) return; e.preventDefault(); return k === 'y' || e.shiftKey ? voyage(futur, passe) : voyage(passe, futur); }
  if (e.ctrlKey || e.metaKey || e.altKey || e.target.matches('input,textarea,select')) return;
  if (mode === 'visite') { if (CLES[e.code] ) { e.preventDefault(); touchesK.add(CLES[e.code]); } return; }
  if (geste?.o) lacheTout(true); // une touche interrompt le glisser en cours
  if (k === 'r') tourne(e.shiftKey ? -15 : 15); else if (k === 'delete' || k === 'backspace') supprime(); else if (k === 'escape') { arme = null; fantome(null); sel = null; sale = true; dessine(); }
  else if (k.startsWith('arrow') && mode === 'ouverture') { const i = choisi(), m = i && mur(i.par); if (!m) return; e.preventDefault(); const d = e.shiftKey ? .01 : .05, u = i.u + d * ((k === 'arrowright') - (k === 'arrowleft')), h = D.cote(m, i) + d * ((k === 'arrowup') - (k === 'arrowdown')); fixe(i, { par: i.par, u, ...D.pan(m, h) }, true); valide(); }
});
addEventListener('keyup', e => touchesK.delete(CLES[e.code]));
function marche(dt) {
  const f = touchesK.has('av') - touchesK.has('ar'), l = touchesK.has('dr') - touchesK.has('ga');
  if (f || l) { const c = Math.cos(pied.yaw), n = Math.sin(pied.yaw), k = 2.6 * dt / Math.hypot(f, l), dx = (l * c - f * n) * k, dz = (-l * n - f * c) * k; if (!bloque(pied.x + dx, pied.z)) pied.x += dx; if (!bloque(pied.x, pied.z + dz)) pied.z += dz; dansSalle(); aRendre = true; }
  cam.position.set(pied.x, 1.6 + niveau(E.salle, pied.x, pied.z), pied.z); cam.rotation.set(pied.pitch, pied.yaw, 0, 'YXZ');
}

// ---------- Fiche d'un bloc
let telecharge = null; const permis = d => { telecharge = d; if (d) $('telecharger').hidden = $('fiche-image').hidden = false; };
if (window.claude) window.claude.use?.('downloads').then(permis).catch(() => {}); else permis({ save: async ({ filename, data }) => { const a = document.createElement('a'); a.href = URL.createObjectURL(data); a.download = filename; a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 5000); } });
function photographie(b) {
  const p = cam.position.clone(), q = cam.quaternion.clone(), a = cam.aspect, f = cam.fov, l = vue.clientWidth, h = vue.clientHeight, r = R.getPixelRatio(), ancien = face; construit(true); face = { b }; const v = cadreFace({ b }, 1.25);
  cam.aspect = 1.25; cam.fov = 45; cam.position.copy(v.p); cam.lookAt(v.c); cam.updateProjectionMatrix(); cam.updateMatrixWorld(); const gen = genants; degage({ b }, v.p); R.setPixelRatio(1); R.setSize(1200, 960, false); masque(); R.render(scene, cam); const u = R.domElement.toDataURL('image/jpeg', .88);
  face = ancien; genants = gen; R.setPixelRatio(r); R.setSize(l, h); cam.aspect = a; cam.fov = f; cam.position.copy(p); cam.quaternion.copy(q); cam.updateProjectionMatrix(); sale = true; return u;
}
let ficheB = null;
function lignes(b) { return duBloc(b).filter(i => D.murDe(E, i)).map(i => ({ i, y: lieu(i.id).y })).sort((a, z) => a.y - z.y).map(({ i, y }) => ({ n: nomPrise(i), t: `${tailleDe(i.s)[0]}, ${nb(MODELES[i.t].dim[0] * i.s, 0)} × ${nb(MODELES[i.t].dim[1] * i.s, 0)} cm`, h: nb(y) + ' m', a: Math.round(tourA(i.r)) + '°', r: { depart: 'Départ', top: 'Top', zone: 'Zone', pied: 'Pied' }[i.role] || (mur(i.par) ? '' : 'Sur volume'), s: b.seq.flatMap((e, k) => e.i === i.id ? [`${k + 1} ${e.m}${e.g ? ' ' + e.g.toLowerCase() : ''}`] : []).join(', ') })); }
const jour = d => d ? d.split('-').reverse().join('/') : '';
const infos = b => [['Cotation', b.cot], ['Style', b.style], ['Secteur', secteurDe(b)], ['État', b.etat], ['Ouvreur', b.ouvreur], ['Ouvert le', jour(b.ouvert)], ['À démonter le', jour(b.demonte)]].filter(x => x[1]);
function montreFiche() {
  const b = actif(); if (!duBloc(b).length) return aide('Pose d\'abord quelques prises.'); const l = lignes(b), u = photographie(b), S = l.slice(0, 60); ficheB = { b, l, u };
  $('corps-fiche').innerHTML = `<h2 id="titre-fiche">${esc(b.nom)}, ${b.cot}</h2><p>${esc(infos(b).slice(1).map(x => x.join(' : ')).join(' · '))}</p><img alt="Le bloc vu de face" src="${u}">${b.notes ? `<p>${esc(b.notes)}</p>` : ''}<div class="scroll" style="overflow-x:auto;display:block"><table><tr><th>Prise</th><th>Taille</th><th>Hauteur</th><th>Angle</th><th>Rôle</th><th>Séquence</th></tr>${S.map(x => `<tr><td>${esc(x.n)}</td><td>${x.t}</td><td data-l="Hauteur">${x.h}</td><td data-l="Angle">${x.a}</td><td>${x.r}</td><td data-l="Séquence">${x.s}</td></tr>`).join('')}</table></div>${l.length > 60 ? `<p>Et ${l.length - 60} autres prises.</p>` : ''}`;
  $('fiche-retour').textContent = ''; $('fiche').showModal(); $('fiche').scrollTop = 0;
}
$('fiche-fermer').onclick = () => $('fiche').close();
$('fiche-texte').onclick = async () => { const { b, l } = ficheB, t = [`${b.nom}, ${b.cot}`, ...infos(b).slice(1).map(x => x.join(' : ')), b.notes || '', ...l.map(x => [x.n, x.t, `hauteur ${x.h}`, `angle ${x.a}`, x.r, x.s && `séquence ${x.s}`].filter(Boolean).join(' ; '))].filter(Boolean).join('\n'); try { await navigator.clipboard.writeText(t); $('fiche-retour').textContent = 'Texte copié.'; } catch { $('fiche-retour').textContent = 'La copie est bloquée par le navigateur.'; } };
$('fiche-image').onclick = async () => {
  const { b, l, u } = ficheB, im = new Image(); im.src = u; await im.decode(); const S = l.slice(0, 60), c = document.createElement('canvas'), g = c.getContext('2d'); c.width = 1200; c.height = 1140 + S.length * 34 + 60; g.fillStyle = '#fff'; g.fillRect(0, 0, c.width, c.height); g.fillStyle = '#17203a'; g.font = '800 54px "Barlow Semi Condensed",sans-serif'; g.fillText(`${b.nom}, ${b.cot}`, 40, 66, 1120); g.font = '500 24px Barlow,sans-serif'; g.fillText(infos(b).slice(1).map(x => x.join(' : ')).join('  ·  '), 40, 102, 1120); g.drawImage(im, 0, 122, 1200, 960);
  const X = [40, 300, 560, 690, 800, 940]; let y = 1122; g.font = '600 22px Barlow,sans-serif'; ['Prise', 'Taille', 'Hauteur', 'Angle', 'Rôle', 'Séquence'].forEach((t, k) => g.fillText(t, X[k], y)); g.font = '400 22px Barlow,sans-serif'; for (const x of S) { y += 34; [x.n, x.t, x.h, x.a, x.r, x.s].forEach((t, k) => g.fillText(t, X[k], y, (X[k + 1] || 1180) - X[k] - 8)); }
  c.toBlob(async o => { try { await telecharge.save({ filename: `bloc-${b.nom.normalize('NFD').replace(/[^\w]+/g, '-').toLowerCase()}.png`, data: o }); $('fiche-retour').textContent = 'Fiche téléchargée.'; } catch { $('fiche-retour').textContent = 'Téléchargement annulé.'; } }, 'image/png');
};

// ---------- Mes salles
const S = $('sauve'), dit = t => { $('retour').textContent = t; };
function listeSalles(conf) { $('salles').innerHTML = stock.liste().map(x => `<div><button data-ouvre="${x.id}" aria-pressed="${x.id === salleId}">${esc(x.nom)}<small>${x.id === salleId ? 'Ouverte, ' : ''}${new Date(x.maj).toLocaleString('fr-FR', { dateStyle: 'medium', timeStyle: 'short' })}</small></button><button data-double="${x.id}">Dupliquer</button><button data-jette="${x.id}" ${conf === x.id ? 'data-sur class="fort"' : ''}>${conf === x.id ? 'Confirmer' : 'Supprimer'}</button></div>`).join(''); }
$('salles').onclick = e => {
  const d = e.target.closest('button')?.dataset; if (!d) return;
  if (d.ouvre) { if (d.ouvre === salleId) return S.close(); ouvreSalle(d.ouvre) ? S.close() : dit('Cette salle est illisible.'); }
  if (d.double) { const s = lit(stock.charge(d.double)); if (!s) return dit('Cette salle est illisible.'); s.nom = s.nom.slice(0, 32) + ' (copie)'; stock.sauve(uid(), s.nom, JSON.stringify(s)); listeSalles(); }
  if (d.jette) { if (!('sur' in d)) { listeSalles(d.jette); return $('salles').querySelector('[data-sur]').focus(); } stock.supprime(d.jette); if (d.jette === salleId) { const r = stock.liste()[0]; if (!r || !ouvreSalle(r.id)) ouvreSalle(uid(), D.SALLES.vide()); } listeSalles(); codeCourant(); }
};
async function codeCourant() { $('code').value = ''; $('code').value = await stock.encode(JSON.stringify(E)); }
$('ouvrirSauve').onclick = () => { listeSalles(); dit(''); S.showModal(); codeCourant(); }; $('fermer').onclick = () => S.close();
$('copier').onclick = async () => { await codeCourant(); try { await navigator.clipboard.writeText($('code').value); dit('Code copié.'); } catch { $('code').select(); dit('La copie est bloquée ici : le code est sélectionné, copie-le à la main.'); } };
$('telecharger').onclick = async () => { await codeCourant(); try { await telecharge.save({ filename: 'salle-de-bloc.txt', data: new Blob([$('code').value], { type: 'text/plain' }) }); dit('Fichier téléchargé.'); } catch { dit('Téléchargement annulé.'); } };
async function importe(t) { let e = null; try { e = lit(await stock.decode(t)); } catch { /* code abîmé */ } if (!e) return dit('Ce code n\'est pas lisible. Vérifie qu\'il est entier.'); ouvreSalle(uid(), e); S.close(); }
$('charger').onclick = () => importe($('code').value); $('fichier').onchange = async e => { const f = e.target.files[0]; if (f) importe(await f.text()); e.target.value = ''; };
document.querySelectorAll('[data-salle]').forEach(b => { b.onclick = () => { const v = b.dataset.salle, id = uid(); ouvreSalle(id, D.nettoie(D.SALLES[v]())); if (v === 'vide') change('salle'); S.close(); }; });

// ---------- Démarrage
let t0 = 0;
function boucle(t) {
  const dt = Math.min(.05, (t - t0) / 1000); t0 = t;
  if (mode === 'visite') marche(dt); else { const c = cam.position, s = E.salle; orb.maxPolarAngle = Math.abs(c.x) < s.l / 2 && Math.abs(c.z) < s.p / 2 ? 2.7 : 1.36; orb.update(); if (c.y < .25) c.y = .25; }
  if (sale) { sale = false; ombre = null; construit(); const a = $('avis'); if (a && geste?.bouge) a.outerHTML = avis(); aRendre = true; }
  if (aRendre) { aRendre = false; masque(); R.render(scene, cam); }
}
function demarre(donnees) {
  let id = donnees?.id || stock.courante(), e = id && /^\w+$/.test(id) ? lit(stock.charge(id)) : null; if (!e && donnees?.salle) e = lit(donnees.salle);
  if (!e) { const r = stock.liste().find(x => lit(stock.charge(x.id))); if (r) { id = r.id; e = lit(stock.charge(id)); } }
  if (!e) { const v = stock.ancienne(); if (v) e = lit(v); id = uid(); e ||= D.nettoie(D.SALLES.buttes()); }
  if (['salle', 'ouverture'].includes(donnees?.mode)) mode = donnees.mode;
  const w = vue.clientWidth, h = vue.clientHeight; R.setSize(w, h); cam.aspect = w / h; focale(); const connue = !!stock.charge(id); ouvreSalle(id, e); if (connue && mode === 'ouverture' && duBloc(actif()).length) { deFace({ b: actif() }); dessine(); } taille.observe(vue); $('attente').remove(); R.setAnimationLoop(boucle);
  document.fonts?.load('800 40px "Barlow Semi Condensed"').then(() => { oublieEtiquettes(); sale = true; }).catch(() => {});
}
const chaud = window.claude?.hot;
chaud?.snapshot?.(() => ({ id: salleId, salle: JSON.stringify(E), mode }));
if (chaud?.ready) chaud.ready(demarre); else demarre(chaud?.data);
