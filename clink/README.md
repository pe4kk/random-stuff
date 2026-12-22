# Clink

Application web d'échecs gratuite, en français. On joue contre huit bots, d'environ 400 à plus de
3000 Elo, sur ordinateur ou mobile. Tout se passe dans le navigateur : aucun serveur, aucun compte.

## Lancer l'application

1. Installe [Node.js](https://nodejs.org/fr) version 24 (LTS). La version 22.12 ou plus convient aussi.
2. Ouvre un terminal dans ce dossier `clink`.
3. Installe les bibliothèques, une seule fois :

   ```bash
   npm install
   ```

4. Démarre l'application :

   ```bash
   npm run dev
   ```

5. Ouvre l'adresse affichée, en général <http://localhost:5173>. `Ctrl + C` arrête tout.

Pour l'essayer sur ton téléphone, connecté au même Wi-Fi, lance `npm run dev -- --host` et ouvre
l'adresse « Network » affichée.

## Autres commandes

| Commande | Effet |
| --- | --- |
| `npm test` | Tests des règles, du moteur et des bots |
| `npm run test:e2e` | Tests dans un vrai navigateur (faire `npx playwright install chromium` une fois avant) |
| `npm run test:niveaux` | Tournoi entre bots pour vérifier l'ordre des niveaux (plusieurs minutes) |
| `npm run build` | Crée le site prêt à publier dans `dist/` |

## Organisation du code

| Dossier | Rôle |
| --- | --- |
| `src/core/` | Règles et déroulement d'une partie. Aucune interface, aucun moteur. |
| `src/engine/` | Dialogue avec Stockfish dans un Web Worker |
| `src/bots/` | Profils des bots et choix de leurs coups |
| `src/opponents/` | Interface `Opponent` : tout ce qui peut répondre à un coup |
| `src/ui/` | Écrans, échiquier, pièces |

Prévu pour la suite, mais pas encore codé :

- **Historique** : une partie (`Game`) est une simple donnée, exportable en PGN avec `toPgn`.
- **Jeu en ligne** : il suffira d'une nouvelle implémentation de `Opponent`.
- **Explications par IA** : elles pourront lire la partie et les résultats de `Engine`.

## Niveau des bots

- **Sous 1320** : Stockfish propose plusieurs coups et le bot en choisit un, parfois mauvais. Les
  Elo affichés sont des estimations, jamais mesurées contre des humains.
- **De 1320 à 2500** : force réglée par Stockfish (`UCI_LimitStrength` et `UCI_Elo`). Le style vient
  des débuts favoris du bot, puis Stockfish joue seul.
- **Abysse** : aucune limite de force, environ 1,5 seconde de réflexion par coup.

## Licences

Clink est distribué sous GPL-3.0 (voir `LICENSE`), car il embarque Stockfish.js, lui-même sous
GPL-3.0. Si tu publies le site, tu dois donc rendre son code source accessible.

chess.js : BSD-2-Clause. React : MIT. Police Gabarito : OFL-1.1. Pièces et personnages : créés pour Clink.
