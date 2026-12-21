# Les Arcs Ski (Godot, style à facettes)

Ski libre et slalom chronométré à **Arc 1600** : vrai relief IGN taillé en facettes, pistes, remontées et bâtiments aux
positions réelles, 48 600 sapins relevés un par un, montagnes jusqu'au Mont Blanc. Le relief affiché est aussi celui de la physique.

## Lancer le jeu sur ton PC

1. Télécharge **Godot 4.5.1** (version standard, pas « .NET ») : https://godotengine.org/download/archive/4.5.1-stable/
   C'est un seul fichier à dézipper, aucune installation.
2. Récupère le dossier `arcs-godot` du dépôt (branche `claude/peaceful-mendel-tc9l3w`) :
   sur GitHub, bouton **Code → Download ZIP**, puis dézippe.
3. Lance Godot → **Importer** → choisis `arcs-godot/project.godot` → **Importer et modifier**.
   La première ouverture importe les fichiers (1 minute).
4. Appuie sur **F5** (ou le bouton ▶ en haut à droite) pour jouer.

Place nécessaire : environ 0,5 Go (Godot + projet + fichiers importés).

## Commandes

| Action | Clavier / souris | Manette |
|---|---|---|
| Tourner | ← → (ou Q, D) | stick gauche |
| Schuss / pousser sur les bâtons | ↑ (ou Z) | gâchette droite |
| Freiner (chasse-neige) | ↓ (ou S) | gâchette gauche ou B |
| Sauter (maintenir puis relâcher) | Espace | A |
| Recommencer au dernier sommet | R | X |
| Revenir sur la piste | T | LB |
| Caméra (proche, large, première personne) | C | Y |
| Regarder autour | clic droit maintenu | stick droit |
| Zoom | molette | |
| Plan des pistes (clic sur un sommet : s'y rendre) | M | Select |
| Couper / remettre le son | N | |
| Plein écran / fenêtre | F11 | |
| Menu | Échap | Start |

## Données et licences

- Relief : © IGN (RGE ALTI®) ; massifs lointains : Copernicus GLO-30 © DLR e.V. 2010-2014 et © Airbus Defence and Space GmbH 2014-2018, fourni dans le cadre de COPERNICUS par l'Union européenne et l'ESA.
- Pistes, remontées, bâtiments : © contributeurs OpenStreetMap (ODbL).
- Sapins, rochers, remontées, matériel de ski : modélisés pour ce jeu dans Blender (`tools/make_nature.py`, `make_station.py`, `make_outfit.py`).
- Police : Barlow Condensed (OFL, `fonts/OFL.txt`).
- Sons : synthétisés par `tools/make_sounds.py` (aucun enregistrement tiers).
- Personnage : MakeHuman / MPFB2 (assets système CC0), généré par `tools/make_human.py`, habillé par `tools/make_outfit.py` (Blender 4.2).

## Pour le développement

- `tools/prepare.py` régénère `data/` ; `tools/make_lowpoly_terrain.py` taille le relief en facettes ; `tools/place_rocks.py` pose les rochers.
- Capture : `godot --path . -- --shot=out.png --sim=25 --route=Belvédère,Cachette --vmax=70` (`--profil` : coût par famille d'objets).
- Essai du slalom par le pilote automatique : `godot --headless --path . -- --sim=300 --log=1 --slalom=1 --vmax=65`.
