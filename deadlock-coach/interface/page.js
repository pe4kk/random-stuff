const $ = id => document.getElementById(id);
// Tout passe par textContent : aucun texte venu d'Internet n'est interprété comme du HTML.
function el(nom, classe, ...enfants) {
  const e = document.createElement(nom);
  if (classe) e.className = classe;
  // En français, « ! » ou « : » ne passe jamais seul à la ligne.
  e.append(...enfants.filter(x => x != null).map(x => typeof x === "string" ? x.replace(/ ([:!?;»%])/g, "\u00a0$1").replace(/« /g, "«\u00a0") : x));
  return e;
}
// Une image qui ne charge pas disparaît : le texte à côté suffit toujours.
function image(adresse, taille, classe, alt = "") {
  if (!adresse) return null;
  const i = el("img", classe);
  Object.assign(i, {alt, width: taille, height: taille, loading: "lazy", referrerPolicy: "no-referrer", src: adresse});
  i.onerror = () => i.remove();
  return i;
}
function bouton(classe, action, ...contenu) {
  const b = el("button", classe, ...contenu);
  b.type = "button"; b.onclick = action;
  return b;
}
const portrait = (heros, taille = 28) => image(etat.images?.heros?.[heros], taille, "portrait");
const nombre = n => Math.round(n).toLocaleString("fr-FR");
const pluriel = (n, mot) => `${n} ${mot}${n > 1 ? "s" : ""}`;
const horloge = s => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, "0")}`;
const jour = p => new Date(p.date * 1000).toLocaleString("fr-FR", {weekday: "long", hour: "2-digit", minute: "2-digit"});

// Les mots du jeu, expliqués au survol, au toucher et au clavier.
const LEXIQUE = {
  Walker: "La deuxième structure d'une lane, une grosse machine qui marche sur place", Guardian: "La première structure d'une lane",
  Shrine: "Les deux structures qui protègent le Patron, dans la base", Patron: "La structure finale : la détruire gagne la partie",
  Rejuvenator: "Le bonus d'équipe laissé par le Mid Boss", Urn: "L'urne : un objet à livrer pour gagner des souls en équipe",
  "Secret Shop": "Les deux boutiques cachées dans la jungle", "Mid Boss": "Le grand monstre au centre de la carte",
};
function riche(texte) {
  const morceaux = texte.split(new RegExp(`\\b((?:${Object.keys(LEXIQUE).join("|")})s?)\\b`)), vus = new Set();
  return morceaux.map((m, i) => {
    if (i % 2 === 0) return m;
    if (vus.has(m)) return m;
    vus.add(m);
    const a = el("abbr", "", m), sens = LEXIQUE[m] ?? LEXIQUE[m.slice(0, -1)];
    a.dataset.sens = sens; a.tabIndex = 0; a.setAttribute("aria-label", `${m} : ${sens}`); return a;
  });
}

const fois = n => `${n} fois`;
const AXES = {
  structures: {but: o => `Frappe les structures plus que tes coéquipiers dans ${o.cible} parties sur 5`,
    conseil: "Après un kill ou un combat gagné, tape un Walker ou un Guardian avant de repartir farmer.",
    avant: o => `D'habitude : ${o.habitude} sur 5.`, total: t => `${t} sur 5`},
  isolee: {but: o => `Meurs seul en zone ennemie ${fois(o.cible)} au maximum en 5 parties`,
    conseil: "Avant de passer la moitié de la carte, demande-toi qui peut venir t'aider. Personne ? Attends."},
  inferiorite: {but: o => `Meurs en infériorité ${fois(o.cible)} au maximum en 5 parties`,
    conseil: "Compte les ennemis visibles avant de te battre. S'il en manque, attends ton équipe."},
  enchainee: {but: o => `Meurs à peine revenu ${fois(o.cible)} au maximum en 5 parties`,
    conseil: "En revenant en jeu, rejoins d'abord un allié au lieu de repartir au combat."},
};
for (const a of Object.values(AXES)) {
  a.avant ??= o => `D'habitude : environ ${o.habitude}.`;
  a.total ??= t => fois(t);
}
const MESURES = {
  structures: "Dégâts aux structures", degats: "Dégâts aux héros", morts: "Morts",
  isolee: "Morts seul en zone ennemie", inferiorite: "Morts en infériorité", enchainee: "Morts à peine revenu",
  participation: "Participation aux kills", souls20: "Souls à 20 min",
  souls9: "Souls à 9 min, sur ta lane", sbires9: "Sbires tués à 9 min, sur ta lane", morts9: "Morts avant 9 min",
};
const EN_LANE = ["souls9", "sbires9", "morts9"];  // comparées aux adversaires de la lane
const face = k => EN_LANE.includes(k) ? "tes adversaires" : "tes coéquipiers";
const PAR_THEME = {
  lane: EN_LANE, macro: ["structures", "souls20", "isolee", "enchainee"], combat: ["degats", "participation", "inferiorite"],
};
const valeur = (k, v) => k === "participation" ? `${Math.round(v)} %` : v >= 100 ? nombre(v)
  : v.toLocaleString("fr-FR", {maximumFractionDigits: 1});

let etat = {onglets: []}, ouvert = "parties", retour = null;
const contexte = (heros, icones) => ({terrain: etat.terrain, portraits: etat.images?.heros, heros, icones});
const monHeros = () => etat.parties?.[0]?.heros ?? etat.attendus?.[0];

// ---------------------------------------------------------------- petits éléments

// Deux barres comparées : toi, puis la référence.
function comparaison(k, [moi, ref], nom = MESURES[k], qui = face(k)) {
  const max = Math.max(moi, ref) || 1;
  const barre = (v, classe, mot) => {
    const i = el("i", classe); i.style.width = `${Math.max(1, 100 * v / max)}%`;
    return el("div", "barre", el("span", "", mot), el("span", "piste", i), el("b", "", valeur(k, v)));
  };
  return el("div", "comparaison", nom ? el("h4", "", nom) : null, barre(moi, "toi", "Toi"), barre(ref, "eux", qui.replace("tes ", "").replace(/^./, c => c.toUpperCase())));
}
function plier(id, titre, ...contenu) {
  const d = el("details", "pli", el("summary", "", titre), ...contenu);
  d.dataset.id = id;
  return d;
}
// Mène au conseil exact, le montre, et permet de revenir où on était.
function versConseil(onglet, titre, texte = titre) {
  const b = bouton("lien", () => {
    const freres = [...document.querySelectorAll("[data-vers]")].filter(x => x.dataset.vers === titre);
    if (onglet !== ouvert) retour = {ouvert, y: scrollY, titre, rang: freres.indexOf(b)};
    aller(onglet);
    const c = [...document.querySelectorAll("#conseils [data-titre]")].find(c => c.dataset.titre === titre);
    if (c) {
      c.open = true;
      c.classList.add("montre"); c.scrollIntoView({block: "start", behavior: "instant"});
      (c.querySelector("summary") ?? c).focus({preventScroll: true});
      setTimeout(() => c.classList.remove("montre"), 2500);
    }
  }, texte);
  b.dataset.vers = titre;
  return b;
}
function trouver(conseil) {
  return etat.onglets.find(o => o.nom === conseil?.onglet)?.regles.find(r => r.titre === conseil.titre);
}

// ---------------------------------------------------------------- objectif

function objectif(d, reduit = false) {
  const o = d.objectif, bloc = [];
  if (d.dernier && !reduit) bloc.push(el("p", d.dernier.reussi ? "resultat bien" : "resultat mal",
    `Objectif précédent ${d.dernier.reussi ? "réussi" : "raté"} : ${AXES[d.dernier.axe].total(d.dernier.total)}, pour ${AXES[d.dernier.axe].total(d.dernier.cible)} visé.`));
  if (!o) {
    return [...bloc, el("p", "sur", "Ton objectif"), el("p", "but", d.nombre >= 3 ? "Rien de net à corriger, continue comme ça" : "Il arrive après 3 parties analysées"),
      el("p", "", d.nombre >= 3 ? "Je surveille tes prochaines parties et je te préviens si un point faible apparaît."
        : "Je choisirai le point qui te fait perdre le plus de parties.")];
  }
  const a = AXES[o.axe], jouees = d.suivi.cases.filter(Boolean).length, suivi = el("ol", "suivi");
  for (let i = 0; i < 5; i++) {
    const c = d.suivi.cases[i];
    const e = el("li", c ? (c.ok ? "ok" : "rate") : "", c ? (o.axe === "structures" ? (c.ok ? "✓" : "✗") : String(c.valeur)) : String(i + 1));
    e.setAttribute("aria-label", c ? `Partie ${i + 1} : ${c.ok ? "réussi" : "raté"}` : `Partie ${i + 1} à jouer`);
    suivi.append(e);
  }
  const but = el("p", "but", a.but(o));
  if (reduit) return [el("p", "sur", "Ton objectif du moment"), but];
  return [...bloc, el("p", "sur", "Ton objectif"), but, el("p", "", `${a.conseil} ${a.avant(o)}`), MESURES[o.axe] && lienPour(o.axe, monHeros()) ? el("p", "", "Comment faire : ", lienPour(o.axe, monHeros())) : null,
    el("div", "avancee", suivi, el("span", "", jouees ? `${jouees} partie${jouees > 1 ? "s" : ""} sur 5` : "Tes 5 prochaines parties"))];
}

// ---------------------------------------------------------------- morts

const tourner = (p, v) => p.sud === false ? 1 - v : v;  // ta base est toujours dessinée en bas
const camp = p => p.sud === false ? 1 : 0;  // l'équipe 0 a sa base en bas de la carte
// Les morts sur la vraie carte : le portrait de qui t'a tué, numéroté.
function carteDesMorts(p, choisie, choisir) {
  const vues = p.morts.map((m, i) => ({m, i, x: m.carte && tourner(p, m.carte[0]), y: m.carte && tourner(p, m.carte[1])})).filter(v => v.m.carte);
  const vraies = vues.map(v => [v.x, v.y]);
  if (!vues.length) return null;
  const m = p.morts[choisie], zoom = m?.carte && m.autour?.length;
  if (zoom) {
    const largeur = 0.3;
    const cx = Math.min(1.02 - largeur / 2, Math.max(largeur / 2 - .02, m.carte[0])), cy = Math.min(1.02 - largeur / 2, Math.max(largeur / 2 - .02, m.carte[1]));
    const s = scene({vue: [cx, cy, largeur], hauteur: 360, legende: `Ta mort à ${m.temps}, avec les joueurs autour`,
      pions: [...m.autour.map(([h, allie, x, y]) => [allie ? "allie" : "ennemi", x, y, h, .8]), ["toi", ...m.carte, p.heros, .9]]}, {...contexte(p.heros), equipe: camp(p)});
    return el("figure", "carte", s, el("figcaption", "", el("span", "", `${m.temps} : le moment de ta mort`), bouton("lien", () => choisir(null), "Voir toutes tes morts")));
  }
  for (let i = 0; i < 12; i++) {  // les épingles ne se cachent ni entre elles, ni le nom des bases
    ecarter(vues, .098);
    for (const v of vues) if (Math.abs(v.x - (v.y > .5 ? .4405 : .5595)) < .15) v.y = Math.min(.875, Math.max(.125, v.y));
  }
  const s = scene({vue: [.5, .5, 1], hauteur: 360, legende: "Carte de tes morts, numérotées dans l'ordre",
    textes: [[.4405, .965, "TA BASE", "allie"], [.5595, .055, "LEUR BASE", "ennemi"]].map(([x, y, ...t]) => [tourner(p, x), tourner(p, y) + (p.sud === false ? -.02 : 0), ...t])},
  {...contexte(p.heros), equipe: camp(p)});
  for (const [k, v] of vues.entries()) {
    const X = v.x * L, Y = v.y * L, [vx, vy] = vraies[k];
    const g = trait("g", {class: "epingle"}, trait("title", {}, `${v.i + 1}. ${v.m.temps}, tué par ${v.m.tueur}`));
    if (Math.hypot(v.x - vx, v.y - vy) > .02) g.append(trait("line", {x1: X, y1: Y, x2: vx * L, y2: vy * L, stroke: "#fff", "stroke-width": 1.5}), trait("circle", {cx: vx * L, cy: vy * L, r: 3, fill: "#fff"}));
    g.append(trait("rect", {x: X - 15, y: Y - 15, width: 30, height: 30, rx: 5, fill: "#4a6067", stroke: COULEURS.ennemi, "stroke-width": 2.5}));
    const i = vignetteSvg(etat.images?.heros?.[v.m.tueur], X, Y, 27); if (i) g.append(i);
    g.append(trait("circle", {cx: X + 13, cy: Y - 13, r: 8, fill: COULEURS.toi}), texteSvg(v.i + 1, X + 13, Y - 9, {class: "t nuit"}));
    g.addEventListener("click", () => choisir(v.i));
    s.append(g);
  }
  return el("figure", "carte", s, el("figcaption", "", el("span", "", "Choisis une mort pour voir qui était autour de toi.")));
}
// La cause qui revient dans une partie, et le conseil le plus donné pour elle.
function revient(liste) {
  const de = k => liste.filter(m => m.points.length && cause(m.points[0]) === k);
  const k = [...new Set(liste.flatMap(m => m.points.slice(0, 1).map(cause)))].filter(k => COMPTEUR[k]).sort((a, b) => de(b).length - de(a).length)[0];
  if (!k || de(k).length < 2) return null;
  const donnes = de(k).map(m => m.conseil).filter(Boolean), fois = c => donnes.filter(x => x.titre === c.titre).length;
  return {n: de(k).length, mot: COMPTEUR[k], conseil: donnes.sort((a, b) => fois(b) - fois(a))[0]};
}
function constat(m) {
  if (m.points.length) return el("span", "constat mal", m.points[0].titre);
  if (m.tot) return el("span", "constat", "Début de lane : non compté");
  return el("span", "constat", "Pas d'erreur évidente");
}
function morts(p) {
  if (!p.morts.length) return el("p", "vide", "Aucune mort dans cette partie. Rien à redire !");
  const place = el("div", "place"), liste = el("ol", "morts");
  const montrer = choisie => {
    place.replaceChildren(...[carteDesMorts(p, choisie, montrer)].filter(Boolean));
    [...liste.children].forEach((e, i) => { e.classList.toggle("choisie", i === choisie); e.querySelector(".ouvre").setAttribute("aria-expanded", i === choisie); });
  };
  p.morts.forEach((m, i) => {
    const plus = el("div", "plus", ...m.points.map(q => el("p", "", el("b", "", `${q.titre}. `), q.texte)),
      m.allies == null ? null : el("p", "note", `${m.allies ? pluriel(m.allies, "allié") : "Aucun allié"} et ${pluriel(m.ennemis, "ennemi")} à moins de 35 m.`),
      m.conseil ? el("p", "", "Le conseil : ", versConseil(m.conseil.onglet, m.conseil.titre)) : null);
    liste.append(el("li", "", bouton("ouvre", () => montrer(liste.children[i].classList.contains("choisie") ? null : i),
      el("span", "numero", String(i + 1)), portrait(m.tueur, 40), el("span", "", el("b", "", `${m.temps}, ${m.tueur}`), el("small", "", m.lieu ?? "")), constat(m)), plus));
  });
  montrer(null);
  const r = p.comptee && revient(p.morts);
  return el("div", "", r ? el("p", "revient", el("b", "", `${r.n} morts sur ${p.morts.length} ${r.mot}. `), ...(r.conseil ? ["Le conseil : ", versConseil(r.conseil.onglet, r.conseil.titre)] : [])) : null, el("div", "deux", place, liste));
}

// ---------------------------------------------------------------- graphiques

const enSecondes = t => t.split(":").reduce((n, x) => 60 * n + Number(x), 0);
// Tes souls contre la moyenne de tes coéquipiers, avec tes morts.
function courbe(p) {
  if ((p.courbe?.length ?? 0) < 4) return null;
  const W = innerWidth < 700 ? 400 : 760, HT = p.morts.length ? 280 : 250, g = 38, d = 96, h = 16, b = p.morts.length ? 56 : 26, fin = p.courbe.at(-1)[0], max = Math.max(...p.courbe.flatMap(c => [c[1], c[2]])) * 1.05;
  const X = t => g + (W - g - d) * t / fin, Y = v => h + (HT - h - b) * (1 - v / max);
  const s = trait("svg", {viewBox: `0 0 ${W} ${HT}`, class: "courbe", role: "img", "aria-label": `Tes souls : ${nombre(p.courbe.at(-1)[1])} à la fin, contre ${nombre(p.courbe.at(-1)[2])} en moyenne pour tes coéquipiers`});
  const pas = [5000, 10000, 20000].find(x => max / x < 6) ?? 40000;
  for (let v = 0; v < max; v += pas) s.append(trait("line", {x1: g, x2: W - d, y1: Y(v), y2: Y(v), class: "grille"}), texteSvg(v ? `${v / 1000}k` : "0", g - 8, Y(v) + 4, {"text-anchor": "end", class: "axe"}));
  for (let t = 0; t <= fin; t += W < 500 ? 1200 : 600) s.append(texteSvg(`${t / 60} min`, X(t), HT - 6, {class: "axe"}));
  const pts = [[0, 0, 0], ...p.courbe];
  for (const [i, c] of [[2, COULEURS.allie], [1, COULEURS.toi]]) s.append(trait("polyline", {points: pts.map(q => `${X(q[0])},${Y(q[i])}`).join(" "), fill: "none", stroke: c, "stroke-width": 2, "stroke-linejoin": "round"}));
  const a = t => { const i = Math.max(1, pts.findIndex(q => q[0] >= t)), [u, v] = [pts[i - 1], pts[i]], f = (t - u[0]) / (v[0] - u[0]); return [1, 2].map(k => u[k] + f * (v[k] - u[k])); };
  // Un point sur ta courbe à chaque mort, et son numéro en bas : le chiffre ne fausse pas la lecture.
  let place = -99;
  p.morts.forEach((m, i) => {
    const t = Math.min(m.seconde, fin), x = X(t), y = Y(a(t)[0]), bas = HT - 32;
    place = Math.max(x, place + 19);
    s.append(trait("polyline", {points: `${x},${y} ${x},${bas - 16} ${place},${bas - 9}`, fill: "none", stroke: COULEURS.mal, "stroke-width": 1, opacity: .55}),
      trait("circle", {cx: x, cy: y, r: 4.5, fill: COULEURS.mal, stroke: "#10171a", "stroke-width": 1.5}),
      trait("circle", {cx: place, cy: bas, r: 8.5, fill: "#10171a", stroke: COULEURS.mal, "stroke-width": 2}), texteSvg(i + 1, place, bas + 4, {class: "axe fort"}));
  });
  const [moi, eux] = p.courbe.at(-1).slice(1), ecart = Math.abs(Y(moi) - Y(eux)) < 34 ? 17 - Math.abs(Y(moi) - Y(eux)) / 2 : 0, haut = moi >= eux ? -1 : 1;
  for (const [mot, v, c, k] of [["Toi", moi, COULEURS.toi, haut], ["Coéquipiers", eux, COULEURS.allie, -haut]]) {
    const y = Y(v) + k * ecart;
    s.append(trait("circle", {cx: X(fin), cy: Y(v), r: 4.5, fill: c}), texteSvg(mot, X(fin) + 12, y, {"text-anchor": "start", class: "axe fort"}), texteSvg(nombre(v), X(fin) + 12, y + 15, {"text-anchor": "start", class: "axe"}));
  }
  const trace = trait("line", {y1: h, y2: HT - b, class: "repere", visibility: "hidden"}), bulle = el("div", "bulle"); bulle.hidden = true;
  s.append(trace);
  const boite = el("div", "graphique", s, bulle);
  s.addEventListener("pointermove", e => {
    const r = s.getBoundingClientRect(), t = Math.min(fin, Math.max(0, ((e.clientX - r.left) / r.width * W - g) / (W - g - d) * fin)), [u, v] = a(t);
    trace.setAttribute("x1", X(t)); trace.setAttribute("x2", X(t)); trace.setAttribute("visibility", "visible");
    bulle.hidden = false; bulle.textContent = `${horloge(t)} : toi ${nombre(u)}, coéquipiers ${nombre(v)}`;
    bulle.style.left = `${Math.min(76, Math.max(12, 100 * X(t) / W))}%`;
  });
  s.addEventListener("pointerleave", () => { bulle.hidden = true; trace.setAttribute("visibility", "hidden"); });
  return el("section", "tuile large", el("h3", "", "Tes souls pendant la partie"), p.morts.length ? el("p", "note", "Les numéros sont tes morts.") : null, boite);
}
// L'avance de souls de ton équipe : au-dessus de zéro vous menez, en dessous vous êtes menés.
function avance(p) {
  if ((p.avances?.length ?? 0) < 4 || !p.tournant) return null;
  const W = innerWidth < 700 ? 330 : 440, HT = innerWidth < 700 ? 190 : 285, g = 44, h = 12, b = 24, pts = [[0, 0], ...p.avances], fin = pts.at(-1)[0];
  const haut = Math.max(1000, ...pts.map(q => q[1])) * 1.12, bas = Math.min(-1000, ...pts.map(q => q[1])) * 1.12;
  const X = t => g + (W - g - 12) * t / fin, Y = v => h + (HT - h - b) * (haut - v) / (haut - bas), k = v => `${v > 0 ? "+" : "−"}${nombre(Math.abs(v) / 1000)}k`;
  const [a, z] = [p.tournant.debut, p.tournant.fin].map(enSecondes), [min, max] = [Math.min(...pts.map(q => q[1])), Math.max(...pts.map(q => q[1]))];
  const s = trait("svg", {viewBox: `0 0 ${W} ${HT}`, class: "courbe", role: "img", "aria-label": `Avance de souls de ton équipe : au mieux ${nombre(max)}, à la fin ${nombre(pts.at(-1)[1])}`},
    trait("rect", {x: X(a), y: h, width: X(z) - X(a), height: HT - h - b, fill: COULEURS.mal, opacity: .2}),
    trait("line", {x1: g, x2: W - 12, y1: Y(0), y2: Y(0), class: "repere"}), texteSvg("0", g - 8, Y(0) + 4, {"text-anchor": "end", class: "axe"}));
  for (const v of [min, max]) if (Math.abs(v) >= 1000 && Math.abs(Y(v) - Y(0)) > 14) s.append(texteSvg(k(v), g - 8, Y(v) + 4, {"text-anchor": "end", class: "axe"}));
  for (let t = 600; t <= fin; t += 600) s.append(texteSvg(`${t / 60} min`, X(t), HT - 6, {class: "axe"}));
  s.append(trait("polyline", {points: pts.map(q => `${X(q[0])},${Y(q[1])}`).join(" "), fill: "none", stroke: "#f0eadc", "stroke-width": 2, "stroke-linejoin": "round"}));
  for (const [t, v] of [[a, p.tournant.avant], [z, p.tournant.apres]]) s.append(trait("circle", {cx: X(t), cy: Y(v), r: 5, fill: v >= 0 ? COULEURS.bien : COULEURS.mal, stroke: "#192225", "stroke-width": 2}));
  return el("div", "graphique", s);
}
const SOURCES = {sbires: ["Sbires", "sbire"], jungle: ["Jungle", "monstre"], caisses: ["Caisses", "caisse"], kills: ["Kills", "crane"], structures: ["Structures", "walker"]};
JEU.crane = "shop/images/minimap/boss_marker_neutral";
function origine(p) {
  const s = Object.entries(p.souls ?? {}).filter(([, v]) => v[0] || v[1]);
  if (!s.length) return null;
  const pire = s.filter(([, v]) => v[1] - v[0] >= 1000 && v[0] < .9 * v[1]).sort((a, b) => (a[1][0] - a[1][1]) - (b[1][0] - b[1][1]))[0];
  const max = Math.max(...s.flatMap(([, v]) => v));
  return el("section", "tuile", el("h3", "", "D'où viennent tes souls"),
    el("p", "note", pire ? `Le plus gros manque : ${SOURCES[pire[0]][0].toLowerCase()}, ${nombre(pire[1][1] - pire[1][0])} souls de moins que tes coéquipiers.` : "Aucun gros manque face à tes coéquipiers."),
    el("div", "origines", ...s.map(([k, [moi, eux]]) => {
      const i = el("i", "toi"), r = el("em", ""); i.style.width = `${100 * moi / max}%`; r.style.left = `${100 * eux / max}%`;
      const e = el("div", "", k === "caisses" ? icone("caisse", {}) : image(imageDuJeu(SOURCES[k][1]), 24, ""), el("span", "", SOURCES[k][0]), el("span", "piste", i, r), el("b", "", nombre(moi)));
      e.title = `${SOURCES[k][0]} : ${nombre(moi)} pour toi, ${nombre(eux)} en moyenne pour tes coéquipiers`;
      return e;
    })), el("p", "note legende", el("em", ""), "moyenne de tes coéquipiers"));
}
const GENRES_DEGATS = {competences: "Compétences", armes: "Armes", melee: "Mêlée"};
function degats(p) {
  const d = p.degats_subis;
  if (!d) return null;
  const total = Object.values(d.genres).reduce((a, b) => a + b), part = k => Math.round(100 * d.genres[k] / total);
  const quoi = part("competences") >= 60 ? "Surtout des compétences : regarde les objets qui en réduisent les dégâts."
    : part("armes") >= 60 ? "Surtout des armes : regarde les objets de résistance aux balles, comme Metal Skin." : "Armes et compétences à la fois : aucune protection ne suffit seule.";
  return el("section", "tuile", el("h3", "", "Ce qui t'a fait mal"), el("p", "note", quoi),
    el("div", "parts", ...Object.keys(GENRES_DEGATS).map(k => { const i = el("i", k); i.style.flexGrow = d.genres[k]; i.title = `${GENRES_DEGATS[k]} : ${nombre(d.genres[k])}`; return i; })),
    el("p", "legende", ...Object.keys(GENRES_DEGATS).map(k => el("span", "", el("i", k), `${GENRES_DEGATS[k]} ${part(k)} %`))),
    el("div", "sources", ...d.sources.filter(s => s[1]).map(([h, nom, img, n]) => el("div", "", portrait(h, 32), image(img, 32, "case"), el("span", "", el("b", "", nom), el("small", "", h)), el("b", "", nombre(n))))));
}

// ---------------------------------------------------------------- une partie

function recit(p) {
  const t = p.tournant;
  if (!t) return null;
  const s = n => `${n >= 0 ? "+" : "−"}${nombre(Math.abs(n))}`, perdue = t.avant < -10000;
  const faits = [`${pluriel(t.morts_equipe, "mort")} dans ton équipe${t.mes_morts.length ? `, dont toi à ${t.mes_morts.join(" et ")}` : ", mais pas toi"}`];
  const tombes = t.perdus.filter((x, i) => x !== "Patron" || t.perdus.indexOf(x) === i);  // le Patron tombe en deux fois
  if (tombes.length) faits.push(`${pluriel(tombes.length, "structure")} perdue${tombes.length > 1 ? "s" : ""} (${[...new Set(tombes)].map(x => { const n = tombes.filter(y => y === x).length; return x === "Patron" ? "le Patron" : `${n} ${x}${n > 1 ? "s" : ""}`; }).join(", ")})`);
  if (t.mid_boss_adverse) faits.push("le Mid Boss pris par les ennemis");
  return el("section", "tuile tournant", el("h3", "", perdue ? "Votre plus grosse chute" : "Le tournant de la défaite"),
    el("div", "ecart", el("span", "", el("small", "", t.debut), el("b", t.avant >= 0 ? "bien" : "mal", s(t.avant))), el("i", "", "→"), el("span", "", el("small", "", t.fin), el("b", t.apres >= 0 ? "bien" : "mal", s(t.apres)))),
    avance(p), el("p", "note", `Souls de ton équipe moins souls de la leur. En rouge, ${perdue ? "le moment où l'écart s'est le plus creusé : vous étiez déjà derrière" : "le tournant"}.`), el("ul", "", ...faits.map(f => el("li", "", ...riche(f)))));
}
// Le conseil qui répond le mieux à une mesure : celui du héros joué, sinon celui dont c'est le premier sujet.
function lienPour(k, heros) {
  const choix = etat.onglets.filter(o => !o.heros || o.titre === heros).flatMap(o => o.regles.filter(r => r.pour?.includes(k)).map(r =>
    ({o, r, note: (o.heros ? 2 : 0) + (r.pour[0] === k ? 3 : 0) + (PAR_THEME[o.nom]?.includes(k) ? 1 : 0)}))).sort((a, b) => b.note - a.note)[0];
  return choix ? versConseil(choix.o.nom, choix.r.titre) : null;
}
// Ce qui a manqué dans la partie, avec le conseil qui y répond.
function revue(p) {
  if (!p.comptee || !p.revue.length) return null;
  return el("section", "tuile", el("h3", "", "À revoir"), ...p.revue.map(k => {
    const lien = lienPour(k, p.heros), bloc = comparaison(k, p.mesures[k]);
    if (lien) bloc.append(el("p", "", "Le conseil : ", lien));
    return bloc;
  }));
}
function bilan(p) {
  return el("div", "bilan", el("span", p.victoire ? "pastille v" : "pastille d", p.victoire ? "Victoire" : "Défaite"),
    ...[["Kills, morts, assists", p.kda.join(" / ")], ["Durée", p.duree],
      ...["structures", "degats"].filter(k => p.mesures[k]).map(k => [MESURES[k], nombre(p.mesures[k][0]), `coéquipiers : ${nombre(p.mesures[k][1])}`])].map(([n, v, ref]) => el("span", "", el("b", "", v), el("small", "", n), ref ? el("small", "", ref) : null)));
}
function partie(p) {
  return [p.comptee ? null : el("p", "note", "Partie spéciale ou non comptée : elle n'entre pas dans ton profil ni dans ton objectif."),
    p.resume ? el("p", "resume", p.resume) : null,
    el("section", "tuile large", el("h3", "", "Tes morts"), morts(p)),
    ...details(p), courbe(p)].filter(Boolean);
}
// Avec un tournant à raconter, sa courbe occupe toute une colonne ; sinon les tuiles vont par deux.
function details(p) {
  const [a, b, c, d] = [revue(p), recit(p), origine(p), degats(p)];
  if (!a || !b || !c) return [el("div", "tuiles paires", a, b, c, d)];
  d?.classList.add("large");
  return [el("div", "tuiles paires", el("div", "pile", a, c), b), d];
}
function rangee(p) {
  const r = revient(p.morts);
  const mot = !p.comptee ? "Non comptée" : r ? `${r.n} morts ${r.mot}` : p.revue[0] ? `${MESURES[p.revue[0]]} : ${valeur(p.revue[0], p.mesures[p.revue[0]][0])}` : "Rien à signaler";
  const d = el("details", "rangee", el("summary", "", portrait(p.heros, 44), el("span", "", el("b", "", p.heros), el("small", "", jour(p))),
    el("span", p.victoire ? "pastille v" : "pastille d", p.victoire ? "Victoire" : "Défaite"), el("span", "kda", p.kda.join(" / ")), el("span", "temps", p.duree), el("span", "mot", mot)));
  d.dataset.id = p.id;
  d.remplir = () => { if (d.open && d.children.length === 1) d.append(el("div", "dedans", ...partie(p))); };
  d.addEventListener("toggle", d.remplir);
  return d;
}

// ---------------------------------------------------------------- profil

function profil(d) {
  const cles = Object.keys(MESURES).filter(k => d.profil[k]);
  if (!cles.length) return [];
  const ordre = [...cles].sort((a, b) => d.profil[a].z - d.profil[b].z), tuile = (k, titre, classe) => {
    const q = d.profil[k], lien = lienPour(k, monHeros());
    const t = el("section", `tuile ${classe}`, el("p", "sur", titre), comparaison(k, [q.moi, q.equipe]));
    if (classe === "faible" && lien) t.append(el("p", "", "Pour progresser : ", lien));
    return t;
  };
  const [bas, haut] = [ordre[0], ordre.at(-1)], net = (k, avis) => d.profil[k].avis === avis;
  const AVIS = {fort: ["bien", "point fort"], faible: ["mal", "point faible"], moyen: ["", "dans la moyenne"]};
  const table = el("table", "", el("thead", "", el("tr", "", ...["", "Toi", "Référence", ""].map(t => el("th", "", t)))), el("tbody", "", ...cles.map(k => {
    const q = d.profil[k], [classe, mot] = AVIS[q.avis];
    return el("tr", "", el("td", "", MESURES[k]), el("td", "", valeur(k, q.moi)), el("td", "", valeur(k, q.equipe)), el("td", classe, mot));
  })));
  return [el("h2", "", `Ton profil sur ${d.nombre} parties`),
    el("div", "tuiles", tuile(bas, net(bas, "faible") ? "Ton point faible" : "Le plus à surveiller", "faible"), tuile(haut, net(haut, "fort") ? "Ton point fort" : "Ce que tu fais le mieux", "fort")),
    plier("profil", `Voir les ${cles.length} mesures`, el("div", "table", table), el("p", "note", "Moyennes par partie. Les chiffres à 9 min sont comparés à tes adversaires de lane, les autres à tes coéquipiers des mêmes parties. Le héros joué compte aussi : certains frappent naturellement plus les structures."))];
}

// ---------------------------------------------------------------- conseils

// Une vignette par vidéo, et un lien par passage, à la bonne seconde.
function liens(regle) {
  const videos = {};
  for (const s of regle.sources) (videos[s.video] ??= []).push(s);
  const lien = (s, classe, ...contenu) => {
    const a = el("a", classe, ...contenu);
    a.href = `https://www.youtube.com/watch?v=${encodeURIComponent(s.video)}&t=${Number(s.seconde)}s`;
    a.target = "_blank"; a.rel = "noopener";
    return a;
  };
  return el("div", "videos", ...Object.values(videos).map(passages => {
    const [s] = passages, vue = image(`https://i.ytimg.com/vi/${encodeURIComponent(s.video)}/mqdefault.jpg`, 128, "", ""), v = lien(s, "vignette", vue, el("i", "", "▶"));
    vue.height = 72; v.setAttribute("aria-label", `Voir ${s.titre} à ${horloge(s.seconde)}`);
    return el("div", "", v, el("span", "", el("b", "", s.titre), el("span", "passages", ...[...passages].sort((a, b) => a.seconde - b.seconde).slice(0, 3).map(q => lien(q, "", el("u", "", horloge(q.seconde)), ` ${q.quoi ?? "voir ce passage"}`)))));
  }));
}
function detail(r, ctx) {
  const dessins = r.schema ? JSON.stringify(r.schema) : "", objets = (r.objets ?? []).filter(([nom]) => !dessins.includes(`"${nom}"`));
  return [schema(r.schema, ctx), el("div", "mots", el("div", "", el("p", "faire", ...riche(r.quoi_faire)), r.details ? el("p", "", ...riche(r.details)) : null,
    objets.length ? el("div", "objets", ...objets.map(([nom, , adresse]) => el("span", "", image(adresse, 30), nom))) : null),
    el("div", "", el("p", "erreur", el("b", "", "✗ Erreur fréquente"), ...riche(r.erreur)))), liens(r)].filter(Boolean);
}
// Un enchaînement se lit en largeur : le texte passe dessous.
const corps = (r, ctx) => el("div", ["scenes", "duel", "jauge"].includes(r.schema?.type) && r.schema.scenes.length < 3 ? "corps" : "corps large", ...detail(r, ctx));
// Ce qui compte pour toi : ton point faible, puis tes morts récentes.
function classer(d) {
  const donnes = d.parties.flatMap(p => p.morts).map(m => m.conseil?.titre), reponses = r => donnes.filter(t => t === r.titre).length;
  const faibles = r => (r.pour ?? []).filter(k => d.profil[k]?.avis === "faible");
  const poids = r => 6 * faibles(r).length + reponses(r) + (r.pour ?? []).reduce((n, k) => n + d.parties.filter(p => p.revue.includes(k)).length, 0) / 10;
  const pourquoi = r => faibles(r).length ? `Ton point faible : ${faibles(r).map(k => MESURES[k].toLowerCase()).join(", ")}`
    : reponses(r) > 1 ? `Répond à ${reponses(r)} de tes morts récentes` : null;
  return {poids, pourquoi};
}
function conseils(d, o) {
  const heros = o.heros ? o.titre : monHeros(), ctx = r => contexte(heros, r.icones);
  const {poids, pourquoi} = classer(d);
  const priorites = [...o.regles].sort((a, b) => poids(b) - poids(a)).slice(0, 3);
  const groupe = r => r.groupe ?? "Autres conseils";
  const groupes = [...new Set(o.regles.filter(r => !priorites.includes(r)).map(groupe))];
  const cles = (PAR_THEME[o.nom] ?? []).filter(k => d.profil[k]);
  const ancre = (nom, i) => bouton("puce", () => $(`groupe-${i}`).scrollIntoView({block: "start"}), nom);
  return [bandeau(o), el("nav", "puces", bouton("puce", () => $("priorites").scrollIntoView({block: "start"}), "Tes 3 priorités"), ...groupes.map(ancre)),
    Object.assign(el("h2", "", "Tes 3 priorités"), {id: "priorites"}),
    ...priorites.map((r, i) => {
      const c = el("article", "priorite", el("header", "", el("span", "rang", String(i + 1)), el("div", "", pourquoi(r) ? el("p", "etiquette", pourquoi(r)) : null, el("h3", "", r.titre))), corps(r, ctx(r)));
      c.dataset.titre = r.titre; c.tabIndex = -1;
      return c;
    }),
    ...groupes.flatMap((g, i) => {
      const liste = o.regles.filter(r => groupe(r) === g && !priorites.includes(r));
      const titre = el("h2", "", g); titre.id = `groupe-${i}`;
      return [titre, el("div", "grille", ...liste.map(r => {
        const c = el("details", "conseil", el("summary", "", apercu(r.schema, ctx(r)), el("span", "", el("b", "", r.titre), pourquoi(r) ? el("small", "etiquette", pourquoi(r)) : null)));
        c.dataset.titre = r.titre; c.dataset.id = r.titre;
        c.remplir = () => { if (c.open && c.children.length === 1) c.append(corps(r, ctx(r))); };
        c.addEventListener("toggle", c.remplir);
        return c;
      }))];
    }),
    cles.length ? el("h2", "", "Dans tes parties") : null, cles.length ? el("div", "tuiles", ...cles.map(k => el("section", "tuile", comparaison(k, [d.profil[k].moi, d.profil[k].equipe])))) : null].filter(Boolean);
}
const SOUS_TITRES = {lane: "Les 10 premières minutes : souls, échanges et placement.", macro: "Où aller, quand attaquer, quand reculer.", combat: "Choisir ses combats et en sortir vivant."};
function bandeau(o) {
  const b = el("header", o.heros ? "bandeau heros" : "bandeau"), jouees = etat.parties.filter(p => p.heros === o.titre), gagnees = jouees.filter(p => p.victoire).length;
  const fond = image(o.heros ? etat.images.fonds?.[o.titre] : `${BASE}shop/images/main_menu/${({lane: "menu_learn", macro: "three_lane_map_db_image", combat: "bg_city"})[o.nom] ?? "bg_city"}.webp`, null, "fond");
  b.append(...[fond, o.heros ? image(etat.images.cartes?.[o.titre], null, "affiche") : null, el("div", "", el("h1", "", o.titre), el("p", "", o.heros
    ? jouees.length ? `${pluriel(jouees.length, "partie")} parmi tes 10 dernières, ${pluriel(gagnees, "victoire")}.` : "Aucune partie récente avec ce héros." : SOUS_TITRES[o.nom] ?? ""))].filter(Boolean));
  return b;
}
// Résumé des descriptions du jeu, pour les héros dont les conseils arrivent.
const COMPETENCES = {
  Violet: ["Tes 3 prochaines balles se guident et font plus mal : c'est « Empower ». Toucher un héros recharge un peu toutes tes compétences. Tu peux aussi dessiner un mur d'encre qui bloque les tirs.", "Un pinceau qui avance tout seul : il ralentit, blesse, et les glissades de ton équipe vont plus loin dans sa trace. Appuie encore pour le lancer d'un coup. Utiliser une autre compétence le recharge.",
    "Garde l'ennemi en vue jusqu'à finir son portrait : il est étourdi. Ramasse le dessin, tu gagnes des statistiques pour toute la partie.", "Un cercle d'encre qui bloque la vue. Un ennemi qui en sort est ralenti et ne peut plus lancer de compétences."],
};
function competences(heros) {
  const liste = etat.images?.competences?.[heros] ?? [];
  return liste.length ? [el("h2", "", "Ses 4 compétences"), el("ol", "competences", ...liste.map(([nom, adresse], i) => el("li", "tuile", el("span", "case", image(adresse, 60, "icone") ?? ""), el("div", "", el("b", "", nom, " "), el("kbd", "", String(i + 1)), COMPETENCES[heros]?.[i] ? el("p", "", COMPETENCES[heros][i]) : null))))] : [];
}
// Ce que les descriptions du jeu permettent d'enchaîner, en attendant qu'une vidéo le confirme.
const ENCHAINEMENTS = {
  Violet: {note: "Déduit des descriptions du jeu : lancer une autre compétence recharge Flow State, donc tu l'as deux fois. À essayer à l'entraînement.",
    etapes: [["Flow State", "Ralentis-le", "Flow State : le pinceau passe sur lui", "2"], ["Still Life", "Étourdis-le", "Still Life : garde-le en vue jusqu'au bout", "3"], ["Flow State", "Encore", "Flow State vient de se recharger", "2"], ["Living Ink", "Finis", "Living Ink : tes 3 balles renforcées", "1"]]},
};
function enPreparation(nom, siens = []) {
  const jouees = etat.parties.filter(p => p.heros === nom && p.comptee), {poids, pourquoi} = classer(etat);
  const mesures = ["structures", "degats", "participation"].filter(k => jouees.length && jouees.every(p => p.mesures[k]));
  const moyenne = (k, i) => jouees.reduce((n, p) => n + p.mesures[k][i], 0) / jouees.length, nomme = r => JSON.stringify([r.quoi_faire, r.details]).includes(nom);
  const trois = etat.onglets.filter(o => !o.heros).flatMap(o => o.regles).sort((a, b) => nomme(b) - nomme(a) || poids(b) - poids(a)).slice(0, 3);
  const carte = r => { const c = el("article", "priorite", el("header", "", el("div", "", pourquoi(r) ? el("p", "etiquette", pourquoi(r)) : null, el("h3", "", r.titre))), corps(r, contexte(nom, r.icones))); c.dataset.titre = r.titre; c.tabIndex = -1; return c; };
  const titres = [["Conseils", `Pour jouer ${nom}`], ["Enchaînement", "Un enchaînement à essayer"], ["Tes chiffres", `Tes chiffres avec ${nom}`], ["Compétences", "Ses 4 compétences"], ["Conseils généraux", `Trois conseils généraux utiles avec ${nom}`]];
  const page = [bandeau({titre: nom, heros: true}),
    ...(siens.length ? [el("h2", "", `Pour jouer ${nom}`), ...siens.map(carte)] : []),
    ...(ENCHAINEMENTS[nom] ? [el("h2", "", "Un enchaînement à essayer"), el("section", "tuile large", schema({type: "suite", etapes: ENCHAINEMENTS[nom].etapes}, contexte(nom, Object.fromEntries(etat.images?.competences?.[nom] ?? []))), el("p", "note", ENCHAINEMENTS[nom].note))] : []),
    ...(mesures.length ? [el("h2", "", `Tes chiffres avec ${nom}`), el("p", "note", `Moyenne sur ${jouees.length > 1 ? `${jouees.length} parties récentes` : "une partie récente"}, face à tes coéquipiers.`),
      el("div", "tuiles", ...mesures.map(k => el("section", "tuile", comparaison(k, [moyenne(k, 0), moyenne(k, 1)]))))] : []),
    ...competences(nom),
    el("h2", "", `Trois conseils généraux utiles avec ${nom}`), ...trois.map(carte),
    el("section", "tuile large", el("h3", "", `Bientôt : les conseils des meilleurs joueurs de ${nom}`), el("p", "", `L'IA regarde de nouvelles vidéos chaque jour, et les guides ${nom} sont en tête de liste. Cet onglet se remplira tout seul.`))];
  const vers = titres.map(([court, long]) => [court, page.find(e => e.tagName === "H2" && e.textContent === long)]).filter(([, h]) => h);
  page.splice(1, 0, el("nav", "puces", ...vers.map(([court, h]) => bouton("puce", () => h.scrollIntoView({block: "start"}), court))));
  return page;
}

// ---------------------------------------------------------------- en direct

const COMPTEUR = {isolee: "seul en zone ennemie", inferiorite: "en infériorité", enchainee: "juste après ton retour", souls20: "avec trop de souls en poche", morts: "en restant blessé"};
// « Seul contre 2 chez eux » compte aussi comme une infériorité.
const cause = q => / contre /.test(q.titre) ? "inferiorite" : q.mesure;
// Qui était à portée au moment de la mort. Des noms, jamais de position : la partie n'est pas finie.
function presents(m) {
  if (!m.autour?.length) return null;
  const groupe = (classe, noms) => el("span", classe, ...noms.map((h, i) => el("span", "", portrait(h, 60) ?? "", el("small", "", classe === "nous" && !i ? "Toi" : h))));
  return el("div", "presents", groupe("nous", [m.heros, ...m.autour.filter(a => a[1]).map(a => a[0])]), el("b", "", "contre"), groupe("eux", m.autour.filter(a => !a[1]).map(a => a[0])));
}
function direct(d, tout) {
  if (!d?.partie) return [];
  const bloc = [el("div", "vivant", el("i", ""), el("b", "", "Partie en cours"), el("span", "", d.morts.length ? pluriel(d.morts.length, "mort") : "Tes morts s'afficheront ici, environ 35 secondes après."))];
  const but = tout.objectif ? el("aside", "tuile rappel", ...objectif(tout, true)) : null;
  if (!d.morts.length) return [...bloc, but].filter(Boolean);
  const m = d.morts.at(-1), r = trouver(m.conseil), [premier, ...autres] = m.points;
  const souvent = revient(d.morts);
  const place = m.carte ? scene({vue: [m.carte[0], m.carte[1], .4], hauteur: 250, legende: `Ta mort, ${m.lieu ?? ""}`, pions: [["toi", ...m.carte, m.heros, 1.1]]}, {...contexte(m.heros), equipe: camp(m)}) : null;
  bloc.push(el("article", "derniere-mort", el("div", "mots", el("p", "sur", `Mort ${m.numero}, à ${m.temps}`),
    el("h2", "", premier?.titre ?? "Pas d'erreur évidente"), el("p", "faire", premier?.texte ?? "Combat perdu, ça arrive."),
    el("p", "tueur", portrait(m.tueur, 36), `Tué par ${m.tueur}${m.lieu ? `, ${m.lieu}` : ""}`), presents(m),
    autres.length ? el("ul", "aussi", ...autres.map(q => el("li", "", el("b", "", `${q.titre}.`), ` ${q.texte}`))) : null,
    m.conseil && !r?.schema ? el("p", "", "Le conseil : ", versConseil(m.conseil.onglet, m.conseil.titre)) : null), place ? el("figure", "carte", place, el("figcaption", "", el("span", "", "Où tu es mort. La place des autres s'affiche après la partie."))) : null));
  if (r?.schema) bloc.push(el("section", "tuile large", el("h3", "", r.titre), schema(r.schema, {...contexte(m.heros, r.icones), sol: camp(m)}), el("p", "suite-lien", versConseil(m.conseil.onglet, m.conseil.titre, "Lire le conseil complet"))));
  bloc.push(el("div", "tuiles", souvent ? el("aside", "tuile rappel", el("p", "sur", "Ce qui revient"), el("p", "but", `${souvent.n} morts sur ${d.morts.length} ${souvent.mot}`)) : null, but));
  if (d.morts.length > 1) bloc.push(plier("direct", `Tes ${pluriel(d.morts.length - 1, "autre")} morts`.replace("1 autre morts", "autre mort"), el("ul", "anciennes", ...d.morts.slice(0, -1).reverse().map(x =>
    el("li", "", portrait(x.tueur, 32), el("b", "", x.temps), el("span", "", x.tueur), el("div", "", constat(x), x.conseil ? el("small", "", "Le conseil : ", versConseil(x.conseil.onglet, x.conseil.titre)) : null))))));
  return bloc;
}

// ---------------------------------------------------------------- premier lancement

function accueil(d) {
  const [, n, total] = /(\d+) \/ (\d+)/.exec(d.message ?? "") ?? [];
  const bloc = [];
  if (!d.parties?.length) {
    const p = el("section", "tuile large bienvenue", el("h2", "grand", "Bienvenue dans Unlock"));
    if (total) {
      const reste = Math.ceil(d.reste / 60);  // mesuré par Unlock sur les parties déjà lues
      const barre = el("i", "toi"); barre.style.width = `${100 * n / total}%`;
      p.append(el("p", "", `Je lis tes ${total} dernières parties. Tu peux jouer pendant ce temps.`), el("div", "piste", barre),
        el("p", "note", `${n} sur ${total}${reste ? `, encore ${reste} min environ.` : "."}`));
    } else p.append(el("p", "", "Je cherche ta première partie. Si une partie terminée n'apparaît pas au bout de 10 minutes, ouvre-la dans ton historique, dans Deadlock."));
    bloc.push(p);
  }
  if (d.direct?.message && !d.direct.partie) {
    const copie = bouton("principal", async () => { try { await navigator.clipboard.writeText("-condebug"); copie.textContent = "Copié ✓"; } catch { getSelection().selectAllChildren(code); } }, "Copier"), code = el("code", "", "-condebug");
    bloc.push(el("section", "tuile large reglage", el("h3", "", "Une seule chose à régler : les explications pendant la partie"),
      el("ol", "", el("li", "", "Dans Steam, clic droit sur Deadlock, puis « Propriétés »."), el("li", "", "Dans « Options de lancement », colle ceci :", el("div", "copie", code, copie)), el("li", "", "Relance Deadlock. Ce message disparaîtra tout seul.")),
      el("figure", "steam", el("div", "titre", el("small", "", "Deadlock"), el("small", "", "✕")), el("div", "fenetre", el("div", "menu", el("small", "", "Général"), el("i", ""), el("i", ""), el("i", "")),
        el("div", "", el("b", "", "Options de lancement"), el("span", "", "-condebug"))), el("figcaption", "", "Schéma de la fenêtre « Propriétés »"))));
  }
  if (!d.parties?.length && d.onglets.length) {
    const choix = ["Joue la vie de ton duo, pas seulement la tienne", "Pas d'information, pas de push", "Attaque le côté où ils ne sont pas"];
    const trois = d.onglets.flatMap(o => o.regles.map(r => ({o, r}))).filter(x => choix.includes(x.r.titre));
    if (trois.length) bloc.push(el("h2", "", "En attendant, trois conseils qui servent à tout le monde"), ...trois.map(({r}) => el("article", "priorite", el("header", "", el("h3", "", r.titre)), corps(r, contexte(monHeros(), r.icones)))));
  }
  return bloc;
}

// ---------------------------------------------------------------- navigation

function rubriques() {
  const faits = etat.onglets.map(o => o.titre);
  return [{nom: "parties", titre: "Mes parties"}, ...etat.onglets, ...(etat.onglets.length ? etat.attendus ?? [] : []).filter(h => !faits.includes(h)).map(h => ({nom: `attendu-${h}`, titre: h, heros: true, attendu: true}))];
}
const enHaut = y => scrollTo({top: y, behavior: "instant"});  // une remontée animée s'arrête en route quand le contenu change
function ouvrir(nom) {
  const noms = rubriques(), o = noms.find(o => o.nom === nom) ?? noms[0];
  ouvert = o.nom;
  $("onglets").replaceChildren(...(noms.length > 1 ? noms.map(({nom, titre, heros}, i) => {
    const b = bouton("", () => { retour = null; aller(nom); enHaut(0); $(`onglet-${nom}`).focus({preventScroll: true}); }, heros ? portrait(titre, 26) : null, titre);
    b.id = `onglet-${nom}`; b.setAttribute("role", "tab"); b.setAttribute("aria-selected", nom === ouvert);
    b.setAttribute("aria-controls", nom === "parties" ? "parties" : "conseils"); b.tabIndex = nom === ouvert ? 0 : -1;
    b.onkeydown = e => {
      const j = {ArrowRight: i + 1, ArrowLeft: i - 1, Home: 0, End: noms.length - 1}[e.key];
      if (j != null) { e.preventDefault(); const n = noms[(j + noms.length) % noms.length].nom; retour = null; aller(n); enHaut(0); $(`onglet-${n}`).focus({preventScroll: true}); }
    };
    return b;
  }) : []));
  $("onglets").querySelector("[aria-selected=true]")?.scrollIntoView({block: "nearest", inline: "center"});
  $("parties").hidden = ouvert !== "parties"; $("conseils").hidden = ouvert === "parties";
  $("conseils").setAttribute("aria-labelledby", `onglet-${ouvert}`);
  $("conseils").replaceChildren(...(ouvert === "parties" ? [] : o.attendu || o.heros && o.regles.length < 5 ? enPreparation(o.titre, o.regles) : conseils(etat, o)));
  $("retour").hidden = !retour;
}
// Chaque onglet a son adresse : Précédent et Recharger marchent comme sur un site. Avec « / », elle ne désigne
// aucun élément de la page : sinon le navigateur ferait défiler tout seul.
function aller(nom) { if (nom !== ouvert) history.pushState(null, "", `#/${encodeURIComponent(nom)}`); ouvrir(nom); }
const adresse = () => { try { return decodeURIComponent(location.hash.replace(/^#\/?/, "")) || "parties"; } catch { return "parties"; } };
function revenir() {
  const r = retour; retour = null; ouvrir(r.ouvert); scrollTo({top: r.y, behavior: "instant"});
  [...document.querySelectorAll("[data-vers]")].filter(b => b.dataset.vers === r.titre)[r.rang]?.focus({preventScroll: true});
}
$("retour").onclick = () => history.back();
addEventListener("popstate", () => { if (retour?.ouvert === adresse()) revenir(); else { retour = null; ouvrir(adresse()); } });
ouvert = adresse();
if (location.hash && !location.hash.startsWith("#/")) history.replaceState(null, "", `#/${encodeURIComponent(ouvert)}`);  // un vieux favori
// Recharger la page rend la même partie dépliée, au même endroit.
let laisse = null;
// Ce qui est déplié, et la mort choisie dans chaque partie.
const lecture = () => ({ids: [...document.querySelectorAll("details[open]")].map(e => e.dataset.id),
  morts: [...document.querySelectorAll("#parties .choisie .ouvre")].map(b => { const d = b.closest("details"); return [d?.dataset.id ?? null, [...(d ?? $("derniere")).querySelectorAll(".ouvre")].indexOf(b)]; })});
try { laisse = JSON.parse(sessionStorage.getItem("lecture")); } catch { /* rien à reprendre */ }
history.scrollRestoration = "manual";
addEventListener("pagehide", () => {
  try { sessionStorage.setItem("lecture", JSON.stringify({ouvert, y: scrollY, ...lecture()})); } catch { /* tant pis */ }
});

let vu = "";
async function actualiser() {
  let d;
  try { d = await (await fetch("/etat.json")).json(); }
  catch { $("message").textContent = "Unlock est arrêté : relance-le depuis le bureau"; $("message").className = "arret"; return; }
  $("message").textContent = d.direct?.partie ? "Partie suivie en direct" : /\d \/ \d/.test(d.message) ? d.message : d.message;
  $("message").title = d.maj ? `Vérifié à ${d.maj}` : "";
  $("message").className = d.direct?.partie ? "direct" : "";
  $("ia").textContent = [d.ia, d.videos].filter(Boolean).join(". ");
  if (!d.parties) return;
  const contenu = JSON.stringify([d.objectif, d.dernier, d.suivi, d.profil, d.parties, d.onglets, d.images, d.direct, d.parties.length ? 0 : d.message]);
  if (contenu === vu) return;
  vu = contenu; etat = d;
  const actif = document.activeElement?.id, reprise = laisse?.ouvert === ouvert ? laisse : null, y = reprise?.y ?? scrollY;
  laisse = null;
  const lu = reprise ?? lecture(), ouvertes = new Set(lu.ids);  // ne pas refermer ce qui est en train d'être lu
  const suivie = d.direct?.partie, [p, ...reste] = d.parties;
  $("direct").replaceChildren(...direct(d.direct, d));
  $("accueil").replaceChildren(...accueil(d));
  const fond = image(d.images.fonds?.[monHeros()], null, "fond");
  $("objectif").hidden = Boolean(suivie) || !d.parties.length;
  $("objectif").replaceChildren(...[fond, image(d.images.cartes?.[monHeros()], null, "affiche"), el("div", "", ...objectif(d))].filter(Boolean));
  for (const id of ["derniere", "profil", "avant"]) $(id).hidden = Boolean(suivie);  // en jeu, seulement la partie en cours
  $("derniere").replaceChildren(...(p ? [el("div", "tete", portrait(p.heros, 64), el("div", "", el("h2", "", `Dernière partie : ${p.heros}`), el("p", "note", jour(p))), bilan(p)), ...partie(p)] : []));
  $("profil").replaceChildren(...profil(d));
  $("avant").replaceChildren(...(reste.length ? [el("h2", "", "Parties précédentes"), ...reste.map(rangee)] : []));
  ouvrir(ouvert);
  for (const e of document.querySelectorAll("details")) if (ouvertes.has(e.dataset.id)) { e.open = true; e.remplir?.(); }
  for (const [id, i] of lu.morts ?? []) { const d = id == null ? $("derniere") : [...document.querySelectorAll("details.rangee")].find(e => e.dataset.id === id); d?.querySelectorAll(".ouvre")[i]?.click(); }
  if (actif?.startsWith("onglet-")) $(actif)?.focus({preventScroll: true});
  enHaut(y);
  if (reprise) { const pose = scrollY; setTimeout(() => { if (Math.abs(scrollY - pose) < 90) enHaut(y); }, 700); }  // les images ont fini de prendre leur place
}
actualiser(); setInterval(actualiser, 5000);
