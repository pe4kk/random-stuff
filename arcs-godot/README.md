# Les Arcs Ski (Godot, style à facettes)

Ski libre et slalom chronométré aux **Arcs** (Arc 1600, 1800, 1950, 2000, Villaroger et l'Aiguille Rouge à 3 226 m ; 8 × 8 km) : vrai relief IGN taillé en facettes, pistes, remontées et bâtiments aux
positions réelles, 116 000 sapins relevés un par un, montagnes jusqu'au Mont Blanc. Le relief affiché est aussi celui de la physique.

## Lancer le jeu sur ton PC

1. Télécharge **Godot 4.5.1 ou plus récent** (version standard, pas « .NET ») : https://godotengine.org/download/archive/4.5.1-stable/
   C'est un seul fichier à dézipper, aucune installation.
2. Récupère le dossier `arcs-godot` du dépôt (branche `claude/peaceful-mendel-tc9l3w`) :
   sur GitHub, bouton **Code → Download ZIP**, puis dézippe.
3. Lance Godot → **Importer** → choisis `arcs-godot/project.godot` → **Importer et modifier**.
   La première ouverture importe les fichiers (1 minute).
4. Appuie sur **F5** (ou le bouton ▶ en haut à droite) pour jouer.

Place nécessaire : environ 1 Go (Godot + projet + fichiers importés).

## Ambiances

Menu → Réglages → Lumière : **Grand bleu**, **Heure dorée** (par défaut), **Crépuscule** ou **Mer de nuages**.

Menu → Réglages → Sapins : six choix (« Variés » par défaut : quatre espèces mélangées).

## Commandes

| Action | Clavier / souris | Manette |
|---|---|---|
| Tourner | ← → (ou Q, D) | stick gauche |
| Schuss / pousser sur les bâtons | ↑ (ou Z) | gâchette droite |
| Freiner (chasse-neige) | ↓ (ou S) | gâchette gauche ou B |
| Sauter (maintenir puis relâcher) | Espace | A |
| Recommencer d'en haut (dernier départ choisi) | R | X |
| Revenir sur la piste | T | LB |
| Caméra (proche, large, première personne) | C | Y |
| Regarder autour | clic droit maintenu | stick droit |
| Zoom | molette | |
| Plan des pistes (clic n'importe où : partir de là) | M | Select |
| Prendre la remontée (au pied) | E | RB |
| Couper / remettre le son | N | |
| Plein écran / fenêtre | F11 | |
| Menu | Échap | Start |

## Explorer

- **119 lieux** à découvrir (sommets, cols, villages, refuges, trouvailles, secrets) et **624 étoiles** à ramasser, dans tout le domaine. Passer à côté suffit, rien n'interrompt la descente.
- Le point doré de la petite carte montre le lieu inconnu le plus proche ; sur le plan (M), un « ? » marque chaque lieu à trouver.
- Menu → **Carnet de découvertes** : le compte par secteur. Les étoiles débloquent des **tenues** (Réglages → Tenue).
- Réglages → **Sac à dos** (Oui/Non) et **Masque** (Or, Argent, Bleu glacier, Noir).
- Au pied d'une remontée, **E** (manette : RB) t'emmène en haut.
- **8 itinéraires hors-piste** chronométrés, balisés de fanions orange : Face est de l'Aiguille Rouge, Grand Col – La Gurraz, Combe du Mont de la Gurraz, Glacier de Turia, Col d'Entreporte, Combe des Frettes, Bois de Planchamp, Forêt de Pierre Grosse.

## Snowpark

À sa vraie place, au téléski Snow Park (Arc 1800) : plan (**M**), puis clic sur le rond blanc « Snow Park » ou n'importe où sur la ligne violette.
Trois lignes côte à côte : **bleue** à droite (sauts de 7 à 8 m, box), **rouge** au milieu (12 à 15 m), **noire** à gauche (17 à 20 m, longs rails).

- **Sauter plus haut** : maintenir Espace dans l'élan, relâcher sur la bande de couleur. En l'air, les figures habituelles.
- **Rails et box** : viser l'élan, le skieur se pose tout seul. ← → : skis en travers ; changer de côté : swap ; Espace : sauter du rail. Au bout, il se remet droit.
- Les points de tout le passage s'additionnent, avec un record.
- **Ralenti** sur les grosses figures (salto, plus d'un tour, ou presque un tour avec un grab), partout sur la montagne sauf en slalom. Réglages → « Ralenti des grosses figures ».

## Hors-piste

Près de 1000 sauts naturels (deux petits fanions orange à la lèvre), dans les couloirs en forêt et sur les pentes vierges (`tools/make_jumps.py`), et plus de 200 petits tremplins et des séries d'ondulations sur les pistes qui n'en avaient pas.
Frôler trois sapins ou plus à la suite rapporte des points de style. Le menu Échap montre tes médailles et tes exploits.

## Chrono

Chaque piste a une ligne verte peinte en haut et un damier en bas. Le chrono part et s'arrête tout seul ; le panneau en haut à
droite dit quelle piste est chronométrée, avec le record. Le jeu ne se met jamais en pause. Quitter la piste arrête le chrono.
Les 44 couloirs en forêt sont chronométrés aussi (fanions verts). Bronze, argent ou or par parcours, fantôme bleu de ton
record et fantôme à la couleur de la prochaine médaille. Une chute ajoute 3 s. R pendant la course ou juste après l'arrivée pour recommencer. Sur le plan (M), les losanges montrent les pistes
chronométrées, ton record et le temps à battre. Médailles : `tools/make_medals.py` ; défauts à ne pas revoir : `tests/defauts.gd`.

## Agrandir le terrain

Le terrain est cousu à partir de quatre zones de 4 km (`zones/A` à `D`). Pour une zone : `tools/fetch_zone.sh`, `build_zone.py`, `steepen`, `make_lowpoly_terrain`, `make_moguls`,
`place_rocks`, `make_glades`, `make_jumps`, `make_village` ; puis pour l'ensemble `stitch.py zones data`, `make_itineraires.py data` (une seule fois après `stitch.py`), `place_monde.gd` (lieux et étoiles), `bake_sun.py data`, `bake_glow.py data`, `make_map.py` et les médailles.

Le snowpark se pose en dernier : `make_parc.py data` (une seule fois sur un terrain sans parc ; `--plan` montre les vols sans rien écrire), puis `make_map.py`. Les formes des sauts sont dans `data/parc.json`, lues par `scripts/parc.gd` pour l'image et pour la glisse. Contrôle : `tests/banc.sh parc`.

## Données et licences

- Relief : © IGN (RGE ALTI®) ; massifs lointains : Copernicus GLO-30 © DLR e.V. 2010-2014 et © Airbus Defence and Space GmbH 2014-2018, fourni dans le cadre de COPERNICUS par l'Union européenne et l'ESA.
- Pistes, remontées, bâtiments : © contributeurs OpenStreetMap (ODbL).
- Sapins, rochers, remontées, matériel de ski : modélisés pour ce jeu dans Blender (`tools/make_nature.py`, `make_station.py`, `make_outfit.py`).
- Police : Barlow Condensed (OFL, `fonts/OFL.txt`).
- Sons : synthétisés par `tools/make_sounds.py` (aucun enregistrement tiers).
- Personnage : MakeHuman / MPFB2 (assets système CC0), généré par `tools/make_human.py`, habillé par `tools/tenue/` (tissus simulés dans Blender) puis `tools/make_outfit.py` ; tout est relancé par `tools/tenue/fabrique.sh`.
- Autres skieurs : même corps et mêmes vêtements que le joueur, allégés en 3 niveaux par `tools/bake_foule.gd` puis `tools/make_foule.py` (écrit `data/foule.bin` et les passagers assis `tools/assis.json`, repris par `tools/make_station.py`).

## Pour le développement

- `tools/prepare.py` régénère `data/` ; `tools/make_lowpoly_terrain.py` taille le relief en facettes ; `tools/place_rocks.py` pose les rochers et les bosquets d'altitude (les vrais sapins sont dans `data/trees.f32`, les ajoutés dans `data/groves.f32`).
- `tools/bake_sun.py` calcule les ombres des montagnes et des nuages pour chaque ambiance (à relancer si le relief change) ; `tools/bake_mains.gd` tire du skieur les mains de la vue « dans ses yeux ».
- Capture : `godot --path . -- --shot=out.png --sim=25 --route=Belvédère,Cachette --vmax=70` (`--mood=0|1|2` : ambiance ; `--profil=1 --frames=999` : triangles par famille d'objets ; `--mesure=1 --frames=999` : temps de rendu, `--sans=rochers` pour masquer une famille).
- Essai du slalom par le pilote automatique : `godot --headless --path . -- --sim=300 --log=1 --slalom=1 --vmax=65`.

**Tester la fluidité** (Réglages) : le jeu descend seul à cinq endroits, synchro verticale coupée, et donne images par seconde, pire centième, temps de la carte et du processeur (`scripts/bench.gd`).
