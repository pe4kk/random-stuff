# Unlock

> **Unlock a déménagé : <https://github.com/pe4kk/unlock>.** Ce dossier ne sert plus qu'à faire passer les anciennes
> installations au nouveau dépôt, avec « Mettre à jour ». Il ne changera plus.

Un coach gratuit pour Deadlock, qui tourne à côté du jeu. Il analyse tes parties tout seul, trouve ton point
faible, te fixe un objectif et apprend des vidéos YouTube. La suite prévue est dans [ROADMAP.md](ROADMAP.md).

**À voir en ligne, même sur téléphone : <https://pe4kk.github.io/unlock/>**

## Installation (Windows)

1. Installe [Python](https://www.python.org/downloads/) (3.11 ou plus).
2. [Télécharge Unlock](https://github.com/pe4kk/unlock/archive/refs/heads/main.zip) et décompresse-le.
3. Double-clique sur `installer.bat`. S'il demande une clé Gemini, colle celle que tu crées sur
   <https://aistudio.google.com/apikey>, dans un projet **sans facturation**.

C'est tout. Le coach démarre ensuite avec Windows, sans fenêtre. L'icône « Unlock » du
bureau ouvre la page. Le menu Démarrer permet de mettre à jour ou de désinstaller.

Tout est dans `C:\Users\<toi>\DeadlockCoach` : `programme` est remplacé à chaque mise à jour,
`donnees` (clé, règles, historique) ne l'est jamais. En cas de souci : `donnees\journal.txt`.

## Pendant la partie : une pop-up à chaque mort

Elle dit ce qui n'allait pas entre ta mort précédente et celle-ci : seul chez eux, en infériorité, souls
non dépensées, ultime gardé, farm trop lent, aucune structure frappée. Deux réglages, une seule fois :

1. Steam > clic droit sur Deadlock > Propriétés > Options de lancement : écris `-condebug`. Le jeu tient
   alors un journal, où Unlock lit le numéro de ta partie.
2. Dans Deadlock, options vidéo : choisis « fenêtré sans bordure ». Une pop-up ne s'affiche pas
   par-dessus le vrai plein écran.

À savoir :

- La pop-up arrive **environ 35 secondes après la mort** : c'est le retard de la diffusion spectateur. En
  début de partie tu auras déjà réapparu ; en fin de partie tu seras encore mort.
- Elle ne prend jamais la souris ni le clavier, et disparaît seule. Pour la couper ou la déplacer :
  `[direct]` dans `config.toml`.
- Une partie peut ne pas être diffusée. Elle est alors analysée après coup, comme d'habitude.
- Elle ne parle que de ce qui t'est déjà arrivé, jamais de la position actuelle des ennemis. Valve n'a pas
  publié de règle claire sur ce genre d'outil : à toi de voir si tu l'utilises en partie classée.

## Ce qu'il fait

- **Parties** : récupère ton historique, puis chaque nouvelle partie. Si l'une manque au bout de
  10 minutes, ouvre-la dans ton historique dans Deadlock.
- **Profil** : te compare à tes coéquipiers des mêmes parties, ce qui neutralise les victoires et
  les défaites. « Point faible » ou « point fort » veut dire que l'écart est net et régulier.
- **Revue** : pour chaque partie, dit ce qui a vraiment manqué et renvoie au conseil qui y répond.
- **Morts** : où, à combien contre combien, qui était autour, et la cause principale. Clique sur une mort pour zoomer.
- **Souls et dégâts** : d'où viennent tes souls, et quelles armes ou compétences t'ont fait le plus mal.
- **Onglets** : bien laner, macro, combats et tes héros. Tes 3 priorités d'abord, chaque conseil avec son schéma.
- **Défaites** : montre le moment où l'avance de souls a le plus chuté, et ce qui s'est passé.
- **Objectif** : un seul, sur 5 parties, calculé d'après tes habitudes.
- **Vidéos** : Gemini les regarde dans le cloud, sans ton PC, et prend des notes détaillées. Claude
  les trie et rédige les règles, que ton PC télécharge tout seul.

## Les vidéos, sans le PC

Une tâche planifiée réveille Claude une fois par jour. Il lance `python3 nuage.py`, lit les nouvelles
notes, puis met à jour les règles :

- `notes/videos/<id>.json` : tout ce que Gemini a noté dans une vidéo ;
- `notes/regles/` : les conseils par onglet (`lane`, `macro`, `combat`, puis un par héros). Les `.json`
  sont rédigés à la main et lus par la page du coach ; `python3 regles.py` en fait des `.md`, à lire
  sur téléphone. [notes/SCHEMAS.md](notes/SCHEMAS.md) explique comment dessiner un schéma et relier un conseil
  aux morts mesurées dans les parties (`moteur.py` fait le choix).

La clé Gemini est enregistrée dans les secrets réseau de l'environnement cloud, jamais dans ce dépôt.
Tant que ces règles n'existent pas, c'est le PC qui regarde les vidéos.

## Limites

- Les données ne montrent ni la visée, ni les compétences utilisées : un Swap raté ne se voit pas.
- Les positions sont recalées, mais restent fausses de plus de 35 m dans environ 5 % des cas.
- L'IA peut se tromper sur une vidéo : ouvre le lien avant d'adopter une règle.
- Quand le quota gratuit de Gemini est atteint, les statistiques continuent et l'IA reprend plus tard.

## Vie privée et sécurité

- Le coach ne modifie pas le jeu et ne lit pas sa mémoire. Pendant la partie, il lit seulement le
  journal du jeu et la diffusion spectateur.
- Les images viennent de deadlock-api.com et appartiennent à Valve. La police Barlow est libre (licence OFL).
- Les parties viennent de <https://deadlock-api.com>, un service communautaire indépendant de
  Valve : il reçoit l'identifiant de ton compte Steam et de tes parties, qui y sont publiques.
- Gemini reçoit les statistiques de tes dernières parties. En version gratuite, Google peut
  réutiliser ce qui lui est envoyé.
- Ta clé reste sur ton PC. Ne publie jamais `cles.toml`.
- « Mettre à jour » télécharge et exécute le code de ce dépôt GitHub : protège ton compte GitHub
  avec la double authentification.

## Réglages

`config.toml` : héros, chaînes et vidéos YouTube, limites. Une mise à jour le remplace.
Une clé `youtube` dans `donnees\cles.toml` permet de chercher au-delà des chaînes suivies
(<https://console.cloud.google.com>, « YouTube Data API v3 »).

Commandes utiles : `py coach.py verifier`, `py coach.py nourrir`, `py coach.py etat`.
Tests : `py -m unittest`.
