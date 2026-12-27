// Dessine les schémas des conseils à partir des vraies images du jeu : carte, portraits, icônes.
// Un schéma est une simple description dans notes/regles/*.json ; le guide est dans notes/SCHEMAS.md.
const BASE = "https://assets-bucket.deadlock-api.com/assets-api-res/images/";
const JEU = {
  sbire: "shop/images/npcs/trooper",  guardian: "shop/images/npcs/tier_1_boss", walker: "shop/images/npcs/tier_2_boss",
  patron: "shop/images/npcs/patron", shrine: "shop/images/npcs/shield_generator", monstre: "shop/images/npcs/neutral_bot",
  t1: "shop/images/getting_started/map_t1", t2: "shop/images/getting_started/map_t2",
  rejuvenator: "shop/images/getting_started/map_rejuv", orbe: "shop/images/guide/orb_icon",
  camp: "shop/images/minimap/neutral_medium", "petit camp": "shop/images/minimap/neutral_small",
  "gros camp": "shop/images/minimap/neutral_large", coffre: "shop/images/minimap/neutral_vault",
  boutique: "shop/images/minimap/minimap_shop", soin: "shop/images/minimap/health_pad",
  caisse: "shop/images/minimap/item_crate_spawn", urne: "shop/images/minimap/soul_jar_marker",
  "sbire et orbe": "shop/images/getting_started/lane_training_trooper_coin", logo: "shop/images/main_menu/logo_logo",
};
// Vraies images du jeu : YouTube sert trois vues de chaque vidéo. [vidéo, vue, cadre x, y, largeur en %, chaîne, petit cadre].
const PHOTOS = {
  "à couvert": ["WNV0ubSdHXs", 3, 27, 12, 52, "DeadlockEliteVODs"], "à découvert": ["WNV0ubSdHXs", 2, 33, 20, 42, "DeadlockEliteVODs"], "vue d'en haut": ["VjswdS70VUQ", 1, 23, 14, 53, "The Amber Hand"],
  hauteur: ["jKqXJfRawzc", 3, 26, 22, 40, "AndrewChicken"], ruelle: ["qi8css3PxxQ", 3, 28, 27, 40, "AVG"],
  pont: ["DEAb-LfSXq0", 1, 36, 25, 40, "Sensu"], fosse: ["rF_970WfWAc", 1, 14, 14, 64, "NitroNat2"],
  "petite pièce": ["EM2ekxpxz60", 1, 33, 17, 45, "J Vo"], "deux machines": ["TYk1kx_rK0w", 2, 6, 10, 55, "V3sr"],
  "machine": ["XQ9Me39F8Fw", 1, 20, 11, 57, "Djinnsenng Games", [54, 11, 24]], "égouts": ["5KYooN40m7c", 1, 20, 2, 78, "Nolker Deadlock", [68, 42, 32]],
  barricade: ["dvs92LW8T_I", 1, 30, 4, 69, "Metro Deadlock"], avenue: ["gu0o5zaY1Ac", 1, 38, 20, 48, "Patron Saint"], place: ["lt5Lqi2ShZ4", 2, 56, 14, 44, "Side Quest"], taxi: ["FsN1rnj_VQ0", 1, 50, 12, 38, "Goober70"], boulevard: ["qsa0t5AdJKA", 3, 31, 13, 47, "Midknight"],
  vague: ["DbunQheCEKg", 3, 20, 8, 56, "Side Quest"], sbire: ["DbunQheCEKg", 3, 14, 31, 22, "Side Quest", [30, 38, 7]], ivy: ["BV0x6QGkPcg", 2, 18, 15, 37, "Salendurrella"], "tire sur un sbire": ["lt5Lqi2ShZ4", 2, 38, 27, 30, "Side Quest"], "sbire arrive": ["cTjdCuImgUQ", 1, 56, 46, 30, "ovvcci"], "retour en lane": ["cTjdCuImgUQ", 1, 2, 22, 46, "ovvcci"], orbe: ["Qib5-898IhI", 2, 44.5, 33, 20.5, "Save Slot Replay", [54.5, 36, 12]], rue: ["QMXSA11WOAg", 2, 31, 20, 50, "TheBrakeTrain"], mur: ["QMXSA11WOAg", 1, 22, 12, 56, "TheBrakeTrain"], "lane violet": ["lz40rN-cGrY", 3, 30, 13, 44, "3 Minute Deadlock"], "living ink": ["T0jI9Uk95Qc", 3, 28, 14, 42, "Deadlock Pro Gameplay"],
  poussee: ["ICGa6m4E_cA", 2, 31, 14, 53, "Zerggy"],
  couloir: ["qsa0t5AdJKA", 1, 30, 12, 48, "Midknight"], angle: ["ls2P06a74HU", 2, 26, 10, 42, "Leif"], terrasse: ["D8PiCCqQo5g", 3, 21, 10, 50, "Leif"],
  "walker de loin": ["DEAb-LfSXq0", 2, 20, 11, 75, "Sensu"], "walker entier": ["DEAb-LfSXq0", 2, 33, 15, 62, "Sensu"], walker: ["DEAb-LfSXq0", 2, 60, 12, 39, "Sensu", [66, 14, 30]],
  "sous le guardian": ["cz3vBILDWMI", 3, 27, 19, 50, "Midknight"], toit: ["AOprsvGL9Ag", 1, 14, 12, 70, "DuckFilms"],
  zipline: ["VZ3h-vNzXnw", 3, 2, 8, 46, "Leif", [10, 30, 26]],
  caisse: ["X94oxlqTOU4", 3, 40, 36, 38, "M1-Demo", [42.5, 51, 14]], bonus: ["xuNED2jnEBY", 1, 28, 12, 36, "Karebu", [38, 28, 18]],
  boutique: ["N9cmZnSj_JU", 2, 4, 0, 80, "Gart", [28, 0, 40]],
};
// Les compteurs du jeu restés sur une photo : [x, y, largeur, hauteur] à couvrir, puis le décalage du morceau de la même photo qui les remplace, et son ombre.
const RETOUCHES = {
  vague: [[1, 51, 19, 18, -1, -16], [-3, -4, 106, 9, 0, 5.5]], mur: [[-6, 47.5, 20.6, 30, 52, 0, .42]], hauteur: [[-3, 58, 15, 16, 78, -9]], "vue d'en haut": [[-3, 51, 14, 21, 43, -38]],
  "à couvert": [[-3, 58, 14, 14, 81, 0], [89, 54, 14, 17, -9, 0]], "à découvert": [[84, 2, 12, 14, -25, 0], [30.5, 60, 8, 8, 11, 0]], ruelle: [[-3, 55, 11, 12, 10, 0]],
  "petite pièce": [[28, 19.5, 10.5, 7, 0, 7], [14, 30.5, 6.5, 5, 0, -6]], "tire sur un sbire": [[44, 42, 8, 6.5, 9, 0]],
  "deux machines": [[-2, 48.5, 10, 5, 22, 0], [-3, 57, 12, 15, 21, 0], [8, 57, 10, 15, 10, 0], [27, 51, 10, 21, -10, 0], [36, 51, 8, 21, -17, 0]], machine: [[2, 49, 18, 20, 40, 0]], terrasse: [[-3, 14, 11, 6, 0, 8]],
};
// Les problèmes sans image dans le jeu : une vie qui baisse, un contrôle, une brûlure.
const SIGNES = {
  coeur: ["#ef6f5c", "M12 21C5 15 2 12 2 8a5 5 0 0 1 10-2 5 5 0 0 1 10 2c0 4-3 7-10 13Z"], goutte: ["#ef6f5c", "M12 2c4 6 7 9 7 13a7 7 0 0 1-14 0c0-4 3-7 7-13Z"],
  croix: ["#6cc79a", "M9 3h6v6h6v6h-6v6H9v-6H3V9h6Z"], vitesse: ["#e8b64c", "M3 5l8 7-8 7ZM12 5l9 7-9 7Z"], sortie: ["#e8b64c", "M3 3h9v4H7v10h5v4H3ZM14 7l7 5-7 5v-3h-4v-4h4Z"],
  balle: ["#c98a3a", "M8 22V10c0-4 2-7 4-8 2 1 4 4 4 8v12Z"], eclair: ["#a77bd8", "M13 2 4 14h6l-2 8 10-13h-6Z"], flamme: ["#ef8a3c", "M12 2c1 5 6 7 6 13a6 6 0 0 1-12 0c0-3 2-4 3-7 1 2 2 2 3 2 1-3 0-5 0-8Z"],
};
// Une photo cadrée dans un rectangle de l × h, en SVG.
function photo(nom, l, h, petit = false) {
  if (!Object.hasOwn(PHOTOS, nom)) return null;
  const [video, vue, ...reste] = PHOTOS[nom], [x, y, part] = petit && reste[4] || reste, W = 100 * l / part, H = W * 9 / 16;
  return vignetteSvg(`https://i.ytimg.com/vi/${video}/maxres${vue}.jpg`, W / 2 - x / 100 * W, H / 2 - Math.min(y / 100 * H, H - h), W, H, {preserveAspectRatio: "none"});
}
const CARTE = BASE + "maps/minimap_midtown_mid.png";
const imageDuJeu = nom => Object.hasOwn(JEU, nom) ? `${BASE}${JEU[nom]}.webp` : null;
const COULEURS = {toi: "#e8b64c", allie: "#5aa9e6", ennemi: "#ef6f5c", neutre: "#c3cac7", bien: "#6cc79a", mal: "#ef6f5c", violet: "#a77bd8"};
const LANES = {jaune: "#f1cc30", bleue: "#29b1cc", verte: "#59b247"};
const ALLIES = ["Abrams", "Dynamo", "Ivy", "Kelvin", "McGinnis"], ENNEMIS = ["Haze", "Seven", "Bebop", "Wraith", "Infernus", "Lash"];

const L = 360;  // largeur d'une scène, en unités du dessin
let numeroSvg = 0;
function trait(nom, attributs, ...enfants) {
  const e = document.createElementNS("http://www.w3.org/2000/svg", nom);
  for (const [k, v] of Object.entries(attributs)) if (v != null) e.setAttribute(k, v);
  e.append(...enfants.filter(x => x != null));
  return e;
}
function vignetteSvg(adresse, x, y, l, h = l, plus = {}) {
  if (!adresse) return null;
  const i = trait("image", {href: adresse, x: x - l / 2, y: y - h / 2, width: l, height: h, ...plus});
  i.addEventListener("error", () => i.remove());
  return i;
}
const texteSvg = (t, x, y, plus = {}) => trait("text", {x, y, "text-anchor": "middle", class: "t", ...plus}, String(t));

// Trois cadrages de la même rue : x, y, largeur, hauteur.
const RUES = [[330, 62, 1268, 420], [-250, 40, 1268, 420], [60, 105, 1000, 332]];
// Sans carte, une scène mesure 100 sur 70 et se passe dans une vraie rue du jeu, contre une façade, ou vue du dessus.
const DECORS = {
  rue: (h, n) => [vignetteSvg(`${BASE}shop/images/main_menu/bg_city.webp`, ...RUES[n % RUES.length]), trait("rect", {width: L, height: h, fill: "#10171a", opacity: .5})],
  facade: (h, n) => [vignetteSvg(`${BASE}shop/images/main_menu/${n % 2 ? "background_nyc_cityscape_bw" : "three_lane_map_db_image"}.webp`, ...(n % 2 ? [n % 4 > 1 ? 330 : -10, 60, 1010, 568] : [40, 110, 960, 320])),
    trait("rect", {width: L, height: h, fill: n % 2 ? "#1c2f38" : "#10171a", opacity: .55})],
  dessus: h => [trait("rect", {width: L, height: h, fill: "#2a3438"}), ...[12, h - 12].map(y => trait("line", {x1: 0, x2: L, y1: y, y2: y, stroke: "#5d6d70", "stroke-width": 3})),
    trait("line", {x1: 0, x2: L, y1: h / 2, y2: h / 2, stroke: "#4c5a5e", "stroke-width": 3, "stroke-dasharray": "18 16"})],
};
// Écarte les pions qui se touchent, sans les emmener loin de leur vraie place.
function ecarter(points, mini) {
  for (let tour = 0; tour < 30; tour++) for (const [i, a] of points.entries()) for (const b of points.slice(i + 1)) {
    const dx = b.x - a.x || .01, dy = b.y - a.y || .01, d = Math.hypot(dx, dy), k = (mini - d) / d / 2;
    if (d < mini) { a.x -= dx * k; a.y -= dy * k; b.x += dx * k; b.y += dy * k; }
  }
  return points;
}
// La même scène vue par l'autre équipe : les pions ne bougent pas à l'écran, la carte tourne dessous.
function retourner(s) {
  const points = (liste, de) => liste?.map(p => p.map((v, i) => i >= de && i < de + 2 ? 1 - v : v));
  return {...s, vue: [1 - s.vue[0], 1 - s.vue[1], s.vue[2]], pions: points(s.pions, 1), zones: points(s.zones, 1), textes: points(s.textes, 0), numeros: points(s.numeros, 0), tombees: points(s.tombees, 0),
    fleches: s.fleches?.map(([genre, ...p]) => [genre, ...p.map(v => 1 - v)]), barres: s.barres?.map(p => p.map(v => typeof v === "number" ? 1 - v : v))};
}
// Une scène : un bout de la vraie carte (vue : centre et largeur), ou un décor.
function scene(s, ctx) {
  if (ctx.sol === 1 && s.vue) { s = retourner(s); ctx = {...ctx, equipe: 1}; }
  // Un conseil à deux héros nommés : si tu joues celui dessiné en allié, « TOI » change de place.
  if (s.pions?.some(p => p[0] === "toi" && p[3] && p[3] !== ctx.heros) && s.pions.some(p => p[0] === "allie" && p[3] === ctx.heros)) {
    const echange = x => x.map(([genre, ...p]) => [genre.replace(/toi|allie/, q => q === "toi" ? "allie" : "toi"), ...p]);
    s = {...s, pions: echange(s.pions), fleches: echange(s.fleches ?? [])};
  }
  const id = `s${++numeroSvg}`, reelle = !s.vue && photo(s.photo, L, Number(s.hauteur) || 250), nombre = v => Number(v) || 0;
  const H = nombre(s.hauteur) || 250;
  const vue = Array.isArray(s.vue) ? s.vue.map(nombre) : null;
  const e = vue ? L / vue[2] : L / 100;
  // Ta base est toujours en bas : pour l'autre équipe, toute la carte fait demi-tour.
  const sens = vue && ctx.equipe === 1 ? -1 : 1;
  const X = x => vue ? sens * (nombre(x) - vue[0]) * e + L / 2 : nombre(x) * e;
  const Y = y => vue ? sens * (nombre(y) - vue[1]) * e + H / 2 : nombre(y) * e;
  const svg = trait("svg", {viewBox: `0 0 ${L} ${H}`, class: "scene", role: "img", "aria-label": s.legende || "Schéma"});
  const defs = trait("defs", {}), dessin = trait("g", {});
  for (const [nom, c] of Object.entries(COULEURS))
    defs.append(trait("marker", {id: `${id}-${nom}`, viewBox: "0 0 10 10", refX: 7, refY: 5, markerWidth: 4.2, markerHeight: 4.2, orient: "auto-start-reverse"},
      trait("path", {d: "M0 0 10 5 0 10Z", fill: c})));
  defs.append(trait("pattern", {id: `${id}-brique`, width: 22, height: 14, patternUnits: "userSpaceOnUse"}, trait("rect", {width: 22, height: 14, fill: "#5e4338"}),
    trait("path", {d: "M0 0H22M0 7H22M6 0V7M17 7V14", stroke: "#432e26", "stroke-width": 1.4, fill: "none"})));
  svg.append(defs, trait("rect", {width: L, height: H, fill: "#343f43"}), dessin);
  const mettre = (...x) => dessin.append(...x.filter(Boolean)), poses = [], mots = [];  // les structures dessinées, et les mots à écrire en dernier
  // Un mot qui tomberait sur une structure monte ou descend juste assez.
  const libre = (x, y, large) => [0, -14, 14, -26, 26, -38].map(d => y + d).find(v => v > 12 && v < H - 3 && !poses.some(p => Math.abs(p.x - x) < p.r + large && v > p.y - p.r - 2 && v - 11 < p.y + p.r)) ?? y;

  if (vue) {
    mettre(trait("image", {href: CARTE, x: L / 2 - vue[0] * e, y: H / 2 - vue[1] * e, width: e, height: e, transform: sens < 0 ? `rotate(180 ${L / 2} ${H / 2})` : null}));
    const t = ctx.terrain ?? {}, calques = s.calques ?? ["lanes", "structures"];
    const dedans = ([x, y]) => X(x) > -20 && X(x) < L + 20 && Y(y) > -20 && Y(y) < H + 20;
    if (calques.includes("lanes")) for (const [nom, ligne] of Object.entries(t.lanes ?? {}))
      mettre(trait("polyline", {points: ligne.map(([x, y]) => `${X(x)},${Y(y)}`).join(" "), fill: "none", stroke: LANES[nom] ?? "#999", "stroke-width": 5, "stroke-linejoin": "round", opacity: .5}));
    if (calques.includes("caisses")) for (const p of (t.caisses ?? []).filter(dedans))
      mettre(trait("rect", {x: X(p[0]) - 3, y: Y(p[1]) - 3, width: 6, height: 6, rx: 1, fill: "#e0a765"}));
    const poser = (calque, choisir, taille) => calques.includes(calque) && (t[calque] ?? []).filter(dedans).forEach(p =>
      mettre(vignetteSvg(imageDuJeu(choisir(p)), X(p[0]), Y(p[1]), taille)));
    poser("camps", p => ({weak: "petit camp", medium: "camp", strong: "gros camp", vault: "coffre"})[p[2]] ?? "camp", 50);
    poser("boutiques", () => "boutique", 26);
    poser("soins", () => "soin", 13);
    poser("urne", () => "urne", 26);
    if (calques.includes("bonus")) for (const p of (t.bonus ?? []).filter(dedans)) mettre(
      trait("circle", {cx: X(p[0]), cy: Y(p[1]), r: 11, fill: "#7c4ec4", stroke: "#fff", "stroke-width": 1.5}), texteSvg("+", X(p[0]), Y(p[1]) + 6, {class: "t gros"}));
    const tombee = (x, y) => (s.tombees ?? []).some(p => Math.hypot(x - p[0], y - p[1]) < .05);
    if (calques.includes("structures")) for (const [x, y, genre, equipe] of (t.structures ?? []).filter(dedans)) {
      if (tombee(x, y)) { mettre(trait("path", {d: `M${X(x) - 8} ${Y(y) - 8}l16 16m0-16l-16 16`, stroke: "#8d9996", "stroke-width": 4, "stroke-linecap": "round"})); continue; }
      const c = equipe === (ctx.equipe ?? 0) ? COULEURS.allie : COULEURS.ennemi, r = genre === "patron" ? 15 : 11;
      poses.push({x: X(x), y: Y(y), r});
      mettre(trait("rect", {x: X(x) - r, y: Y(y) - r, width: 2 * r, height: 2 * r, rx: 4, fill: "#10171a", stroke: c, "stroke-width": 2}),
        genre === "patron" ? vignetteSvg(imageDuJeu("patron"), X(x), Y(y), 25) : vignetteSvg(imageDuJeu(genre === "walker" ? "t2" : "t1"), X(x), Y(y), 15));
    }
  }
  if (!vue) mettre(...(DECORS[s.decor] ?? DECORS.rue)(H, ctx.variante ?? 0));
  if (reelle) mettre(reelle, trait("rect", {width: L, height: H, fill: "#10171a", opacity: .16}));
  for (const [x, y, l, h, dx, dy, ombre] of reelle && RETOUCHES[s.photo] || []) {
    const n = `${id}-r${defs.childNodes.length}`, copie = photo(s.photo, L, H);
    copie.setAttribute("transform", `translate(${-dx * e} ${-dy * e})`);
    defs.append(trait("filter", {id: `${n}f`, x: "-50%", y: "-50%", width: "200%", height: "200%"}, trait("feGaussianBlur", {stdDeviation: 4})),
      trait("mask", {id: n, maskUnits: "userSpaceOnUse", x: 0, y: 0, width: L, height: H}, trait("rect", {x: X(x), y: Y(y), width: l * e, height: h * e, rx: 8, fill: "#fff", filter: `url(#${n}f)`})));
    reelle.after(trait("g", {mask: `url(#${n})`}, copie, ombre ? trait("rect", {width: L, height: H, fill: "#141c3c", opacity: ombre}) : ""));
  }
  for (const [x, y, l, h, nom] of s.murs ?? []) mettre(
    trait("rect", {x: X(x), y: Y(y), width: nombre(l) * e, height: nombre(h) * e, fill: `url(#${id}-brique)`, stroke: "#2b1f1a", "stroke-width": 1.5}),
    s.decor === "facade" ? trait("rect", {x: X(x) - 2, y: Y(y) - 2, width: nombre(l) * e + 4, height: 6, rx: 1, fill: "#b79a86"}) : null,
    nom ? texteSvg(nom, X(nombre(x) + nombre(l) / 2), Y(nombre(y) + nombre(h) / 2) + 4, {class: "t doux"}) : null);
  for (const [ton, x, y, r, nom] of s.zones ?? []) mettre(
    trait("circle", {cx: X(x), cy: Y(y), r: nombre(r) * e, fill: COULEURS[ton] ?? COULEURS.neutre, "fill-opacity": .2, stroke: COULEURS[ton] ?? COULEURS.neutre, "stroke-width": 2, "stroke-dasharray": "5 4"}),
    nom ? texteSvg(nom, X(x), Y(y) + nombre(r) * e + 15) : null);
  for (const [x1, y1, x2, y2, nom] of s.barres ?? []) mettre(
    trait("line", {x1: X(x1), y1: Y(y1), x2: X(x2), y2: Y(y2), stroke: "#6fd6f2", "stroke-width": 8, "stroke-linecap": "round"}),
    nom ? texteSvg(nom, (X(x1) + X(x2)) / 2, Math.max(Y(y1), Y(y2)) + 18) : null);
  for (const [genre, ...p] of s.fleches ?? []) {
    const tir = genre.startsWith("tir"), qui = tir ? genre.slice(4) || "toi" : genre, c = COULEURS[qui] ?? COULEURS.neutre;
    const pts = []; for (let i = 0; i + 1 < p.length; i += 2) pts.push(`${X(p[i])},${Y(p[i + 1])}`);
    mettre(trait("polyline", {points: pts.join(" "), class: "contour", fill: "none"}),
      trait("polyline", {points: pts.join(" "), fill: "none", stroke: c, "stroke-width": tir ? 2.5 : 4, "stroke-linejoin": "round", "stroke-linecap": "round",
        "stroke-dasharray": tir ? "2 7" : null, "marker-end": `url(#${id}-${COULEURS[qui] ? qui : "neutre"})`}));
  }
  let a = 0, n = 0;
  const pions = (s.pions ?? []).map(([genre, x, y, nom, taille, vie]) => ({genre, nom, vie, x: X(x), y: Y(y), r: (nombre(taille) || 1) * (vue ? 16 : 21)}));
  if (vue) {
    const heros = pions.filter(p => p.genre !== "image" && !p.genre.startsWith("sbires"));
    ecarter(heros, 33);
    if (!s.ton) for (const p of heros) for (const q of poses) {  // un héros ne cache pas une structure
      const dx = p.x - q.x || .01, dy = p.y - q.y || .01, d = Math.hypot(dx, dy), mini = q.r + p.r + 1;
      if (p.genre !== "toi" && d < mini) { p.x = q.x + dx * mini / d; p.y = q.y + dy * mini / d; }
    }
    if (!s.ton) ecarter(heros, 33);
  }
  for (const {genre, nom, vie, x: px, y: py, r} of pions) {
    if (genre === "?") { mettre(trait("rect", {x: px - 13, y: py - 13, width: 26, height: 26, rx: 5, fill: "#2a1f1d", stroke: COULEURS.ennemi, "stroke-width": 2, "stroke-dasharray": "4 3"}), texteSvg("?", px, py + 7, {class: "t gros"})); continue; }
    if (genre === "image" && Object.hasOwn(PHOTOS, nom)) {
      const decoupe = `${id}-p${dessin.childNodes.length}`, g = trait("svg", {x: px - r, y: py - r, width: 2 * r, height: 2 * r, viewBox: "0 0 100 100"}, photo(nom, 100, 100, true));
      defs.append(trait("clipPath", {id: decoupe}, trait("circle", {cx: px, cy: py, r})));
      mettre(trait("g", {"clip-path": `url(#${decoupe})`}, g), trait("circle", {cx: px, cy: py, r, fill: "none", stroke: "#f0eadc", "stroke-width": 2})); continue;
    }
    if (genre === "image") {
      mettre(vignetteSvg(ctx.icones?.[nom] ?? imageDuJeu(nom), px, py, 2 * r)); continue;
    }
    if (genre.startsWith("sbire")) {
      const c = genre === "sbires" ? COULEURS.allie : COULEURS.ennemi;
      for (const [dx, dy] of (genre === "sbire_e" ? [[0, 0]] : vue ? [[-9, 5], [9, 5], [0, -8]] : [[-14, 8], [14, 8], [0, -12]])) mettre(trait("circle", {cx: px + dx, cy: py + dy, r: vue ? 7.5 : 12, fill: "#10171a", stroke: c, "stroke-width": 2}),
        vignetteSvg(imageDuJeu("sbire"), px + dx, py + dy, vue ? 12 : 19));
      continue;
    }
    if (genre === "depart") {  // où tu étais avant de bouger
      const decoupe = `${id}-p${dessin.childNodes.length}`;
      defs.append(trait("clipPath", {id: decoupe}, trait("circle", {cx: px, cy: py, r})));
      mettre(vignetteSvg(ctx.portraits?.[ctx.heros], px, py, 2 * r, 2 * r, {"clip-path": `url(#${decoupe})`, opacity: .4}), trait("circle", {cx: px, cy: py, r, fill: "none", stroke: COULEURS.toi, "stroke-width": 2, "stroke-dasharray": "4 4", opacity: .7})); continue;
    }
    const camp = genre === "toi" ? "toi" : genre === "allie" ? "allie" : "ennemi";
    const heros = camp === "toi" ? nom ?? ctx.heros : nom ?? (camp === "allie" ? ALLIES[a++ % 5] : ENNEMIS[n++ % 6]);
    // Les ennemis sont carrés, les alliés ronds : la couleur n'est jamais le seul repère.
    const forme = plus => camp === "ennemi" ? trait("rect", {x: px - r, y: py - r, width: 2 * r, height: 2 * r, rx: 4, ...plus}) : trait("circle", {cx: px, cy: py, r, ...plus});
    const decoupe = `${id}-p${dessin.childNodes.length}`;
    defs.append(trait("clipPath", {id: decoupe}, forme({})));
    mettre(forme({fill: "#4a6067"}), vignetteSvg(ctx.portraits?.[heros], px, py, 2 * r, 2 * r, {"clip-path": `url(#${decoupe})`}),
      forme({fill: "none", stroke: COULEURS[camp], "stroke-width": camp === "toi" ? 3.5 : 2.5}),
      null);
    if (camp === "toi") {  // dessous, sinon dessus, sinon à côté : jamais sur un autre dessin
      const gene = [...poses, ...(vue ? pions.filter(p => p.x !== px || p.y !== py) : [])], bas = Math.min(H - 4, py + r + 13);
      const [mx, my] = [[px, bas], [px, py - r - 6], [px + r + 15, py + 4], [px - r - 15, py + 4]].find(([x, y]) => y > 12 && !gene.some(p => Math.abs(p.x - x) < p.r + 11 && y > p.y - p.r - 1 && y - 10 < p.y + p.r)) ?? [px, bas];
      mots.push(texteSvg("TOI", mx, my, {class: "t toi"}));
    }
    if (vie != null) mettre(trait("rect", {x: px - 20, y: py - r - 13, width: 40, height: 8, rx: 2, fill: "#10171a", stroke: "#f0eadc", "stroke-width": 1}),
      trait("rect", {x: px - 19, y: py - r - 12, width: 38 * nombre(vie) / 100, height: 6, rx: 1, fill: camp === "ennemi" || vie < 35 ? COULEURS.ennemi : COULEURS.bien}));
  }
  for (const [x, y, nom] of s.numeros ?? []) mettre(
    trait("circle", {cx: X(x), cy: Y(y), r: 10, fill: COULEURS.toi}), texteSvg(nom, X(x), Y(y) + 5, {class: "t nuit"}));
  for (const [x, y, nom, ton] of s.textes ?? []) mettre(texteSvg(nom, X(x), libre(X(x), Y(y), nom.length * 3.3), {fill: COULEURS[ton] ?? null}));
  mettre(...mots);
  return svg;
}

const TONS = {mal: ["À éviter", "✗"], bien: ["À faire", "✓"]};
function legende(s) {
  const [mot, signe] = TONS[s.ton] ?? ["", ""];
  return el("figcaption", "", mot ? el("b", s.ton, `${signe} ${mot}`) : null, s.legende ? el("span", "", s.legende) : null);
}
// Un objet, un héros, ou une photo du jeu. « mort Haze » : son portrait éteint.
function icone(nom, ctx, taille = 44, large = false) {
  if (typeof nom === "object") return el("span", "case photo", scene({hauteur: 240, ...nom}, ctx));  // une petite scène en guise d'image
  if (Object.hasOwn(PHOTOS, nom)) {
    const l = 150, h = large ? 100 : 150;
    return el("span", large ? "case photo" : "case photo carree", trait("svg", {viewBox: `0 0 ${l} ${h}`, "aria-hidden": "true"}, photo(nom, l, h, !large)));
  }
  const signe = nom.startsWith("signe ") && SIGNES[nom.slice(6)];
  if (signe) return el("span", "case", trait("svg", {viewBox: "0 0 24 24", width: taille * .8, height: taille * .8, "aria-hidden": "true"}, trait("path", {d: signe[1], fill: signe[0]})));
  const mort = nom.startsWith("mort ");
  if (mort) nom = nom.slice(5);
  if (nom.endsWith("camp")) nom = "monstre";  // l'icône de la minimap serait minuscule
  const visage = ctx.portraits?.[nom], adresse = ctx.icones?.[nom] ?? imageDuJeu(nom) ?? visage;
  const i = image(adresse, nom === "coffre" ? 1.6 * taille : taille, "icone");  // le jeu l'entoure de beaucoup de vide
  return el("span", `case${visage ? " visage" : ""}${mort ? " eteint" : ""}`, i ?? "");
}

// Les deux scènes d'un conseil gardent le même décor ; d'un conseil à l'autre, il change.
const varier = (s, ctx, dessiner) => dessiner({...ctx, variante: ctx.variante ?? [...(s.scenes[0].legende ?? "")].reduce((n, c) => (n * 31 + c.charCodeAt(0)) % 997, 7)});
const GENRES = {
  // Une ou deux scènes côte à côte.
  scenes: (s, ctx) => el("div", "scenes", ...varier(s, ctx, c => s.scenes.map(x => el("figure", x.ton ?? "", scene(x, c), legende(x))))),
  // Un enchaînement : combo, liste à cocher, étapes.
  suite: (s, ctx) => el("ol", s.etapes.some(e => e[0].pions || Object.hasOwn(PHOTOS, e[0])) ? "suite imagee" : "suite", ...s.etapes.map(([nom, titre, texte, touche]) =>
    el("li", "", icone(nom, ctx, 64, true), el("b", "", titre), texte ? el("span", "", texte) : null, touche ? el("kbd", "", touche) : null))),
  // Les étapes d'un build.
  paliers: (s, ctx) => el("ol", "paliers", ...s.colonnes.map(([nom, objets, texte]) =>
    el("li", "", el("b", "", nom), ...objets.map(o => el("span", "objet", icone(o, ctx, 44), o)), el("small", "", texte)))),
  // Une ligne du temps, en minutes. « bandes » : les grandes périodes.
  frise: (s, ctx) => {
    const part = m => `${100 * Math.min(1, m / s.fin)}%`;
    const bandes = el("div", "bandes", ...(s.bandes ?? []).map(([de, a, nom]) => {
      const b = el("span", "", nom); b.style.left = part(de); b.style.width = `calc(${part(a - de)} - 3px)`; return b;
    }));
    const ligne = el("div", "ligne", ...s.moments.map(([minute, nom, texte]) => {
      const m = el("div", "moment", icone(nom, ctx, 40), el("b", "", minute >= 60 ? "" : `${Math.floor(minute)}:${String(Math.round(minute % 1 * 60)).padStart(2, "0")}`), el("span", "", texte));
      m.style.left = part(minute); return m;
    }));
    return el("div", "frise", bandes, ligne);
  },
  // Deux camps et leurs barres de vie.
  duel: (s, ctx) => el("div", "scenes", ...s.scenes.map(x => {
    const camp = (liste, nom) => el("div", `camp ${nom}`, ...liste.map(([heros, vie]) => {
      const barre = el("i", ""); barre.style.width = `${vie}%`;
      return el("div", heros === "toi" ? "combattant moi" : "combattant", image(ctx.portraits?.[heros === "toi" ? ctx.heros : heros], 52, ""), el("span", "vie", barre), el("small", "", `${vie} %`));
    }));
    return el("figure", x.ton ?? "", el("div", "duel", camp(x.nous, "nous"), el("b", "contre", x.signe ?? "contre"), camp(x.eux, "eux")), legende(x));
  })),
  // Problème, puis réponse.
  choix: (s, ctx) => el("div", "choix", ...s.lignes.map(([nom, si, reponse, alors]) => el("div", "", icone(nom, ctx, 34), el("span", "", si), el("i", "", "→"), icone(reponse, ctx, 44), el("b", "", alors)))),
  // Des crans pleins ou vides : endurance, recharges.
  jauge: (s, ctx) => el("div", "scenes", ...s.scenes.map(x => el("figure", x.ton ?? "", el("div", x.qui && x.qui !== "toi" ? "crans eux" : "crans", image(ctx.portraits?.[!x.qui || x.qui === "toi" ? ctx.heros : x.qui], 52, "portrait"), ...Array.from({length: x.total}, (_, i) => el("i", i < x.plein ? "plein" : ""))), legende(x)))),
};
// Les chaînes dont viennent les photos, avec un lien vers la vidéo.
function credits(s) {
  const noms = [...(s.scenes ?? []).map(x => x.photo), ...(s.etapes ?? []).map(e => e[0].photo ?? e[0]), ...(s.lignes ?? []).flatMap(e => [e[0], e[2]]), ...(s.moments ?? []).map(e => e[1])];
  const vues = [...new Map(noms.filter(n => n && Object.hasOwn(PHOTOS, n)).map(n => [PHOTOS[n][0], PHOTOS[n][5]]))];
  return vues.length ? el("p", "credits", vues.length > 1 ? "Images du jeu : " : "Image du jeu : ", ...vues.flatMap(([video, chaine], i) => {
    const a = el("a", "", vues.filter(v => v[1] === chaine).length > 1 ? `${chaine} (${1 + vues.slice(0, i).filter(v => v[1] === chaine).length})` : chaine); a.href = `https://www.youtube.com/watch?v=${video}`; a.target = "_blank"; a.rel = "noopener";
    return [i ? ", " : "", a];
  })) : null;
}
function schema(s, ctx) {
  try { return Object.hasOwn(GENRES, s?.type) ? el("div", "schema", GENRES[s.type](s, ctx), s.type !== "scenes" && s.type !== "duel" && s.type !== "jauge" && s.scenes ? GENRES.scenes(s, ctx) : null, credits(s)) : null; }
  catch (e) { console.warn("schéma illisible", e); return null; }  // le texte du conseil suffit
}
// Une petite image pour reconnaître un conseil replié : sa bonne scène, ou ses premières icônes.
function apercu(s, ctx) {
  try {
    if (s?.type === "scenes") return el("span", "apercu", ...varier(s, ctx, c => [scene(s.scenes.find(x => x.ton === "bien") ?? s.scenes[0], c)]));
    const noms = {suite: () => s.etapes.map(e => e[0]), frise: () => s.moments.map(e => e[1]), choix: () => s.lignes.map(e => e[2]), paliers: () => s.colonnes.flatMap(e => e[1]),
      duel: () => { const x = s.scenes.find(x => x.ton === "bien") ?? s.scenes[0]; return [...x.nous, ...x.eux].map(e => e[0] === "toi" ? ctx.heros : e[0]); }}[s?.type]?.();
    const petite = noms?.findLast(n => typeof n === "object" && n && (n.pions?.length || n.fleches));  // une étape dessinée : elle remplit la vignette
    if (petite) return el("span", "apercu", scene(petite, ctx));
    return noms ? el("span", "apercu", ...noms.slice(0, 4).map(n => icone(n, ctx, noms.length > 3 ? 30 : 36))) : s?.type === "jauge" ? el("span", "apercu", GENRES.jauge({scenes: [{...s.scenes[0], legende: "", ton: null}]}, ctx)) : null;
  } catch { return null; }
}
