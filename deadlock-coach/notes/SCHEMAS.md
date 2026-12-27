# Écrire un conseil complet

Chaque conseil de `notes/regles/*.json` a, en plus du texte, ces champs. Aucun ne demande de code.

- `groupe` : l'intertitre sous lequel il est rangé dans l'onglet. Réutilise ceux qui existent.
- `quand` (facultatif) : les morts auxquelles il répond. La liste des faits est dans `FAITS`, en haut de `moteur.py`.
- `schema` : le dessin. Il doit montrer ce que dit le texte, et rien de plus.

Dans `sources`, ajoute `quoi` à chaque passage : ce qu'on y voit, en deux à cinq mots, sans majuscule ni point
(`{"titre": …, "video": …, "seconde": 520, "quoi": "un part, l'autre tient"}`). La page l'affiche à côté du minutage.

`python3 regles.py` refuse un conseil mal écrit. Un test refuse un conseil sans schéma ni groupe.

## quand

```json
"quand": [{"chez_eux": true, "allies": [0, 0], "ennemis": [2, null]}, {"tueur": ["Ivy"], "minute": [8, null]}]
```

Chaque accolade est un cas où tout doit être vrai ; un seul cas suffit. Nombre : `[minimum, maximum]`, `null` = sans
limite. Le conseil le plus utile est celui qui corrige l'erreur principale (`pour`) et décrit précisément la situation.
Sans fait mesurable (une parade ratée, par exemple), n'écris pas `quand`.

## schema

| `type` | Pour montrer | Champs |
|---|---|---|
| `scenes` | où se placer, où aller | `scenes` : une ou deux scènes, trois pour un avant / après |
| `suite` | un enchaînement | `etapes` : `[image, titre, précision, touche]`, 3 ou 4. `image` peut être une petite scène : `{"photo": …, "pions": …, "fleches": …}`, pions en taille 1.5. `scenes` peut s'ajouter dessous |
| `frise` | des horaires | `fin` (minutes), `bandes` : `[de, à, nom]`, `moments` : `[minute, image, texte]` |
| `duel` | un rapport de force | `scenes` : `{ton, legende, nous: [[héros, vie %]], eux: […]}` ; `"toi"` pour le joueur |
| `choix` | quel objet acheter | `lignes` : `[image, problème, objet, réponse]` |
| `paliers` | un build | `colonnes` : `[nom, [objets], texte]` |
| `jauge` | l'endurance, les charges | `scenes` : `{ton, legende, total, plein, qui}` ; `qui` : un héros ennemi |

Une image est le nom anglais exact d'un objet, d'une compétence ou d'un héros, ou un mot de `JEU` dans
`interface/schemas.js` (`sbire`, `orbe`, `guardian`, `walker`, `shrine`, `patron`, `rejuvenator`, `urne`…).

### Une scène

`ton` vaut `mal` ou `bien` (toujours dans cet ordre), `legende` tient en une phrase courte. Celle de `mal` décrit la
faute (« Tu avances alors que 4 ennemis ont disparu »), jamais le bon geste : lue vite, elle dirait le contraire.

Avec `vue: [x, y, largeur]`, c'est la vraie carte du jeu, de 0 à 1. Ta base est en bas, la leur en haut. Repères :

| | lane jaune | lane bleue | lane verte |
|---|---|---|---|
| Ton Walker | 0.21, 0.72 | 0.44, 0.66 | 0.76, 0.74 |
| Ton Guardian | 0.12, 0.59 | 0.50, 0.58 | 0.83, 0.59 |
| Leur Guardian | 0.17, 0.41 | 0.50, 0.42 | 0.88, 0.41 |
| Leur Walker | 0.25, 0.27 | 0.56, 0.34 | 0.80, 0.28 |

Patrons : 0.44, 0.87 (toi) et 0.56, 0.13 (eux). `calques` : `lanes`, `structures` (par défaut), `camps`, `caisses`,
`boutiques`, `soins`, `bonus`, `urne`.

Sans `vue`, la scène mesure 100 sur 70. Préfère une vraie image du jeu : `photo` vaut un nom de `PHOTOS`, dans
`interface/schemas.js` (`pont`, `fosse`, `toit`, `égouts`, `vague`, `couloir`, `angle`, `taxi`, `avenue`, `rue`, `mur`, `poussee`…, deux conseils au plus par photo). Pose les pions sur
les vrais personnages et les flèches le long du sol. Pour en ajouter une, choisis une des trois vues que YouTube sert pour
chaque vidéo (`maxres1` à `maxres3`), avec sa chaîne, et cadre-la sans webcam ni minimap. L'image reste chez YouTube, elle
n'est jamais copiée dans le dépôt, et sa source s'affiche toute seule sous le schéma. Ces noms marchent aussi comme images
d'une `suite`, d'un `choix` ou d'une `frise`. `"mort Haze"` éteint le portrait d'un héros.

Sur la carte, `tombees` : `[[x, y]]` barre une structure déjà détruite. Sans photo, `decor` : `rue` (par défaut), `facade` (vue de côté) ou `dessus`.

- `pions` : `["toi" | "allie" | "ennemi" | "sbires" | "sbires_e" | "sbire_e" | "?" | "image", x, y, nom, taille, vie]` (`vie` en % ajoute une barre). `"depart"` montre où tu étais avant de bouger
- `fleches` : `["toi" | "allie" | "ennemi", x1, y1, x2, y2, …]`. Trait plein : on se déplace. `"tir toi"`, en pointillé :
  on tire ou on lance une compétence
- `zones` : `[ton, x, y, rayon, nom]`, `murs` : `[x, y, largeur, hauteur, nom]`, `barres` : `[x1, y1, x2, y2, nom]`
- `numeros` : `[x, y, n]`, `textes` : `[x, y, texte, ton]`

Une flèche s'arrête avant sa cible. Cinq ou six pions au plus. Regarde toujours le résultat avant de publier.
