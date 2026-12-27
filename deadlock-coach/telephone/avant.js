// Sur le téléphone, il n'y a pas d'Unlock qui tourne : la page lit des fichiers posés à côté d'elle.
// Ce script passe avant ceux d'Unlock, qui restent identiques à ceux du PC.
// La page publique (index.html, sur GitHub) n'a aucune partie réelle : elle rejoue un exemple, et ses images restent chez Valve et YouTube.
const PUBLIQUE = document.documentElement.hasAttribute("data-publique");
const FICHIERS = PUBLIQUE ? ["telephone/public.json", "telephone/exemple.json", "telephone/vide.json", "telephone/journal.json"]
  : ["etat.json", "direct.json", "images.json", "journal.json"];
const IMAGES_LOCALES = {};
const locale = u => IMAGES_LOCALES[u] ? `i/${IMAGES_LOCALES[u]}` : u;
{
  const poser = Element.prototype.setAttribute, src = Object.getOwnPropertyDescriptor(HTMLImageElement.prototype, "src");
  Element.prototype.setAttribute = function (k, v) { return poser.call(this, k, k === "href" && this.localName === "image" ? locale(v) : v); };
  Object.defineProperty(HTMLImageElement.prototype, "src", {...src, set(v) { src.set.call(this, locale(v)); }});
}
// Le direct rejoué : combien de morts sont déjà arrivées. 0 : pas de démonstration.
let demo = PUBLIQUE ? 1 : 0, rejouee = null, lue = null;
let pret; const prete = new Promise(ok => { pret = ok; });
const vraiFetch = window.fetch.bind(window), vraiIntervalle = window.setInterval.bind(window);
async function lire(fichier) { const r = await vraiFetch(fichier); if (!r.ok) throw new Error(`${fichier} : ${r.status}`); return r.json(); }
window.fetch = async (u, ...reste) => {
  if (u !== "/etat.json") return vraiFetch(u, ...reste);
  await prete;
  lue ??= (async () => {
    const [d, direct, images, journal] = await Promise.all(FICHIERS.map(lire));
    Object.assign(IMAGES_LOCALES, images); rejouee = direct;
    return {...d, journal};
  })();
  const d = await lue;
  return {json: async () => demo ? {...d, direct: {...rejouee, morts: rejouee.morts.slice(0, demo)}} : d};
};
window.setInterval = (f, ...a) => f.name === "actualiser" ? 0 : vraiIntervalle(f, ...a);  // rien ne change tout seul ici
// La page peut être affichée dans un cadre qui refuse de toucher à l'historique : la navigation doit marcher quand même.
for (const k of ["pushState", "replaceState"]) {
  const vrai = history[k].bind(history);
  history[k] = (...a) => { try { vrai(...a); } catch { /* tant pis pour l'adresse */ } };
}
if (!location.hash) history.replaceState(null, "", "#/nouveautes");
