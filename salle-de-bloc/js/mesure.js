// Distances entre prises et grimpeur posé sur les prises. Repères indicatifs, pas une vérité biomécanique.
import * as THREE from 'three';
const v = () => new THREE.Vector3(), HAUT = new THREE.Vector3(0, 1, 0);

export const REPERES = { confort: .5, long: .72 }; // en fraction de la taille du grimpeur, de main à main
export function juge(d, taille) { const r = d / (taille / 100); return r <= REPERES.confort ? { n: 'confortable', c: '#1f9d55' } : r <= REPERES.long ? { n: 'long', c: '#d97a00' } : { n: 'très long ou jeté', c: '#c8202f' }; }
export const cm = d => Math.round(d * 100) + ' cm';

export const MEMBRES = { MG: 'Main gauche', MD: 'Main droite', PG: 'Pied gauche', PD: 'Pied droit' };
// Où sont les mains et les pieds après l'étape k ; en position de départ une main seule est rejointe par l'autre.
export function position(seq, k) { const p = {}; seq.slice(0, k + 1).forEach(e => { p[e.m] = e.i; }); return p; }

// Trouve épaules et bassin qui respectent la longueur des membres.
export function pose(points, normale, taille) {
  const T = taille / 100, bras = .44 * T, jambe = .5 * T, tronc = .29 * T, n = normale.clone().normalize(), dr = v().crossVectors(HAUT, n);
  if (dr.length() < .1) dr.set(1, 0, 0); dr.normalize();
  const mg = points.MG || points.MD, md = points.MD || points.MG; if (!mg) return null;
  const mains = v().addVectors(mg, md).multiplyScalar(.5), S = mains.clone().addScaledVector(HAUT, -.55 * bras).addScaledVector(n, .3), P = S.clone().addScaledVector(HAUT, -tronc);
  const ep = s => S.clone().addScaledVector(dr, s * .11 * T), ha = s => P.clone().addScaledVector(dr, s * .055 * T), t = v();
  const tire = (B, a, c, L) => { t.subVectors(c, a); const d = t.length(); if (d > L) B.addScaledVector(t, (1 - L / d) * .5); };
  for (let i = 0; i < 140; i++) {
    if (i < 60) { S.y -= .003; P.y -= .003; } // le poids tire vers le bas, puis on laisse les longueurs s'équilibrer
    tire(S, ep(-1), mg, bras * .97); tire(S, ep(1), md, bras * .97);
    if (points.PG) tire(P, ha(-1), points.PG, jambe * .97); if (points.PD) tire(P, ha(1), points.PD, jambe * .97);
    t.subVectors(P, S); const d = t.length() || 1, k = (d - tronc) / d * .5; S.addScaledVector(t, k); P.addScaledVector(t, -k);
    for (const Q of [S, P]) { const e = t.subVectors(Q, mains).dot(n); if (e < .2) Q.addScaledVector(n, .2 - e); }
    if (P.y < .3) P.y = .3;
  }
  const membre = (nom, a, b, L, plie) => { const d = a.distanceTo(b), ax = v().subVectors(b, a).normalize(), o = plie.clone().addScaledVector(ax, -plie.dot(ax)).normalize(), h = Math.sqrt(Math.max(0, L * L / 4 - d * d / 4)); return { nom, a, b, coude: v().addVectors(a, b).multiplyScalar(.5).addScaledVector(o, h), manque: Math.max(0, d - L * 1.02) }; };
  const pl = (x, h, s) => v().addScaledVector(n, x).addScaledVector(HAUT, h).addScaledVector(dr, s), libre = s => { const f = ha(s).addScaledVector(HAUT, -jambe * .96); f.y = Math.max(.03, f.y); return f; };
  return { S, P, dr, n, T, membres: [membre('MG', ep(-1), mg, bras, pl(.6, -.6, -.5)), membre('MD', ep(1), md, bras, pl(.6, -.6, .5)), membre('PG', ha(-1), points.PG || libre(-1), jambe, pl(.8, .2, -.6)), membre('PD', ha(1), points.PD || libre(1), jambe, pl(.8, .2, .6))] };
}

// Ce qui bloque dans une position : quels appuis suffirait-il de changer, et de combien c'est trop court.
export function verdict(points, normale, taille) {
  const p = pose(points, normale, taille); if (!p) return null; const somme = q => q.membres.reduce((s, m) => s + (m.manque > .01 ? m.manque : 0), 0), total = somme(p);
  p.total = total; p.causes = []; p.groupe = ['PG', 'PD'].some((k, j) => points[k] && (points[k].y > p.P.y + .06 * p.T || points[k].distanceTo(p.membres[2 + j].a) < .17 * p.T));
  if (total) { p.causes = ['PG', 'PD', 'MG', 'MD'].filter(k => { if (!points[k]) return false; const r = { ...points }; delete r[k]; const q = pose(r, normale, taille); return q && somme(q) < .01; }); if (p.causes.length) p.membres.forEach(m => { m.manque = m.nom === p.causes[0] ? total : 0; }); }
  return p;
}

const cylG = new THREE.CylinderGeometry(1, 1, 1, 14), bouleG = new THREE.SphereGeometry(1, 18, 14);
const mt = c => new THREE.MeshStandardMaterial({ color: c, roughness: .8 }), M = { peau: mt('#c98f6b'), haut: mt('#22a6c7'), bas: mt('#39435f'), rouge: mt('#e0242f'), chaus: mt('#d92b3a'), chev: mt('#3a2a20') };
export function dessineGrimpeur(p) {
  const G = new THREE.Group(), T = p.T, q = new THREE.Quaternion();
  const boule = (a, r, m) => { const o = new THREE.Mesh(bouleG, m); o.position.copy(a); o.scale.setScalar(r); o.castShadow = true; G.add(o); return o; };
  const os = (a, b, r, m) => { const d = v().subVectors(b, a), o = new THREE.Mesh(cylG, m), L = d.length(); o.position.addVectors(a, b).multiplyScalar(.5); o.scale.set(r, L, r); o.quaternion.copy(q.setFromUnitVectors(HAUT, d.divideScalar(L || 1))); o.castShadow = true; G.add(o); };
  for (const m of p.membres) {
    const bras = m.nom[0] === 'M', mat = m.manque > .01 ? M.rouge : bras ? M.peau : M.bas, r = (bras ? .024 : .038) * T;
    os(m.a, m.coude, r, mat); os(m.coude, m.b, r * .85, mat); boule(m.coude, r, mat); boule(m.a, r * 1.15, bras ? M.haut : M.bas); boule(m.b, r * 1.25, bras ? mat : M.chaus);
  }
  os(p.S, p.P, .075 * T, M.haut); boule(p.S, .08 * T, M.haut).scale.x *= 1.25; boule(p.P, .078 * T, M.bas);
  const axe = v().subVectors(p.S, p.P).normalize(), tete = p.S.clone().addScaledVector(axe, .155 * T); os(p.S, tete, .03 * T, M.peau); boule(tete, .06 * T, M.peau); boule(tete.clone().addScaledVector(p.n, .012 * T).addScaledVector(axe, .012 * T), .062 * T, M.chev);
  return G;
}
