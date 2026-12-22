# Site KKOT (proposition)

Site vitrine pour KKOT, fleuriste de style coréen et français, 25 rue Claude Rodier (ancienne rue Rodier), Paris 9e.
Ouvrir `index.html` dans un navigateur suffit : ni installation ni serveur.

## Mettre à jour

Tout ce qui change se trouve en haut de `script.js` : horaires (`H`), couleurs de bouquet (`TONS`), fleurs du mois (`MOIS`), ateliers (`ATELIERS`) et période exceptionnelle (`AVIS`, réglée sur Noël : du 22 au 24 décembre). Le statut « Ouvert / Ouvre jeudi » se calcule à l'heure de Paris et tient compte des jours fériés.

La page est un seul mur : même fond partout, deux colonnes égales et même espace entre les parties. Ces réglages sont en haut de `style.css` (`--mur`, `--g`, `--gap`, `--v`). Une photo ajoutée doit avoir un fond proche de `--mur`, ou une niche en arche, pour se fondre dans la page.

Les demandes de bouquet et d'atelier ne sont pas envoyées par le site : il rédige le message, que le client copie, puis colle sur Instagram ou lit au téléphone.

## À valider par la boutique avant toute mise en ligne

- Horaires : jeudi et vendredi 11 h 30 – 19 h 30, samedi 11 h – 18 h (PagesJaunes, novembre 2026, et Mappy). Un article de mars 2025 en donnait de plus larges.
- Dates et heures de retrait de Noël : la story « 22-24 décembre » n'était pas lisible en détail sur la capture reçue, et son année n'est pas certaine. Le site y renvoie sans donner d'heure ; vider `AVIS` ou changer ses dates si elle est ancienne.
- Logo : redessiné d'après la photo de profil Instagram, à remplacer par le fichier d'origine.
- Téléphone : 01 42 96 00 09 (PagesJaunes).
- Livraison, formules d'abonnement, ateliers et prix : aucun tarif publié n'a été trouvé, le site n'en affiche donc pas.
- Fleurs de saison et conseils d'entretien : proposés à titre indicatif.
- La citation de Jiwon Kang est retraduite de la version anglaise de son entretien.
- Retirer `<meta name="robots" content="noindex">` et la mention « non officielle » du pied de page.

## Sources

- [Le Nouveau Neuf, mars 2025](https://lenouveauneuf.fr/portraits/kkot_fleuriste_rue_rodier/2025/03/28/)
- [Entretien Nad Yut](https://www.nadyut.com/en/pages/interview-popup-kkot)
- [PagesJaunes](https://www.pagesjaunes.fr/pros/63432517), [Mappy](https://fr.mappy.com/poi/6711d29e0f088b61b77c6229), [Instagram](https://www.instagram.com/kkot.paris/) (deux captures d'écran, décembre 2026 : logo, couleurs, fleurs, emballage, adresse)
- Plan : © les contributeurs d'OpenStreetMap (ODbL)

Images : créations 3D réalisées pour ce projet avec Blender (textures Poly Haven, CC0). Polices Hahmlet et Instrument Sans, licence OFL (voir `fonts/`).
