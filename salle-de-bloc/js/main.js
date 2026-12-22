import * as THREE from 'three';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';
import { PRISES, VOLUMES, MODELES, FAMILLES, geometrie } from './prises.js';
import { creeMur, creeItem, creeDeco, creePiece, creeVis, placeItem, pans, borne, hauteur, oublieEtiquettes, niveau, DECOS } from './scene.js';
import { COTATIONS, COULEURS, FINITIONS, PROFILS, uid, vide, SALLES, nettoie } from './etat.js';

const $ = i => document.getElementById(i), CLE = 'salle-de-bloc-1';
const esc = t => String(t).replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
const pince = (v, a, b) => Math.min(b, Math.max(a, v));

// ---------- État, annulation, enregistrement
let E, mode = 'ouverture', sel = null, arme = null, fam = 'tout', isole = false, reglages = false, sale = true, finActive = 'grain';
const passe = [], futur = []; let present;
const fige = () => JSON.stringify(E);
function lit(texte) { try { return nettoie(JSON.parse(texte)); } catch { return null; } }
function enregistre() { try { localStorage.setItem(CLE, present); } catch { /* stockage refusé : on joue quand même */ } }
function valide() { // à appeler après chaque changement terminé
  const s = fige(); sale = true;
  if (s !== present) { passe.push(present); if (passe.length > 100) passe.shift(); futur.length = 0; present = s; enregistre(); }
  boutons();
}
function voyage(de, vers) {
  if (!de.length) return;
  vers.push(present); present = de.pop(); E = JSON.parse(present); enregistre(); sel = null; sale = true; dessine(); boutons();
}
const boutons = () => { $('annuler').disabled = !passe.length; $('retablir').disabled = !futur.length; };
function remplace(etat) { E = etat; sel = null; arme = null; valide(); dessine(); recadre(); }

const mur = id => E.murs.find(m => m.id === id), item = id => E.items.find(i => i.id === id), deco = id => E.deco.find(d => d.id === id);
const actif = () => E.blocs.find(b => b.id === E.actif), estVol = i => MODELES[i.t].fam === 'volume';
const choisi = () => sel && ({ mur, deco }[sel.type] || item)(sel.id);

// ---------- Rendu
const vue = $('vue');
const R = new THREE.WebGLRenderer({ antialias: true, powerPreference: 'high-performance' });
R.setPixelRatio(Math.min(devicePixelRatio, 2)); R.shadowMap.enabled = true; R.shadowMap.autoUpdate = false; R.shadowMap.type = THREE.PCFSoftShadowMap; R.toneMapping = THREE.NeutralToneMapping;
vue.prepend(R.domElement);
const scene = new THREE.Scene(), cam = new THREE.PerspectiveCamera(45, 1, .05, 120);
scene.background = new THREE.Color('#c9d3dc');
const pm = new THREE.PMREMGenerator(R); scene.environment = pm.fromScene(new RoomEnvironment(), .04).texture;
const ciel = new THREE.HemisphereLight('#fff', '#d8d2cc', 1), soleil = new THREE.DirectionalLight('#fff', 2);
soleil.castShadow = true; soleil.shadow.mapSize.set(2048, 2048); soleil.shadow.bias = -.0004; soleil.shadow.normalBias = .02;
soleil.position.set(-7, 20, 12); scene.add(ciel, soleil);
const orb = new OrbitControls(cam, R.domElement);
orb.maxPolarAngle = 1.52; orb.minDistance = 1; orb.maxDistance = 45; orb.enableDamping = true; orb.dampingFactor = .15;
let monde = new THREE.Group(), aRendre = true; scene.add(monde);
orb.addEventListener('change', () => { aRendre = true; });

function construit() {
  monde.traverse(o => { if (o.userData.jeter) o.geometry.dispose(); if (o.isInstancedMesh) o.dispose(); }); scene.remove(monde);
  monde = new THREE.Group(); monde.add(creePiece(E, mode === 'visite'));
  const parents = new Map(), est = id => sel?.id === id && mode !== 'visite', ot = isole && mode === 'ouverture';
  for (const m of E.murs) { const g = creeMur(m, est(m.id)); parents.set(m.id, [g, m]); monde.add(g); }
  for (const vol of [true, false]) for (const i of E.items) if (estVol(i) === vol) {
    const p = parents.get(i.par); if (!p) continue;
    const g = creeItem(i, E.blocs.find(b => b.id === i.bloc), est(i.id), ot && !vol && i.bloc !== E.actif);
    placeItem(g, i, p[1].w ? p[1] : null, p[1]); p[0].add(g); if (vol) parents.set(i.id, [g, i]);
  }
  for (const d of E.deco) monde.add(creeDeco(d, E.salle, est(d.id)));
  const soir = E.salle.lum === 'soir';
  ciel.intensity = soir ? .45 : 1.25; soleil.intensity = soir ? 1.7 : 1.75; soleil.color.set(soir ? '#ffc48a' : '#fff6ea'); scene.environmentIntensity = soir ? .3 : .6;
  scene.background.set(soir ? '#2b3050' : '#c9d3dc'); scene.add(monde); monde.updateMatrixWorld(true); monde.children.forEach(g => { if (g.userData.mur) creeVis(g); });
  const o = Math.hypot(E.salle.l, E.salle.p) / 2 + 1, c = soleil.shadow.camera; if (c.right !== o) { Object.assign(c, { left: -o, right: o, top: o, bottom: -o, near: 1, far: 50 }); c.updateProjectionMatrix(); }
  R.shadowMap.needsUpdate = true;
}
function masque() { // depuis l'extérieur, les murs qui nous tournent le dos au bord de la salle s'effacent
  const s = E.salle;
  for (const g of monde.children) {
    const dc = g.userData.deco; if (dc?.t === 'grimpeur') g.visible = mode !== 'visite' || Math.hypot(cam.position.x - dc.x, cam.position.z - dc.z) > 3;
    const m = g.userData.mur; if (!m) continue; const a = m.ry * Math.PI / 180, x = Math.sin(a), z = Math.cos(a);
    const dos = (cam.position.x - m.x) * x + (cam.position.z - m.z) * z < 0, bord = Math.abs(m.x - x * 2.2) > s.l / 2 || Math.abs(m.z - z * 2.2) > s.p / 2, v = mode === 'visite' || sel?.id === m.id || !(dos && bord);
    if (v !== g.visible) { g.visible = v; R.shadowMap.needsUpdate = true; }
  }
}
function recadre() {
  const s = E.salle, portrait = cam.aspect < 1;
  const tz = s.tf === 'tour' ? -s.p * .1 : -s.p / 4; orb.target.set(0, 1.5, tz); const d = Math.max(s.l * (portrait ? .62 : .84) / Math.min(cam.aspect, 1.5), 7) + 3.5;
  cam.position.set(d * .16, 1.5 + d * .42, tz + d * .86); orb.update(); aRendre = true;
}
const focale = () => { cam.fov = mode === 'visite' ? 68 : cam.aspect < 1 ? 55 : 45; cam.updateProjectionMatrix(); aRendre = true; };
const taille = new ResizeObserver(() => { const w = vue.clientWidth, h = vue.clientHeight; if (!w || !h) return; R.setSize(w, h); cam.aspect = w / h; focale(); });

// ---------- Vignettes du catalogue
const vign = {}; let photo;
function vignette(id, c) {
  const k = id + c; if (vign[k]) return vign[k];
  if (!photo) {
    const r = new THREE.WebGLRenderer({ alpha: true, antialias: true, preserveDrawingBuffer: true }), s = new THREE.Scene(), l = new THREE.DirectionalLight('#fff', 3);
    r.setSize(160, 160, false); r.toneMapping = THREE.NeutralToneMapping; l.position.set(-1, 3, 2); s.add(l, new THREE.HemisphereLight('#fff', '#889', 1.6));
    const m = new THREE.Mesh(new THREE.BufferGeometry(), new THREE.MeshStandardMaterial({ roughness: .6 })), k2 = new THREE.PerspectiveCamera(28, 1, .01, 20); s.add(m); photo = { r, s, m, k: k2 };
  }
  const { r, s, m, k: ca } = photo, g = geometrie(id); g.computeBoundingSphere();
  m.geometry = g; m.material.color.set(c); m.material.flatShading = false;
  const { center: ce, radius: ra } = g.boundingSphere; ca.position.set(ce.x + ra * 1.1, ce.y + ra * 2, ce.z + ra * 3.7); ca.lookAt(ce); r.render(s, ca);
  return vign[k] = r.domElement.toDataURL();
}

// ---------- Panneau
const curseur = (k, nom, a, b, pas, u, v) => `<label>${nom}<output>${lisible(v, u)}</output><input type="range" id="f-${k}" data-f="${k}" data-u="${u}" min="${a}" max="${b}" step="${pas}" value="${v}"></label>`;
const lisible = (v, u) => (+v).toLocaleString('fr-FR', { maximumFractionDigits: 2 }) + (u === '°' ? '°' : ' ' + u);
const couleurs = (k, nom, v, bois) => `<div class="doux">${nom}</div><div class="couls" data-c="${k}">${[...COULEURS, ...(bois ? ['bois', 'noyer'] : [])].map(c => `<button data-v="${c}" ${c[0] === '#' ? `style="background:${c}"` : `class="${c}"`} aria-pressed="${v === c}" aria-label="${{ bois: 'Bois clair', noyer: 'Bois foncé' }[c] || 'Couleur ' + c}"></button>`).join('')}<label title="Autre couleur"><input type="color" data-perso aria-label="${nom}, autre couleur" value="${{ bois: '#e2c597', noyer: '#54382a' }[v] || v}"></label></div>`;
const angle = a => a < 0 ? 'dalle' : a === 0 ? 'vertical' : a < 60 ? 'dévers' : 'toit';

function panSalle() {
  const o = choisi(), s = E.salle;
  if (sel?.type === 'mur') return `<h3>Mur choisi</h3><p class="doux">Fais-le glisser dans la vue. Les bords s'accrochent aux murs voisins. Sommet à ${lisible(hauteur(o), 'm')}.</p>
    <div class="rang">${Object.keys(PROFILS).map(p => `<button data-a="profil" data-v="${p}">${p}</button>`).join('')}</div>
    ${curseur('w', 'Largeur', 1, 8, .1, 'm', o.w)}${curseur('ry', 'Orientation', -180, 180, 5, '°', o.ry)}
    ${curseur('l1', 'Longueur du pan bas', .3, 5, .1, 'm', o.l1)}${curseur('a1', `Inclinaison du bas (${angle(o.a1)})`, -30, 60, 1, '°', o.a1)}
    ${curseur('l2', 'Longueur du pan haut', 0, 5, .1, 'm', o.l2)}${o.l2 ? curseur('a2', `Inclinaison du haut (${angle(o.a2)})`, -30, 90, 1, '°', o.a2) : ''}
    ${couleurs('c1', 'Couleur du bas', o.c1, 1)}${o.l2 ? couleurs('c2', 'Couleur du haut', o.c2, 1) : ''}
    <div class="doux">Bande décorative</div><div class="rang">${Object.entries({ '': 'Aucune', monte: 'Montante', descend: 'Descendante', chevron: 'Montagne' }).map(([k, n]) => `<button data-a="bande" data-v="${k}" aria-pressed="${(o.bd || '') === k}">${n}</button>`).join('')}</div>${o.bd ? couleurs('c3', 'Couleur de la bande', o.c3 || 'noyer', 1) : ''}
    <div class="rang"><button data-a="dupliquer">Dupliquer</button><button data-a="supprimer">Supprimer</button><button class="fort" data-a="fini">Terminé</button></div>`;
  if (sel?.type === 'deco') return `<h3>${DECOS[o.t].nom}</h3><p class="doux">Fais-le glisser dans la vue pour le déplacer.</p>${curseur('ry', 'Orientation', -180, 180, 5, '°', o.ry)}${couleurs('c', 'Couleur', o.c)}
    <div class="rang"><button data-a="dupliquer">Dupliquer</button><button data-a="supprimer">Supprimer</button><button class="fort" data-a="fini">Terminé</button></div>`;
  return `<h3>Ajouter un mur</h3><div class="rang">${Object.keys(PROFILS).map(p => `<button data-a="mur" data-v="${p}">${p}</button>`).join('')}</div>
    <h3>Ajouter un objet</h3><div class="rang">${Object.entries(DECOS).map(([k, d]) => `<button data-a="deco" data-v="${k}">${d.nom}</button>`).join('')}</div>
    <h3>La salle</h3><label>Nom, affiché au mur<input type="text" id="f-nom" maxlength="40" value="${esc(E.nom)}"></label>
    <div class="rang"><button data-a="lum" data-v="jour" aria-pressed="${s.lum === 'jour'}">Lumière de jour</button><button data-a="lum" data-v="soir" aria-pressed="${s.lum === 'soir'}">Ambiance du soir</button></div>
    ${curseur('l', 'Largeur', 8, 24, .5, 'm', s.l)}${curseur('p', 'Profondeur', 7, 18, .5, 'm', s.p)}${curseur('tp', 'Profondeur des tapis', 3, s.tf === 'tour' ? Math.min(s.l, s.p) / 2 - 1 : s.p, .1, 'm', s.tp)}
    <div class="rang">${[['tf', 'fond', 'Tapis au fond'], ['tf', 'tour', 'Tapis tout autour'], ['plaf', 'clair', 'Plafond clair'], ['plaf', 'beton', 'Plafond en béton']].map(([k, v, n]) => `<button data-a="${k}" data-v="${v}" aria-pressed="${s[k] === v}">${n}</button>`).join('')}</div>
    ${couleurs('tapis', 'Tapis', s.tapis)}${couleurs('mur', 'Murs de la pièce', s.mur)}${couleurs('sol', 'Sol', s.sol)}`;
}
function etatBloc(b) {
  const l = E.items.filter(i => i.bloc === b.id), dep = l.filter(i => i.role === 'depart').length, top = l.some(i => i.role === 'top');
  if (!l.length) return 'Aucune prise. Choisis-en une plus bas, puis touche un mur.';
  const pr = `${l.length} prise${l.length > 1 ? 's' : ''}`;
  return !dep && !top ? `${pr}. Il manque le départ et le top.` : !dep ? `${pr}. Il manque le départ.` : !top ? `${pr}. Il manque le top.` : `${pr}, départ et top en place.`;
}
function panOuverture() {
  const b = actif();
  return `<h3>Blocs</h3><div id="blocs">${E.blocs.map(x => `<button data-a="bloc" data-v="${x.id}" aria-pressed="${x === b}"><i style="background:${x.c}"></i><span>${esc(x.nom)}</span>${x.cot}</button>`).join('')}</div>
    <div class="rang"><button class="fort" data-a="nouveau">Nouveau bloc</button><button data-a="isoler" aria-pressed="${isole}">Isoler ce bloc</button></div>
    <p class="doux" id="etatBloc">${etatBloc(b)}</p>
    <details id="reglages" ${reglages ? 'open' : ''}><summary>Nom, cotation et couleur</summary><label>Nom du bloc<input type="text" id="f-bnom" maxlength="40" value="${esc(b.nom)}"></label>
    <label>Cotation<select id="f-cot">${COTATIONS.map(c => `<option ${c === b.cot ? 'selected' : ''}>${c}</option>`).join('')}</select></label>
    ${couleurs('bc', 'Couleur des prises', b.c)}
    <div class="rang"><button data-a="suppbloc">Supprimer ce bloc</button></div></details>
    <h3>Prises</h3><div class="rang">${Object.entries({ tout: 'Tout', ...FAMILLES }).map(([k, n]) => `<button data-a="fam" data-v="${k}" aria-pressed="${fam === k}">${n}</button>`).join('')}</div>
    <div class="prises">${[...PRISES, ...VOLUMES].filter(p => fam === 'tout' || p.fam === fam).map(p => `<button data-a="arme" data-v="${p.id}" aria-pressed="${arme === p.id}"><img alt="" src="${vignette(p.id, p.fam === 'volume' ? '#dcb988' : b.c)}">${esc(p.nom)}<small>${esc([p.marque, p.ref].filter(Boolean).join(' ') || `${p.dim[0]} × ${p.dim[1]} cm`)}</small></button>`).join('')}</div>`;
}
const panVisite = () => `<h3>${esc(E.nom)}</h3><p class="doux">Tu es dans la salle, à hauteur d'yeux. Fais glisser la vue pour regarder autour de toi, et avance avec les flèches.</p><div id="blocs">${E.blocs.map(b => `<button data-a="voir" data-v="${b.id}"><i style="background:${b.c}"></i><span>${esc(b.nom)}</span>${b.cot}</button>`).join('')}</div><p class="doux">Touche un bloc pour te placer devant.</p>`;
let dernier = '';
document.addEventListener('toggle', e => { if (e.target.id === 'reglages') reglages = e.target.open; }, true);
function dessine() {
  const P = $('panneau'), ou = mode + (mode === 'salle' ? sel?.id : ''), y = ou === dernier ? P.scrollTop : 0; dernier = ou;
  P.innerHTML = { salle: panSalle, ouverture: panOuverture, visite: panVisite }[mode](); P.scrollTop = y;
  document.querySelectorAll('nav button').forEach(b => b.setAttribute('aria-current', b.dataset.mode === mode));
  $('pave').hidden = mode !== 'visite'; $('recadrer').hidden = mode === 'visite'; barre(); aide();
}
function aide(t) {
  $('aide').textContent = t || (mode === 'visite' ? '' : mode === 'salle' ? (sel ? '' : 'Touche un mur ou un objet pour le modifier.')
    : arme ? `${MODELES[arme].nom} : touche un mur pour la poser.` : sel ? '' : 'Choisis une prise dans la liste, ou touche une prise du mur.');
}
function barre() {
  const B = $('barre'), i = mode === 'ouverture' && choisi(); B.hidden = !i; if (!i) { B.innerHTML = ''; return; }
  const b = (a, t, n, p) => `<button data-a="${a}" ${n ? `class="ic" aria-label="${n}" title="${n}"` : ''} ${p === undefined ? '' : `aria-pressed="${!!p}"`}>${t}</button>`;
  B.innerHTML = b('tg', '↺', 'Tourner à gauche (R avec Maj)') + b('td', '↻', 'Tourner à droite (R)') + b('moins', '−', 'Plus petit') + b('plus', '+', 'Plus grand')
    + (estVol(i) ? `<div class="couls" data-c="vc" style="grid-template-columns:repeat(7,28px);margin:4px">${['#f2efe8', '#dcb988', '#27407f', '#e8836b', '#f4c414', '#23252b'].map(c => `<button data-v="${c}" style="background:${c}" aria-label="Couleur ${c}" aria-pressed="${i.c === c}"></button>`).join('')}<label><input type="color" data-perso aria-label="Autre couleur" value="${i.c}"></label></div>`
      : b('miroir', '⇋', 'Retourner en miroir') + b('depart', 'Départ', '', i.role === 'depart') + b('top', 'Top', '', i.role === 'top') + b('fin', FINITIONS[i.fin]))
    + b('dupliquer', 'Copier') + b('supprimer', 'Supprimer');
}

// ---------- Actions
function choisit(s) { if (sel?.id === s?.id) return; sel = s; sale = true; if (s && mode === 'ouverture') { const i = choisi(); if (i.bloc && i.bloc !== E.actif) E.actif = i.bloc; } dessine(); }
function change(m) { mode = m; sel = null; arme = null; sale = true; m === 'visite' ? entre() : sort(); focale(); dessine(); }
function supprime() {
  const o = choisi(); if (!o) return;
  if (sel.type === 'deco') E.deco = E.deco.filter(d => d !== o);
  else {
    const m = new Set([o.id]); E.items.forEach(i => { if (m.has(i.par)) m.add(i.id); }); E.items.forEach(i => { if (m.has(i.par)) m.add(i.id); });
    E.murs = E.murs.filter(x => !m.has(x.id)); E.items = E.items.filter(x => !m.has(x.id));
  }
  sel = null; valide(); dessine();
}
function duplique() {
  const o = choisi(); if (!o) return; const c = { ...o, id: uid() };
  if (sel.type === 'mur' || sel.type === 'deco') { c.x = pince(o.x + .6, -E.salle.l / 2, E.salle.l / 2); c.z = pince(o.z + .8, -E.salle.p / 2, E.salle.p / 2); (sel.type === 'mur' ? E.murs : E.deco).push(c); }
  else { delete c.role; if (c.p) c.p = [c.p[0] + .05, c.p[1], c.p[2]]; else { const m = mur(c.par), d = MODELES[c.t].dim[0] / 100 * c.s + .05; c.u += c.u + d > m.w / 2 ? -d : d; } E.items.push(c); }
  sel = { type: sel.type, id: c.id }; valide(); dessine();
}
const tourne = d => { const i = choisi(); if (!i || mode !== 'ouverture') return; i.r = ((i.r + d + 180) % 360 + 360) % 360 - 180; valide(); };
const actions = {
  profil: v => { Object.assign(choisi(), PROFILS[v]); valide(); dessine(); },
  mur: v => { const m = { id: uid(), x: 0, z: 0, ry: 0, w: 3, ...PROFILS[v], c1: '#f2efe8', c2: '#f2efe8' }; E.murs.push(m); sel = { type: 'mur', id: m.id }; valide(); dessine(); },
  deco: v => { const d = { id: uid(), t: v, x: 0, z: E.salle.tf === 'tour' ? 0 : pince(E.salle.tp - E.salle.p / 2 + .8, 0, E.salle.p / 2 - .5), ry: 0, c: { plante: '#f2efe8', grimpeur: '#22a6c7' }[v] || '#c99f6b' }; E.deco.push(d); sel = { type: 'deco', id: d.id }; valide(); dessine(); },
  lum: v => { E.salle.lum = v; valide(); dessine(); },
  bande: v => { const m = choisi(); m.bd = v; m.c3 ||= 'noyer'; valide(); dessine(); },
  tf: v => { E.salle.tf = v; bornetapis(); valide(); dessine(); }, plaf: v => { E.salle.plaf = v; valide(); dessine(); },
  fini: () => choisit(null), dupliquer: duplique, supprimer: supprime,
  bloc: v => { E.actif = v; sel = null; valide(); dessine(); },
  nouveau: () => { const c = COULEURS.find(c => !E.blocs.some(b => b.c === c)) || COULEURS[E.blocs.length % 12], b = { id: uid(), nom: `Bloc ${E.blocs.length + 1}`, c, cot: '5' }; E.blocs.push(b); E.actif = b.id; sel = null; reglages = true; valide(); dessine(); },
  isoler: () => { isole = !isole; sale = true; dessine(); },
  suppbloc: () => { const b = actif(); E.blocs = E.blocs.filter(x => x !== b); E.items = E.items.filter(i => i.bloc !== b.id); if (!E.blocs.length) E.blocs.push({ id: uid(), nom: 'Bloc 1', c: '#d92b3a', cot: '5' }); E.actif = E.blocs[0].id; sel = null; valide(); dessine(); aide('Bloc supprimé. La flèche ↶ le ramène.'); },
  fam: v => { fam = v; dessine(); },
  arme: v => { arme = arme === v ? null : v; sel = null; sale = true; dessine(); },
  voir: v => devant(v),
  tg: () => tourne(-15), td: () => tourne(15),
  moins: () => { const i = choisi(); i.s = Math.max(.5, +(i.s - .1).toFixed(2)); valide(); }, plus: () => { const i = choisi(); i.s = Math.min(2, +(i.s + .1).toFixed(2)); valide(); },
  miroir: () => { const i = choisi(); i.m = i.m ? 0 : 1; valide(); },
  depart: () => role('depart'), top: () => role('top'),
  fin: () => { const i = choisi(), k = Object.keys(FINITIONS); i.fin = finActive = k[(k.indexOf(i.fin) + 1) % k.length]; valide(); barre(); },
};
function role(r) { const i = choisi(); i.role = i.role === r ? undefined : r; if (r === 'top' && i.role) E.items.forEach(x => { if (x !== i && x.bloc === i.bloc && x.role === 'top') delete x.role; }); valide(); dessine(); }
document.addEventListener('click', e => { const b = e.target.closest('[data-a]'); if (b) actions[b.dataset.a](b.dataset.v); });
document.querySelectorAll('nav button').forEach(b => { b.onclick = () => change(b.dataset.mode); });
$('annuler').onclick = () => voyage(passe, futur); $('retablir').onclick = () => voyage(futur, passe); $('recadrer').onclick = recadre;

const bornetapis = () => { const s = E.salle; s.tp = Math.min(s.tp, s.tf === 'tour' ? Math.min(s.l, s.p) / 2 - 1 : s.p); };
const cible = k => k === 'bc' ? [actif(), 'c'] : k === 'vc' ? [choisi(), 'c'] : mode === 'salle' && sel ? [choisi(), k] : [E.salle, k];
function regle(e, fini) { // curseurs, textes et couleurs : aperçu pendant le geste, validation à la fin
  const t = e.target, k = t.dataset.f;
  if (k) { const [o, c] = cible(k); o[c] = +t.value; if (o === E.salle) bornetapis(); t.parentNode.querySelector('output').textContent = lisible(t.value, t.dataset.u); }
  else if ('perso' in t.dataset) { const [o, c] = cible(t.closest('[data-c]').dataset.c); o[c] = t.value; }
  else if (t.id === 'f-nom') E.nom = t.value; else if (t.id === 'f-bnom') actif().nom = t.value; else if (t.id === 'f-cot') actif().cot = t.value;
  else return;
  sale = true; if (fini) { valide(); if (t.type !== 'text') { const id = t.id; dessine(); if (id) $(id)?.focus({ preventScroll: true }); } else setTimeout(() => { if (!document.activeElement?.matches('#panneau input')) dessine(); }, 150); }
}
document.addEventListener('input', e => regle(e, false)); document.addEventListener('change', e => regle(e, true));
document.addEventListener('click', e => { const b = e.target.closest('.couls button'); if (!b) return; const [o, c] = cible(b.closest('[data-c]').dataset.c); o[c] = b.dataset.v; valide(); dessine(); });

// ---------- Pointeur
const ray = new THREE.Raycaster(), pt = new THREE.Vector2(), solP = new THREE.Plane(new THREE.Vector3(0, 1, 0), 0), v3 = new THREE.Vector3();
function vise(e) { const r = R.domElement.getBoundingClientRect(); pt.set((e.clientX - r.left) / r.width * 2 - 1, 1 - (e.clientY - r.top) / r.height * 2); ray.setFromCamera(pt, cam); }
const touches = (sauf = '') => ray.intersectObjects(monde.children.filter(g => g.visible), true).filter(h => h.object.isMesh && h.object.userData.type && h.object.userData.id !== sauf);
function surface(sauf, vol) { // où une prise peut tenir sous le pointeur
  for (const h of touches(sauf)) {
    const u = h.object.userData;
    if (u.type === 'mur') { if (u.seg === undefined) return null; const l = h.object.worldToLocal(h.point.clone()); return { par: u.id, seg: u.seg, u: l.x, v: l.y + u.l / 2 }; }
    if (u.type === 'volume' && !vol) {
      const v = item(u.id), g = h.object.parent, l = g.worldToLocal(h.point.clone()).divideScalar(v.s), n = h.face.normal;
      return { par: v.id, p: l.toArray(), n: n.toArray() };
    }
    if (u.type === 'deco') return null;
  }
  return null;
}
function fixe(i, s) { for (const k of ['seg', 'u', 'v', 'p', 'n']) delete i[k]; Object.assign(i, s); if (s.seg !== undefined) [i.u, i.v] = borne(mur(s.par), s.seg, s.u, s.v).map(x => +x.toFixed(3)); }
function nouvelle(s) {
  const vol = MODELES[arme].fam === 'volume', i = { id: uid(), t: arme, r: 0, s: 1 };
  Object.assign(i, vol ? { c: '#f2efe8' } : { bloc: E.actif, fin: finActive }); fixe(i, s); return i;
}
function aimante(m) { // accroche les bords du mur à ceux des voisins
  const bords = w => { const a = w.ry * Math.PI / 180; return [-1, 1].map(k => [w.x + k * w.w / 2 * Math.cos(a), w.z - k * w.w / 2 * Math.sin(a)]); };
  let best = .35, dx = 0, dz = 0;
  for (const o of E.murs) if (o !== m) for (const a of bords(m)) for (const b of bords(o)) { const d = Math.hypot(a[0] - b[0], a[1] - b[1]); if (d < best) { best = d; dx = b[0] - a[0]; dz = b[1] - a[1]; } }
  m.x += dx; m.z += dz;
}
let geste = null; const doigts = new Set();
R.domElement.addEventListener('pointerdown', e => {
  document.activeElement?.blur?.(); doigts.add(e.pointerId);
  if (doigts.size > 1) { if (geste?.bouge && geste.o) valide(); geste = null; return; }
  if (e.button) return;
  geste = { x: e.clientX, y: e.clientY, id: e.pointerId };
  if (mode === 'visite') { geste.yaw = pied.yaw; geste.pitch = pied.pitch; return; }
  vise(e); const u = touches()[0]?.object.userData; geste.u = u;
  if (!u) return;
  if (mode === 'ouverture' && (u.type === 'prise' || (u.type === 'volume' && (!arme || MODELES[arme].fam === 'volume')))) geste.o = item(u.id);
  if (mode === 'salle' && sel?.id === (u.type === 'prise' || u.type === 'volume' ? racine(u.id) : u.id)) {
    const o = choisi(); solP.constant = 0; if (ray.ray.intersectPlane(solP, v3)) { geste.o = o; geste.dx = o.x - v3.x; geste.dz = o.z - v3.z; }
  }
  if (geste.o) orb.enabled = false;
}, true);
const racine = id => { let i = item(id); while (item(i?.par)) i = item(i.par); return i?.par; };
R.domElement.addEventListener('pointermove', e => {
  if (!geste || geste.id !== e.pointerId) { if (!geste && e.pointerType === 'mouse') survole(e); return; }
  if (!geste.bouge && Math.hypot(e.clientX - geste.x, e.clientY - geste.y) < 6) return;
  geste.bouge = true; fantome(null);
  if (mode === 'visite') { pied.yaw = geste.yaw + (e.clientX - geste.x) * .005; pied.pitch = pince(geste.pitch + (e.clientY - geste.y) * .004, -1.3, 1.3); aRendre = true; return; }
  const o = geste.o; if (!o) return; vise(e);
  if (mode === 'ouverture') {
    if (sel?.id !== o.id) choisit({ type: estVol(o) ? 'volume' : 'prise', id: o.id });
    const s = surface(o.id, estVol(o)); if (s) { fixe(o, s); sale = true; }
  } else if (ray.ray.intersectPlane(solP, v3)) {
    const s = E.salle, X = s.l / 2 - .2, Z = s.p / 2 - .2;
    o.x = +pince(v3.x + geste.dx, -X, X).toFixed(2); o.z = +pince(v3.z + geste.dz, -Z, Z).toFixed(2); if (sel.type === 'mur') aimante(o); sale = true;
  }
});
function lache(e) {
  doigts.delete(e.pointerId); const g = geste; if (!g || g.id !== e.pointerId) return; geste = null; orb.enabled = mode !== 'visite';
  if (g.bouge) { if (g.o) { valide(); barre(); } return; }
  if (e.type === 'pointercancel' || mode === 'visite') return;
  const u = g.u;
  if (mode === 'salle') { const id = u && (u.type === 'prise' || u.type === 'volume' ? racine(u.id) : u.id); return choisit(id ? { type: mur(id) ? 'mur' : 'deco', id } : null); }
  if (g.o) return choisit({ type: u.type, id: u.id });
  if (arme) { vise(e); const s = surface('', MODELES[arme].fam === 'volume'); if (s) { const i = nouvelle(s); E.items.push(i); sel = { type: 'item', id: i.id }; fantome(null); valide(); const t = $('etatBloc'); if (t) t.textContent = etatBloc(actif()); barre(); aide(); } return; }
  choisit(null);
}
R.domElement.addEventListener('pointerup', lache); R.domElement.addEventListener('pointercancel', lache);
R.domElement.addEventListener('pointerleave', () => fantome(null));

let ombre = null; // aperçu de la prise sous la souris
function fantome(i) {
  if (ombre) { ombre.removeFromParent(); ombre = null; aRendre = true; }
  if (!i) return;
  ombre = new THREE.Mesh(geometrie(i.t), new THREE.MeshStandardMaterial({ color: i.c || actif().c, transparent: true, opacity: .6 }));
  const g = new THREE.Group(); g.add(ombre); ombre = g; const m = mur(i.par), par = m || item(i.par); placeItem(g, i, m, par);
  let hote; monde.traverse(o => { if (o.userData.id === i.par) hote = o.parent; }); hote.add(g); aRendre = true;
}
function survole(e) {
  if (mode === 'visite') return; vise(e); const h = touches()[0], t = h?.object.userData.type;
  R.domElement.style.cursor = mode === 'ouverture' ? (t === 'prise' || (t === 'volume' && !arme) ? 'grab' : arme ? 'crosshair' : '') : t ? 'pointer' : '';
  if (mode === 'ouverture' && arme && t !== 'prise') { const s = surface('', MODELES[arme].fam === 'volume'); fantome(s && nouvelle(s)); } else if (ombre) fantome(null);
}

// ---------- Visite à pied
const pied = { x: 0, z: 0, yaw: 0, pitch: 0 }, touchesK = new Set(); let avant;
function entre() { if (!avant) avant = [cam.position.clone(), orb.target.clone()]; orb.enabled = false; Object.assign(pied, { x: 0, z: E.salle.tf === 'tour' ? E.salle.p / 2 - E.salle.tp : E.salle.p / 2 - 1, yaw: 0, pitch: .05 }); }
function sort() { touchesK.clear(); if (avant) { cam.position.copy(avant[0]); orb.target.copy(avant[1]); avant = null; } orb.enabled = true; }
function devant(id) {
  const c = new THREE.Vector3(), d = new THREE.Vector3(); let n = 0;
  monde.traverse(o => { const u = o.userData; if (u.type === 'prise' && item(u.id)?.bloc === id) { c.add(o.getWorldPosition(v3)); const m = mur(racine(u.id)); if (m) d.add(v3.set(Math.sin(m.ry * Math.PI / 180), 0, Math.cos(m.ry * Math.PI / 180))); n++; } });
  if (!n) return aide('Ce bloc n\'a pas encore de prise.');
  aide(); c.divideScalar(n); d.normalize(); const s = E.salle;
  pied.x = pince(c.x + d.x * 5.2, .4 - s.l / 2, s.l / 2 - .4); pied.z = pince(c.z + d.z * 5.2, .4 - s.p / 2, s.p / 2 - .4);
  pied.yaw = Math.atan2(pied.x - c.x, pied.z - c.z); pied.pitch = Math.atan2(c.y - 1.6, Math.hypot(pied.x - c.x, pied.z - c.z)); aRendre = true;
}
const CLES = { ArrowUp: 'av', KeyW: 'av', ArrowDown: 'ar', KeyS: 'ar', ArrowLeft: 'ga', KeyA: 'ga', ArrowRight: 'dr', KeyD: 'dr' };
$('pave').querySelectorAll('button').forEach(b => { b.onpointerdown = e => { b.setPointerCapture(e.pointerId); touchesK.add(b.dataset.k); }; b.onpointerup = b.onpointercancel = () => touchesK.delete(b.dataset.k); b.oncontextmenu = e => e.preventDefault(); });
addEventListener('keydown', e => {
  if (e.target.matches('input,select,textarea') && e.target.type !== 'range' || $('sauve').open) return;
  const k = e.key.toLowerCase();
  if ((e.ctrlKey || e.metaKey) && (k === 'z' || k === 'y')) { e.preventDefault(); return k === 'y' || e.shiftKey ? voyage(futur, passe) : voyage(passe, futur); }
  if (e.ctrlKey || e.metaKey) return;
  if (mode === 'visite') { if (CLES[e.code]) { e.preventDefault(); touchesK.add(CLES[e.code]); } return; }
  if (k === 'r') tourne(e.shiftKey ? -15 : 15); else if (k === 'delete' || k === 'backspace') supprime(); else if (k === 'escape') { arme = null; fantome(null); sel = null; sale = true; dessine(); }
});
addEventListener('keyup', e => touchesK.delete(CLES[e.code])); addEventListener('blur', () => touchesK.clear());
function marche(dt) {
  const f = touchesK.has('av') - touchesK.has('ar'), l = touchesK.has('dr') - touchesK.has('ga'), s = E.salle;
  if (f || l) { const c = Math.cos(pied.yaw), n = Math.sin(pied.yaw), k = 2.6 * dt; pied.x = pince(pied.x + (l * c - f * n) * k, .4 - s.l / 2, s.l / 2 - .4); pied.z = pince(pied.z + (-l * n - f * c) * k, .4 - s.p / 2, s.p / 2 - .4); aRendre = true; }
  cam.position.set(pied.x, 1.6 + niveau(s, pied.x, pied.z), pied.z); cam.rotation.set(pied.pitch, pied.yaw, 0, 'YXZ');
}

// ---------- Sauvegarde
const S = $('sauve'), dit = t => { $('retour').textContent = t; };
$('ouvrirSauve').onclick = () => { $('code').value = fige(); dit(''); S.showModal(); }; $('fermer').onclick = () => S.close();
$('copier').onclick = async () => { $('code').value = fige(); try { await navigator.clipboard.writeText($('code').value); dit('Code copié.'); } catch { $('code').select(); dit('La copie est bloquée ici : le code est sélectionné, copie-le à la main.'); } };
$('charger').onclick = () => { const e = lit($('code').value); if (!e) return dit('Ce code n\'est pas lisible. Vérifie qu\'il est entier.'); remplace(e); S.close(); };
$('neuve').onclick = () => { remplace(vide()); change('salle'); S.close(); }; document.querySelectorAll('[data-salle]').forEach(b => { b.onclick = () => { remplace(SALLES[b.dataset.salle]()); if (mode === 'visite') change('ouverture'); S.close(); }; });

// ---------- Démarrage
let t0 = 0;
function boucle(t) {
  const dt = Math.min(.05, (t - t0) / 1000); t0 = t;
  if (mode === 'visite') marche(dt); else { const c = cam.position, s = E.salle; orb.maxPolarAngle = Math.abs(c.x) < s.l / 2 && Math.abs(c.z) < s.p / 2 ? 1.6 : 1.36; orb.update(); if (c.y < .25) c.y = .25; }
  if (sale) { sale = false; ombre = null; construit(); aRendre = true; }
  if (aRendre) { aRendre = false; masque(); R.render(scene, cam); }
}
function demarre(donnees) {
  let s = donnees?.salle; try { s ||= localStorage.getItem(CLE); } catch { /* pas de stockage */ }
  E = (s && lit(s)) || SALLES.buttes(); present = fige();
  if (['salle', 'ouverture'].includes(donnees?.mode)) mode = donnees.mode;
  taille.observe(vue); const w = vue.clientWidth, h = vue.clientHeight; R.setSize(w, h); cam.aspect = w / h; recadre();
  dessine(); boutons(); $('attente').remove(); R.setAnimationLoop(boucle);
  document.fonts?.load('800 40px "Barlow Semi Condensed"').then(() => { oublieEtiquettes(); sale = true; }).catch(() => {});
}
const chaud = window.claude?.hot;
chaud?.snapshot?.(() => ({ salle: present, mode }));
if (chaud?.ready) chaud.ready(demarre); else demarre(chaud?.data);
