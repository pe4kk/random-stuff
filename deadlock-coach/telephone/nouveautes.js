// L'onglet « Nouveautés » et la partie rejouée. Il vient après les scripts d'Unlock et réutilise leurs éléments.
{
  const rubriquesDuPC = rubriques, conseilsDuPC = conseils, ouvrirDuPC = ouvrir, dessiner = actualiser;
  rubriques = () => [{nom: "nouveautes", titre: "Nouveautés"}, ...rubriquesDuPC().filter(o => !PUBLIQUE || !o.attendu).map(o => PUBLIQUE && o.nom === "parties" ? {...o, titre: "Exemple"} : o)];
  conseils = (d, o) => o.nom === "nouveautes" ? page(d) : conseilsDuPC(d, o);
  ouvrir = nom => { ouvrirDuPC(nom); barreDeDemo(); };

  const date = j => { const d = new Date(`${j}T12:00:00`), s = d.toLocaleDateString("fr-FR", {weekday: "long", day: "numeric", month: "long"}); return s[0].toUpperCase() + s.slice(1); };
  const regle = titre => etat.onglets.flatMap(o => o.regles.map(r => ({o, r}))).find(x => x.r.titre === titre);
  const dehors = (adresse, ...contenu) => { const a = el("a", "", ...contenu); a.href = adresse; a.target = "_blank"; a.rel = "noopener"; return a; };

  // La partie la plus parlante : celle où la même cause de mort revient le plus.
  function exemple() {
    return etat.parties.map(p => ({p, r: p.comptee && revient(p.morts)})).filter(x => x.r?.conseil).sort((a, b) => b.r.n - a.r.n)[0];
  }
  function ouvrirPartie(id) {
    aller("parties");
    const d = [...document.querySelectorAll("details.rangee")].find(e => e.dataset.id === String(id));
    if (d) { d.open = true; d.remplir(); }
    (d ?? $("derniere")).scrollIntoView({block: "start", behavior: "instant"});
  }
  async function rejouer(n) {
    demo = n || Number(PUBLIQUE); retour = null;
    await dessiner();
    aller(n ? "parties" : "nouveautes"); enHaut(0);
    if (n) $("suivante")?.focus({preventScroll: true});
  }
  function barreDeDemo() {
    $("demo")?.remove();
    if (demo) { $("message").textContent = PUBLIQUE && ouvert !== "parties" ? "" : "Démonstration"; }
    if (!demo || ouvert !== "parties") return;
    const total = rejouee.morts.length, b = el("section", "demo", el("p", "", el("b", "", `Mort ${demo} sur ${total}. `), PUBLIQUE ? "Une partie inventée, pour montrer ce qu'Unlock affiche." : "C'est une de tes vraies parties, rejouée comme si tu y étais."),
      el("div", "", demo < total ? Object.assign(bouton("principal", () => rejouer(demo + 1), "Mort suivante"), {id: "suivante"}) : Object.assign(bouton("principal", () => rejouer(1), "Revoir du début"), {id: "suivante"}),
        bouton("second", () => rejouer(0), PUBLIQUE ? "Accueil" : "Quitter")));
    b.id = "demo"; $("direct").before(b);
  }

  const carte = (dessin, titre, texte, action) => bouton("aller", action, dessin, el("span", "", el("b", "", titre), el("small", "", texte)));
  function versRegle(titre, texte) {
    const x = regle(titre);
    if (!x) return null;
    const lien = versConseil(x.o.nom, titre);
    return carte(apercu(x.r.schema, contexte(x.o.heros ? x.o.titre : monHeros(), x.r.icones)), titre, texte, lien.onclick);
  }
  function videos(d) {
    const v = new Map();
    for (const r of d.onglets.flatMap(o => o.regles)) for (const id of new Set(r.sources.map(s => s.video))) {
      const s = r.sources.find(s => s.video === id), e = v.get(id) ?? {titre: s.titre, n: 0}; e.n++; v.set(id, e);
    }
    return [...v].sort((a, b) => b[1].n - a[1].n);
  }

  function page(d) {
    const j = d.journal, n = d.onglets.reduce((n, o) => n + o.regles.length, 0), vues = videos(d), x = exemple(), heros = monHeros();
    const tete = el("header", "bandeau heros accroche", image(d.images.fonds?.[heros], null, "fond"), image(d.images.cartes?.[heros], null, "affiche"),
      el("div", "", el("h1", "", j.titre), el("p", "", `${n} conseils illustrés, tirés de ${vues.length} vidéos.${PUBLIQUE ? "" : ` ${d.nombre} de tes parties analysées.`}`),
        el("div", "choix", bouton("principal", () => rejouer(1), "Rejouer une partie en direct"), PUBLIQUE ? bouton("second", () => { aller("lane"); enHaut(0); }, "Voir les conseils") : bouton("second", () => aller("parties"), "Voir mes parties"))));
    const cartes = [
      x && carte(portrait(x.p.heros, 84), `${x.r.n} morts sur ${x.p.morts.length} ${x.r.mot}`, `Ta partie de ${jour(x.p)}, expliquée mort par mort`, () => { ouvrirPartie(x.p.id); }),
      ...j.a_voir.map(([titre, texte]) => versRegle(titre, texte)),
      d.images.cartes?.Violet && carte(portrait("Violet", 84), "La page Violet", PUBLIQUE ? "Ses conseils et un enchaînement" : "Ses conseils, un enchaînement et tes chiffres", () => { aller(d.onglets.find(o => o.titre === "Violet")?.nom ?? "attendu-Violet"); enHaut(0); })].filter(Boolean);
    return [tete,
      el("h2", "", "À regarder en premier"), el("div", "cartes", ...cartes),
      ...(PUBLIQUE ? [] : [el("h2", "", "La fenêtre qui s'affiche à chaque mort"),
      el("section", "tuile large popup", Object.assign(el("img", ""), {src: "popup.webp", width: 430, height: 265, alt: "Exemple de fenêtre : tué par Nurse Harrow, seul contre 2 chez eux, avec le conseil et la carte"}), el("p", "", j.popup))]),
      el("h2", "", "Ce qui a été fait"),
      ...j.jours.map(q => el("section", "tuile large journee", el("h3", "", date(q.jour)), el("p", "note", q.resume), el("ul", "", ...q.points.map(([gras, suite]) => el("li", "", el("b", "", `${gras} : `), suite))))),
      el("h2", "", "Les vidéos regardées"),
      el("section", "tuile large vues", ...vues.map(([id, v]) => dehors(`https://www.youtube.com/watch?v=${encodeURIComponent(id)}`, image(`https://i.ytimg.com/vi/${encodeURIComponent(id)}/mqdefault.jpg`, null, ""), el("span", "", el("b", "", v.titre), el("small", "", `${pluriel(v.n, "conseil")}`)))),
        el("p", "note", `${d.file ?? j.file} autres vidéos attendent, dont 5 d'average. Unlock en regarde chaque jour.`)),
      el("h2", "", "Les notes des deux critiques"),
      el("section", "tuile large notes", ...j.notes.map(([qui, avant, apres]) => { const i = el("i", "toi"), a = el("em", ""); i.style.width = `${apres * 10}%`; a.style.left = `${avant * 10}%`;
        return el("div", "", el("h4", "", qui), el("div", "", el("span", "piste", i, a), el("b", "", `${apres.toLocaleString("fr-FR")} / 10`)), el("small", "", `au départ : ${avant.toLocaleString("fr-FR", {minimumFractionDigits: 1})}`)); }), el("p", "note", j.reserve)),
      el("h2", "", "Pour commencer sur le PC"),
      el("section", "tuile large", el("ol", "retour-pc", ...j.retour.map(([gras, suite]) => el("li", "", el("b", "", `${gras} : `), suite)))),
      el("h2", "", "La suite"),
      el("section", "tuile large", el("ul", "", ...j.suite.map(([gras, suite]) => el("li", "", el("b", "", `${gras} : `), suite))))];
  }
  $("logo").onclick = e => { e.preventDefault(); retour = null; aller("nouveautes"); enHaut(0); };
  $("retour").onclick = () => { const vers = retour?.ouvert; revenir(); history.replaceState(null, "", `#/${encodeURIComponent(vers)}`); };
  $("retour").firstElementChild.textContent = "← Retour";
  if (PUBLIQUE) document.body.classList.add("publique");
  pret();
}
