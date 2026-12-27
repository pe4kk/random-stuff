# La version téléphone

La vraie page d'Unlock, avec un onglet « Nouveautés » et une partie rejouée mort par mort. C'est une photo : rien n'y est en direct.

- `construire.py --public` : la page publique, <https://pe4kk.github.io/unlock/>. Elle réécrit `index.html` et `public.json`, sans aucune partie réelle ni image du jeu. À relancer après chaque changement des conseils, puis à envoyer sur `main`.
- `exemple.json` : la partie inventée qu'elle rejoue.
- `construire.py <données> <sortie>` prépare tous les fichiers. `<données>` contient `etat.json`, `direct.json` et `popup.webp`. Ce sont des parties réelles : jamais dans le dépôt.
- Les conseils sont relus dans `notes/regles` à chaque construction.
- `journal.json` : ce qui a été fait, jour par jour. Le plus récent en premier.
- Pour une mise à jour, seuls les fichiers modifiés sont à renvoyer : souvent `etat.json`, `journal.json`, `images.json` et les nouvelles images.
