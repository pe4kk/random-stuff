# Coach Deadlock

Cherche des vidéos YouTube, les fait regarder par Gemini (image et son) et en tire
10 règles par héros, chacune avec un lien vers la minute exacte. Gratuit, analyse
hors partie uniquement : rien ne touche au jeu.

## Installation (Windows)

1. Installe Python 3.11 ou plus depuis <https://www.python.org/downloads/>.
2. Copie `cles.exemple.toml` sous le nom `cles.toml`.
3. **Clé Gemini (obligatoire)** : crée-la sur <https://aistudio.google.com/apikey>,
   dans un projet **sans facturation**, et colle-la dans `cles.toml`.
4. **Clé YouTube (recommandée)** : sur <https://console.cloud.google.com>, cherche
   « YouTube Data API v3 », clique sur Activer, puis Identifiants > Créer > Clé API.
   Sans elle, le programme ne suit que les `chaines` et `videos` de `config.toml`.
5. Ouvre un terminal dans ce dossier :

```
py coach.py verifier
py coach.py nourrir
```

6. Double-clique sur `installer.bat` : le programme se nourrira seul chaque jour à 12 h 10.
   Pour arrêter : `schtasks /Delete /TN DeadlockCoach`.

Ne publie jamais `cles.toml`. Il est ignoré par git.

## Utilisation

- **Règles** : `donnees/regles/paradox.md` et `violet.md`, mises à jour après chaque passage.
- **Diagnostic** : note tes morts dans `morts.txt`, une par ligne, puis
  `py coach.py diagnostic Paradox morts.txt`.
- **Suivi** : `py coach.py etat`, et `donnees/journal.txt` pour les passages automatiques.

## Comment ça marche

1. Recherche par héros et chaînes suivies, puis tri (durée, vues, âge, coachings d'abord).
2. Gemini regarde la vidéo entière à 1 image par seconde et rédige des fiches.
3. Les passages d'action sont revus à 5 images par seconde. Si l'image contredit la
   fiche, elle est jetée.
4. Les fiches semblables sont fusionnées. Les conseils de build expirent après 60 jours.

## Limites

- L'IA peut mal comprendre un combat : ouvre le lien avant d'adopter une règle.
- Les quotas gratuits de Google changent. Quand ils sont atteints, le programme
  s'arrête et reprend au passage suivant.
- En version gratuite, Google peut réutiliser ce qui est envoyé, dont tes notes de parties.

Tests : `py -m unittest`
