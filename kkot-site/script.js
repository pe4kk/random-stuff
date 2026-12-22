{
const $ = s => document.querySelector(s), $$ = s => [...document.querySelectorAll(s)];
const val = n => $(`[name=${n}]:checked`).value;

/* ---- À tenir à jour par la boutique ---- */
// Horaires par jour (0 = dimanche), en minutes depuis minuit.
const H = { 4: [690, 1170], 5: [690, 1170], 6: [660, 1080] };
// Période aux horaires particuliers : remplace le statut calculé, dates comprises.
const AVIS = { du: '2026-12-22', au: '2026-12-24', court: 'Horaires de Noël', long: 'Du 22 au 24 décembre, horaires et retraits de Noël sont annoncés dans les stories de <a href="https://www.instagram.com/kkot.paris/">@kkot.paris</a>.' };
const TONS = {
  blanc: { nom: 'Blanc et crème', c: ['#ffffff', '#fbf8ee', '#e9edcf', '#8fa35a'], txt: 'en blanc et crème', fl: 'callas, orchidées, hortensias' },
  feu: { nom: 'Rouge et orangé', c: ['#f08a2c', '#c5461c', '#8f1626', '#f3b4c4'], txt: 'dans les tons rouge et orangé', fl: 'callas, célosies, nérines' },
  rose: { nom: 'Rose et pêche', c: ['#d0629a', '#f0a9b4', '#edc7a4', '#7f1a34'], txt: 'dans les tons rose et pêche', fl: 'dahlias, callas, amarante' },
  prune: { nom: 'Prune et vert', c: ['#5a1a38', '#a81a22', '#8757a8', '#3a6a34'], txt: 'dans les tons prune et vert', fl: 'orchidées, anthuriums, ail d’ornement' },
};
const MOIS = [
  ['Mimosa', '미모사', 'mimosa', 'Vaporisez les pompons pour qu’ils restent duveteux.'],
  ['Anémone', '아네모네', 'anemone', 'Elle s’ouvre le jour et se referme la nuit.'],
  ['Jacinthe', '히아신스', 'hiasinseu', 'Un fond d’eau suffit, et son parfum remplit la pièce.'],
  ['Pavot d’Islande', '꽃양귀비', 'kkot-yanggwibi', 'Choisissez-le en bouton, il éclot en un jour ou deux.'],
  ['Pivoine', '작약', 'jakyak', 'Recoupez la tige en biais tous les deux jours.'],
  ['Iris', '붓꽃', 'butkkot, « fleur pinceau »', 'Retirez la fleur fanée, une autre suit souvent.'],
  ['Hortensia', '수국', 'suguk', 'S’il fane, plongez la tête dans l’eau : il repart souvent.'],
  ['Tournesol', '해바라기', 'haebaragi', 'Il boit beaucoup : vérifiez l’eau chaque matin.'],
  ['Dahlia', '달리아', 'dallia', 'Changez l’eau tous les jours, il y est sensible.'],
  ['Célosie', '맨드라미', 'maendeurami', 'Son velours sèche très bien, tête en bas.'],
  ['Nérine', '네리네', 'nerine', 'Les boutons s’ouvrent l’un après l’autre, deux semaines durant.'],
  ['Amaryllis', '아마릴리스', 'amarilliseu', 'Tige creuse et fleurs lourdes : prenez un vase haut.'],
];
const ATELIERS = [
  ['Cours d’une journée', 'Un sujet, un bouquet à emporter. Par exemple, réussir un centre de table.', 'un cours d’une journée'],
  ['Cycle de cinq séances', 'Bouquet champêtre, composition en vase, couronne de fleurs : les techniques une à une.', 'le cycle de cinq séances'],
  ['Atelier enfants', 'Les mêmes fleurs, à hauteur de petites mains.', 'un atelier pour enfants'],
  ['En groupe', 'Entre amis, en équipe ou pour une marque, autour de la même table.', 'un atelier en groupe'],
];
/* ---------------------------------------- */

const JOURS = ['dimanche', 'lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi'];
const NM = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];
const heure = m => `${m / 60 | 0} h${m % 60 ? ' ' + String(m % 60).padStart(2, '0') : ''}`;
// Heure de Paris, où que soit le visiteur.
const paris = () => new Date(new Date().toLocaleString('en-US', { timeZone: 'Europe/Paris' }));
const iso = d => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
const plus = (d, n) => new Date(d.getFullYear(), d.getMonth(), d.getDate() + n);
function ferie(d) {
  const a = d.getFullYear(), k = `${d.getDate()}/${d.getMonth() + 1}`;
  if (['1/1', '1/5', '8/5', '14/7', '15/8', '1/11', '11/11', '25/12'].includes(k)) return true;
  const g = a % 19, c = a / 100 | 0, h = (c - (c / 4 | 0) - ((8 * c + 13) / 25 | 0) + 19 * g + 15) % 30, i = h - (h / 28 | 0) * (1 - (29 / (h + 1) | 0) * ((21 - g) / 11 | 0));
  const j = (a + (a / 4 | 0) + i + 2 - c + (c / 4 | 0)) % 7, l = i - j, m = 3 + ((l + 40) / 44 | 0), paq = new Date(a, m - 1, l + 28 - 31 * (m / 4 | 0));
  return [1, 39, 50].some(n => +plus(paq, n) === +plus(d, 0));
}
const ouvert = d => H[d.getDay()] && !ferie(d);

function etat() {
  const n = paris(), m = n.getHours() * 60 + n.getMinutes(), h = ouvert(n) && H[n.getDay()], on = h && m >= h[0] && m < h[1];
  let t, i = 0;
  if (on) t = `Ouvert jusqu’à ${heure(h[1])}`;
  else {
    if (!(h && m < h[0])) do i++; while (!ouvert(plus(n, i)));
    const d = plus(n, i), q = i === 0 ? 'aujourd’hui' : i === 1 ? 'demain' : i < 7 ? JOURS[d.getDay()] : `${JOURS[d.getDay()]} ${d.getDate()} ${NM[d.getMonth()]}`;
    t = `Ouvre ${q} à ${heure(H[d.getDay()][0])}`;
  }
  const j = iso(n), noel = j >= AVIS.du && j <= AVIS.au;
  $('#avis').hidden = !noel; if (noel) $('#avis').innerHTML = AVIS.long;
  $('[data-etat]').textContent = noel ? AVIS.court : t; $('.etat').classList.toggle('on', !!on); $('.etat').classList.toggle('noel', noel);
  $('[data-long]').textContent = noel ? AVIS.court + '.' : on ? t + '.' : `${ferie(n) ? 'Jour férié. ' : 'Fermé pour le moment. '}${t}.`;
}
etat(); setInterval(etat, 60000);
$('#heures tbody').innerHTML = [1, 2, 3, 4, 5, 6, 0].map(j => `<tr${paris().getDay() === j ? ' class="auj"' : ''}><td>${JOURS[j][0].toUpperCase() + JOURS[j].slice(1)}</td><td>${H[j] ? H[j].map(heure).join(' – ') : 'Fermé'}</td></tr>`).join('');

/* Menu mobile */
const menu = o => { $('#nav').classList.toggle('ouvre', o); $('#menu').setAttribute('aria-expanded', o); };
$('#menu').onclick = () => menu(!$('#nav').classList.contains('ouvre'));
$('#nav').onclick = () => menu(false);
addEventListener('keydown', e => { if (e.key === 'Escape') menu(false); });

/* Compositeur de bouquet */
$('#tons').innerHTML = Object.entries(TONS).map(([k, t], i) => `<label><input type="radio" name="ton" id="t-${k}" value="${k}"${i ? '' : ' checked'}><span>${t.c.map(c => `<i style="background:${c}"></i>`).join('')}</span>${t.nom}</label>`).join('');
const jours = [];
for (let i = 0; jours.length < 5; i++) {
  const n = paris(), d = plus(n, i);
  if (ouvert(d) && (i || n.getHours() * 60 + n.getMinutes() < H[d.getDay()][1] - 60)) jours.push(d);
}
const dit = d => `${JOURS[d.getDay()]} ${d.getDate() === 1 ? '1er' : d.getDate()} ${NM[d.getMonth()]}`;
$('#jours').innerHTML = jours.map((d, i) => `<label><input type="radio" name="jour" id="j-${i}" value="${i}"${i ? '' : ' checked'}><span>${dit(d)}</span></label>`).join('') + '<label><input type="radio" name="jour" id="j-x" value="x"><span>Autre date</span></label>';
$('#date').min = iso(paris());

const vues = {};
function montre(cle) {
  const s = $('#scene');
  if (!vues[cle]) { const im = vues[cle] = new Image(); im.alt = ''; im.src = `images/bouquet-${cle}.webp`; s.append(im); im.offsetWidth; }
  for (const k in vues) vues[k].classList.toggle('on', k === cle);
}
function bouquet() {
  const st = val('style'), ton = TONS[val('ton')], mode = val('mode'), j = val('jour');
  montre(`${val('ton')}-${st}`);
  const leg = `<span>${ton.nom} : </span>${ton.fl}`;
  $('#legende').innerHTML = leg; $('#scene').setAttribute('aria-label', 'Aperçu du bouquet : ' + $('#legende').textContent);
  $('#autre').hidden = j !== 'x'; $('#ladr').hidden = mode !== 'livraison';
  let q = '', note = '';
  if (j === 'x') {
    const [a, m, k] = $('#date').value.split('-').map(Number), d = a > 2000 && new Date(a, m - 1, k);
    if (d) {
      q = ` pour le ${dit(d)}`;
      if (d < plus(paris(), 0)) note = 'Cette date est déjà passée.';
      else if (!ouvert(d)) note = `La boutique est fermée ${ferie(d) ? 'ce jour férié' : 'le ' + JOURS[d.getDay()]}. Vérifiez avec elle avant d’envoyer.`;
    }
  } else q = ` pour le ${dit(jours[j])}`;
  $('#nj').textContent = note;
  const occ = $('#occ').value, bud = $('#bud').value, cp = $('#cp').value.trim(), nom = $('#nom').value.trim(), mot = $('#mot').value.trim();
  $('#lb').textContent = `Bonjour, je voudrais ${st === 'offrir' ? 'un bouquet à offrir' : 'une composition pour un vase'}, ${ton.txt}${q}${occ ? `. C’est pour ${occ}` : ''}. ` +
    (bud > 0 ? `Mon budget est d’environ ${bud} €. ` : 'Pouvez-vous m’indiquer un prix ? ') +
    (mode === 'retrait' ? 'Je passerai le chercher à l’atelier. ' : `Est-il possible de le livrer${cp ? ` au ${cp}` : ''} ? `) +
    (mot ? `Sur la carte : « ${mot} ». ` : '') + `Merci !${nom ? ' ' + nom : ''}`;
}
for (const e of ['input', 'change']) $('#fb').addEventListener(e, bouquet);
bouquet();

/* Ateliers */
let np = 1;
$('#formats').innerHTML = ATELIERS.map((a, i) => `<label><input type="radio" name="atelier" id="a-${i}" value="${i}"${i ? '' : ' checked'}><b>${a[0]}</b><small>${a[1]}</small></label>`).join('');
function atelier() {
  $('#pers').textContent = np; $('#moins').disabled = np < 2; $('#plus').disabled = np > 19;
  const nom = $('#noma').value.trim();
  $('#la').textContent = `Bonjour, je voudrais des renseignements sur ${ATELIERS[val('atelier')][2]}, pour ${np} personne${np > 1 ? 's' : ''}, plutôt ${val('quand')}. Quelles sont les prochaines dates et le tarif ? Merci !${nom ? ' ' + nom : ''}`;
}
$('#moins').onclick = () => { np--; atelier(); }; $('#plus').onclick = () => { np++; atelier(); };
$('#ateliers').addEventListener('input', atelier); atelier();
for (const f of ['#fb', '#fa']) $(f).addEventListener('submit', e => e.preventDefault());

$$('[data-copie]').forEach(b => b.onclick = async () => {
  const p = $('#' + b.dataset.copie), note = b.closest('.lettre').querySelector('[role=status]');
  try { await navigator.clipboard.writeText(p.textContent); note.textContent = 'Demande copiée. Collez-la dans un message à @kkot.paris.'; }
  catch { getSelection().selectAllChildren(p); note.textContent = 'Le texte est sélectionné : copiez-le, puis collez-le dans votre message.'; }
});

/* Mur des saisons */
const mur = $('#mur'), m0 = paris().getMonth();
mur.innerHTML = MOIS.map(([n, ko, rom, t], i) => `<li${i === m0 ? ' class="la"' : ''}><img src="images/mois-${String(i + 1).padStart(2, '0')}.webp" alt="${n} dans un vase en céramique, posé dans une niche" width="720" height="1080"${Math.abs(i - m0) > 3 ? ' loading="lazy"' : ''}><div><time>${NM[i][0].toUpperCase() + NM[i].slice(1)}${i === m0 ? ', en ce moment' : ''}</time><h3>${n}</h3><span><span lang="ko">${ko}</span> ${rom}</span><p>${t}</p></div></li>`).join('');
const pas = () => mur.children[0].getBoundingClientRect().width;
const bouts = () => { $('#prec').disabled = mur.scrollLeft < 4; $('#suiv').disabled = mur.scrollLeft > mur.scrollWidth - mur.clientWidth - 4; };
mur.scrollLeft = pas() * (m0 + .5) - mur.clientWidth / 2;
const va = s => mur.scrollBy({ left: s * pas() * Math.max(1, Math.floor(mur.clientWidth / pas()) - 1), behavior: matchMedia('(prefers-reduced-motion:reduce)').matches ? 'auto' : 'smooth' });
$('#prec').onclick = () => va(-1); $('#suiv').onclick = () => va(1);
mur.addEventListener('scroll', bouts, { passive: true }); addEventListener('resize', bouts); bouts();
}

// Apparition douce au défilement
if ('IntersectionObserver' in window && !matchMedia('(prefers-reduced-motion:reduce)').matches) {
  const io = new IntersectionObserver(l => l.forEach(e => { if (e.isIntersecting) { e.target.classList.add('vu'); io.unobserve(e.target); } }), { rootMargin: '0px 0px -8% 0px' });
  document.querySelectorAll('.vide>*, .tete, .mur, .piece, .mariages>*, .venir>*').forEach(e => { if (e.getBoundingClientRect().top > innerHeight) { e.classList.add('rv'); io.observe(e); } });
}
