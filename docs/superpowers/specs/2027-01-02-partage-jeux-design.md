# Site de partage de jeux

## But

Partager mes propres jeux avec mes amis par un simple lien, et recevoir des
fichiers d'eux de la même façon. Le tout gratuit, sur mon propre site.

## Ce que fait le site

### Ma page (protégée par un mot de passe)

```
 Mes fichiers                          3,1 Go sur 9 Go
 ------------------------------------------------------
 [ Glisse un fichier ici, ou choisis-le ]

 mon-jeu.zip     420 Mo   s'efface dans 12 jours
   [Copier le lien] [Remplacer] [Garder] [Supprimer]

 Liens de dépôt                        [Créer un lien]
 Léa             2 fichiers reçus
   [Copier le lien] [Voir les fichiers] [Couper]
```

- Envoyer un fichier donne un lien à copier.
- **Remplacer** met une nouvelle version derrière le même lien.
- **Garder** annule l'effacement automatique.
- Une barre montre l'avancement de l'envoi.

### La page de mes amis

Nom du fichier, taille, date de mise à jour, bouton « Télécharger ». Pas de
compte. Si le lien n'existe plus, la page le dit clairement.

### La page de dépôt

L'ami choisit ses fichiers et les envoie. Il ne voit ni mes fichiers ni ceux
des autres. Moi seul vois ce qui est arrivé. Un lien coupé refuse les nouveaux
envois ; les fichiers déjà reçus restent chez moi.

## Règles

- 2 Go au maximum par fichier, 9 Go au total, envois en cours compris. Au-delà,
  l'envoi est refusé avec un message qui dit pourquoi.
- Un fichier s'efface 30 jours après son envoi ou son remplacement, sauf s'il
  est marqué « garder ».
- Les liens sont impossibles à deviner, mais quiconque a le lien peut
  télécharger.
- Pendant un remplacement, l'ancienne et la nouvelle version comptent toutes les
  deux dans les 9 Go. L'ancienne reste téléchargeable jusqu'à la fin de l'envoi,
  et un envoi raté ne l'abîme pas.

## Hors du projet

- Pas de comptes pour les amis, pas de dossiers, pas d'historique des versions.
- Pas de jeux du commerce ni de fichiers que je n'ai pas le droit de distribuer.

## Ce qui serait un échec

- Recevoir une facture.
- Qu'un inconnu puisse lister, envoyer ou supprimer des fichiers sans lien.
- Qu'un ami doive créer un compte ou installer quelque chose.

## Approches étudiées

1. **Un site sur Cloudflare (retenue).** Gratuit jusqu'à 10 Go, téléchargements
   non facturés, toujours en ligne, et le compte existe déjà.
2. **Mon ordinateur comme stockage.** Bien plus de place, mais il doit rester
   allumé et le débit dépend de ma connexion.
3. **Google Drive ou SwissTransfer.** Rien à construire, mais ce n'est pas mon
   site ni mes règles.

## Choix techniques (pris par Claude, à corriger si besoin)

- Un seul Worker Cloudflare nommé `partage`, code dans `partage/`, à l'adresse
  `partage.powder-ski.workers.dev`. Compte Cloudflare actuel.
- Fichiers dans un espace R2 privé (stockage Standard). Liste des fichiers et
  des liens dans une base D1.
- Envoi découpé en morceaux de moins de 100 Mo (limite de Cloudflare par
  requête), avec nouvel essai automatique d'un morceau raté.
- La place est réservée au début de l'envoi, en une seule opération, pour que
  deux envois simultanés ne dépassent pas 9 Go.
- Un lien de dépôt accepte 3 Go au total, pour qu'un seul ami ne remplisse pas
  tout.
- Téléchargement reprenable après une coupure. Les fichiers sont toujours
  téléchargés, jamais ouverts comme une page du site.
- Mot de passe enregistré comme secret dans Cloudflare, jamais dans le dépôt ni
  dans la discussion. Essais limités, session par cookie sécurisé.
- Un nettoyage quotidien efface les fichiers expirés et les envois abandonnés
  depuis plus de 24 heures.
- Site en français, utilisable sur téléphone.

## À savoir

- Windows peut afficher un avertissement au lancement d'un `.exe` non signé. Le
  site n'y peut rien ; mieux vaut partager un `.zip` et prévenir ses amis.
- Le stockage R2 doit être activé dans Cloudflare avant la mise en ligne.
