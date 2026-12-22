# Kinos 1.0 — direction artistique

Statut : validée le 22 décembre 2026. Plan du lot 1 :
`docs/superpowers/plans/2026-12-22-da-1-0-lot-1-matiere.md`.

Maquette de référence : `.superpowers/brainstorm/kinos-1-0/tour-4.html`
(locale, jamais versionnée : elle contient des affiches de films).

## But

Le verre actuel est jugé « pas mal », mais trop impersonnel hors des fiches et
trop défini : chaque choix est dans sa boîte. La 1.0 garde la structure
(bandeau, barre latérale, menu du haut) et change deux choses :

- **la couleur vient des films** : du bandeau, de la fiche, ou de la tuile
  survolée, jamais d'un gris posé par-dessus ;
- **l'accueil parle de la personne** : ses séances, ses notes, ses sorties.

Réussi si :

- aucune commande n'a de contour, et aucun sélecteur n'est dans un cadre ;
- aucun panneau opaque ne s'ouvre au milieu de l'écran ;
- aucune couleur diffuse n'est coupée net, où que soit la tuile ;
- tout reste atteignable aux flèches, avec un focus visible ;
- le texte garde un contraste d'au moins 4,5:1, même sur une image blanche ;
- le défilement de l'accueil n'est pas moins fluide qu'avant.

## Décisions prises avec l'utilisateur (22 décembre 2026)

- Base « Halo » (A), avec trois éléments du « Fil » (C). « En toutes lettres »
  (B) est écartée.
- Au survol, seule la tuile diffuse sa couleur. La page ne change jamais.
- « Votre fil » et « Continuer à regarder » sont deux rangées.
- Le comportement des séances sur la fiche est validé tel que maquetté.
- La critique Letterboxd s'ouvre toujours au clic.
- Tout ce qui s'ouvre prend le verre de la critique, plus transparent. Aucune
  fenêtre opaque.
- La barre du haut doit être discrète et garder la couleur du film.
- Aucune coupure de couleur, nulle part.

Proposé dans la maquette, sans objection de l'utilisateur, à confirmer à la
relecture : bibliothèque sur fond noir, image des genres tirée de ses notes,
rangée « Vos préférés », fenêtres longues centrées.

## Hors de ce chantier

- Le mode salon : il aura sa maquette.
- Les tickets (matières, recto-verso, 5/5, partage), le Wrapped, l'intro et le
  logo ne changent pas.
- La couche données ne change pas, sauf ce qui est écrit ici.

## 1. La matière

### Le verre

Un seul verre pour tout ce qui flotte : bouton retour d'une fiche défilée,
menus, panneaux, critique. Il est flou, sans contour, sans
liseré, sans lueur. Il respecte les couleurs sombres et moyennes, et ne calme
que les zones claires : c'est ce qui garde la teinte tout en rendant le texte
lisible.

- Flou de 26, puis plafond des clairs à environ 37 % par canal. Dans Flutter :
  `ImageFilter.compose` d'un flou et d'un `ColorFilter` en `BlendMode.darken`
  avec un gris fixe. Pas de shader : il faudrait Impeller, absent de certaines
  de nos plateformes.
- Un panneau ajoute un voile sombre de 22 % et une ombre portée.
- Rayon : 30 pour un panneau, gélule pour une commande.
- Contraste élevé demandé par le système : fond opaque, comme aujourd'hui.

`FrostedSurface` est dans 26 fichiers. Il prend le nouveau verre, lecteur
compris.

### Les commandes

Une seule forme, la gélule, et une seule hauteur (46 à l'échelle de la
maquette, à rapporter aux jetons de densité). Bord net, sans trait.

| État | Aspect |
|---|---|
| Repos | voile blanc à 11 % |
| Survol | voile dans la teinte claire du film, halo court |
| Choix actif | gélule dans la teinte ; les autres choix n'ont aucune forme |
| Principale (Lire) | pleine, dans la teinte claire, halo court |
| Focus | blanche, texte noir, anneau blanc net et halo |

- Le focus l'emporte toujours sur le survol.
- Dans la barre du haut défilée et la barre latérale, le choix actif éclaircit
  ce qui passe dessous. Jamais un gris posé dessus, ni la couleur d'un film
  sorti de l'écran.
- Hors d'une page teintée, la teinte claire est le blanc.
- Une action destructrice est le seul bouton rouge.

`FilterButton`, `GlassTabs` et les boutons de verre prennent ces états. Les
contours, liserés, points de brillance et croissants de `MaterialLight`
disparaissent des commandes et des panneaux.

### Le halo

La tuile survolée ou focalisée diffuse les couleurs de son affiche, chacune du
côté où elle se trouve. Le halo passe derrière toutes les tuiles de la rangée.
Au clavier s'ajoutent un bord blanc net et sa brillance : on distingue toujours
survol et focus.

- Source : une très petite version de l'affiche, étirée et floutée, calculée au
  premier survol puis gardée. Rien n'est calculé pour les tuiles au repos.
- Une affiche presque noire reçoit un peu de sa couleur dominante.
- Une seule tuile est allumée à la fois ; entrée et sortie en fondu.
- L'écart entre les jaquettes double (24 au lieu de 12) pour le laisser passer.
- Réduction des animations : le halo apparaît sans fondu.

### Aucune coupure de couleur

Une couleur diffuse (halo, teinte de page, maillage, ombre) s'éteint toujours
d'elle-même. Elle n'est jamais tranchée par le bord d'une rangée, d'un
défilement ou d'une section.

- Le halo est peint par une couche qui entoure la rangée et son titre, hors du
  défilement : le bord du défilement ne peut pas le couper. Il ne capte ni le
  clic ni le survol.
- Les titres de rangée restent au-dessus du halo.
- Aux bords gauche et droit d'une rangée, un fondu, jamais une coupe.
- Un dégradé de page finit exactement sur la couleur qui suit.
- Un test de rendu allume la première, une médiane et la dernière tuile de
  chaque sorte de rangée, et vérifie qu'aucune marche de couleur n'apparaît
  sur les bords de la rangée.

## 2. La navigation

- Les deux barres sont celles de la direction A (demande de l'utilisateur
  pendant le lot 2) : onglets alignés sur les titres de la page, K seul dans le
  coin, pages centrées sur la hauteur de la fenêtre, sans séparateurs. La page
  ouverte se lit à une lueur diffuse dans la teinte du film, neutre une fois
  l'image sortie de l'écran.
- En haut de page : ni capsule ni fond.
- Dans le coin, un seul voile : celui de gauche s'efface sous celui du haut. Ils
  ne s'additionnent jamais.
- Au-delà d'environ 50 pixels, l'ombre du haut se renforce, sur toute la
  largeur, sans verre ni forme (demande de l'utilisateur, 22 décembre). Pleine
  jusque sous le texte des onglets : un titre qui passe dessous s'y éteint. Le
  bouton retour d'une fiche garde son verre.
- La barre latérale repliée n'a pas de fond. Dépliée, elle se pose sur le verre,
  car ses libellés couvrent le contenu. Son contenu et le rôle du K ne changent
  pas.
- Le menu du profil et les résultats de la recherche prennent le verre.
- Tant que l'image du film est à l'écran, le K (ou le mot, barre dépliée) prend
  le dégradé des lettres de l'intro dans la teinte du film, éclairci autant
  qu'il faut pour rester lisible, avec une lumière très légère derrière lui : la
  retenue du clap de l'intro, immobile (`MarkLight`). Blanc sinon.
- Au défilement, la flèche de retour se place sous le K, jamais à sa hauteur.
- « Gérer les serveurs » est dans le menu du profil même avec un seul serveur.
- L'option « s'efface en descendant » de la maquette n'est pas retenue.

## 3. L'accueil

Ordre : bandeau, « Continuer à regarder », « Votre fil », « Après … », puis les
rangées d'aujourd'hui, dont « Genres ». Les rangées restent réglables et
réordonnables comme maintenant.

### Votre fil

Une rangée qui s'ouvre sur « Aujourd'hui », avec les séances passées à gauche et
les sorties suivies à droite.

- **À gauche** : les 20 dernières séances datées du journal, en tickets (ceux de
  l'historique, avec tous leurs gestes), à la hauteur des affiches, avec la date
  et la note dessous. Plusieurs épisodes d'une même série le même jour font un
  seul ticket. Les titres sans date de visionnage n'y sont pas.
- **« Aujourd'hui »** : un trait fin qui s'éteint à ses deux bouts, sa date sur la
  ligne des autres. La rangée s'ouvre toujours sur un ticket entier.
- **À droite** : les 20 prochaines sorties attendues (suivis, films de la
  watchlist Letterboxd pas encore sortis, Radarr et Sonarr), en affiches, avec la
  date et « au cinéma », « premier épisode », etc., ou le nom de la personne
  suivie. Ses films annoncés sans date ferment la rangée (« Date à venir »),
  deux par personne, avec affiche seulement. À moins de cinq, les grandes
  sorties complètent, marquées « grande sortie ». Vide si Prochainement est
  désactivé.
- **Au clic** : un ticket s'ouvre en grand, comme dans l'historique ; F ou le clic
  droit mènent à la fiche. Une sortie ouvre ce qu'ouvre Prochainement.
- **Profil neuf** : sans séance ni sortie, la rangée n'existe pas. Avec un seul
  des deux côtés, elle commence à « Aujourd'hui » ou s'y termine.
- La frise de Prochainement est relue au plus une fois par jour, vingt secondes
  après l'accueil. Un ticket n'est construit qu'à moins d'un écran de la vue.

### Après Collateral, noté 5 sur 5

Ce sont les rangées « Car vous avez aimé … » d'aujourd'hui. Le titre change
quand la personne a donné au moins 4 sur 5 à l'œuvre de départ. Sinon l'ancien
titre reste. Le calcul des goûts ne change pas.

### Genres

Tuiles larges, nom en grand en bas à gauche, halo au survol ; l'image avance
toujours un peu dans son cadre. Image : le titre du genre que la personne a le
mieux noté et qui a une image de fond, un titre différent par genre. À défaut,
le tirage actuel.

## 4. Découvrir et la bibliothèque

- **Découvrir** : « Tout, Films, Séries » devient trois choix sans cadre, à côté
  du titre. Les filtres s'ouvrent dans un menu ancré à leur bouton.
- **Bibliothèque** : fond noir, sans teinte. La couleur vient des affiches et de
  leur halo. « Tous, Non vus, Vus » : trois choix sans cadre. « Filtres » ouvre
  le panneau de verre sous son bouton : une ligne par filtre avec sa valeur,
  chacune ouvre sa page.

## 5. La page d'un genre

L'image vole de la tuile jusqu'au bandeau, comme aujourd'hui, et la page prend
sa teinte avant de revenir au noir. Nom du genre en très grand à la place d'un
logo, sans ligne de chiffres dessous (retirée à la demande de l'utilisateur).

Rangée ajoutée en premier : « Vos préférés », les titres du genre notés 4 ou
plus, à partir de quatre titres. Les autres rangées restent.

## 6. La fiche d'un film

Ordre : logo, informations, boutons, synopsis, pistes, amis Letterboxd, « Vos
séances », distribution. Une partie absente ne laisse pas de trou.

- **Synopsis** : l'image commence plus à droite, pour rester lisible sur un film
  clair.
- **Amis** : photos, notes et repère de critique comme aujourd'hui.
- **Critique** : elle naît de la photo, se referme dedans, ← et → passent à la
  suivante, Échap ferme. Texte plus grand, auteur et note sur une ligne, puis la
  date et les mentions « j'aime ». Le voile des spoilers reste.
- **Vos séances** : la pile garde sa place et son dépliage. Fermée, ses
  informations sont à droite (date, lieu, note, critique) ; au survol ou au
  focus, le texte s'efface, puis les tickets s'étalent à sa place. Au-delà de
  trois séances, « et 2 autres ».
  Fermée, la pile ne montre jamais plus de trois tickets : au-delà, elle
  recouvrait son texte. Étalés, ils se resserrent pour tenir dans la fenêtre.

La teinte des fiches (bridée ou vive) reste un réglage.

### Studios et chaînes

Ouverts depuis les noms d'une fiche, la recherche et les suivis. En bandeau,
l'image du titre le plus connu ; sa teinte descend comme sur un genre. Le logo,
en clair, tient lieu de titre, sur un voile de la teinte partant du coin bas
gauche. Puis « Suivre », les sorties à venir, la bibliothèque et le catalogue.
Sans Seerr, le nom d'un studio ouvre la bibliothèque filtrée sur lui.

## 7. Menus, confirmations et fenêtres

### Un seul panneau

Le panneau s'ouvre là où l'action est demandée : à la souris pour un clic droit,
sous le bouton pour un menu, sur la tuile au clavier. Un sous-menu, un choix de
collection, une création ou une confirmation sont des **pages de ce panneau** :
il change de taille et son contenu glisse. Jamais une fenêtre sur une autre.

- En tête d'une page : petite image du titre, nom, ligne de contexte. C'est la
  disposition de la critique.
- « Annuler », « Retour » et la flèche gauche (sur une ligne de menu) reviennent
  à la page précédente, avec le focus sur la ligne quittée. Échap ferme tout et
  rend le focus à l'élément de départ.
- Une suppression place le focus sur « Annuler » et dit ce qui est effacé, pour
  qui, et ce qui reste.
- La page derrière n'est pas assombrie. Un clic à côté ferme le panneau ; si un
  texte a été saisi, il est gardé et le panneau reste ouvert.
- Le panneau ne sort jamais de la fenêtre. Trop haut, son contenu défile et ses
  actions restent visibles.

### Les fenêtres longues

Maquette validée le 22 décembre 2026. Identification Letterboxd, ajout d'un
serveur, AniList, demande Seerr, suivis, mise à jour, métadonnées, photo de
profil et formulaires des réglages ne tiennent pas à côté d'un bouton. Ils
gardent le centre de l'écran, page intacte derrière, dans le même verre
(`showKinosWindow`, cadre `KinosWindow`) : tête de page de la critique à la
place du bandeau d'image, contenu qui défile, pied toujours visible.

- Une fenêtre ouverte depuis une autre en devient une page. Échap revient à la
  précédente ; une réponse aussi.
- **Un choix dans une liste** (qualité, langue, dossier, étiquettes, pour)
  ouvre un petit menu sous sa ligne ; la fenêtre ne change pas. Échap ou la
  flèche gauche ne ferme que ce menu. Seule une vraie étape est une page.
- Champs, lignes et boutons en gélule, sans contour ; libellé au-dessus du
  champ. L'action principale, à droite, dit ce qu'elle fait.
- Aucun raccourci affiché.

Le tutoriel et les fenêtres héritées d'amont hors périmètre (livres, musique)
changent de matière seulement. Celles du lecteur sont à la section suivante.

### Le lecteur

Maquette `lecteur.html` validée le 22 décembre 2026, avec quatre demandes :
halo aux couleurs du film, note à la fin, tickets Letterboxd fusionnés, « 2× »
dans la barre.

- La disposition ne change pas (piste A du 12 décembre). Un voile en bas, une
  ombre dans chaque coin du haut.
- Barre fine, coupée aux chapitres et aux bornes du générique ; elle s'épaissit
  au survol. Espace tenu : la barre seule et « 2× », deux secondes.
- Menus en verre mat, au-dessus de la barre. Style, recherche et informations
  en sont des pages.
- Fin d'un titre : cinq étoiles dans la tuile. Choisir sa note suspend le
  compte à rebours ; elle marque le titre vu à l'arrêt.
- Mesuré sur une vidéo 4K 10 bits à 60 images par seconde (RDNA2, plein écran
  1080p) : 60 images par seconde avec deux panneaux ouverts, aucune perdue.

## 8. Le mouvement

Les règles actuelles restent : l'ancien sort, puis le nouveau entre.

| Moment | Mouvement |
|---|---|
| Menu | se déroule depuis son bouton en 200 ms, lignes en cascade |
| Page d'un panneau | sort en 90 ms, entre en 200 ms, la taille suit |
| Fermeture | 90 ms |
| Critique | cercle depuis la photo, 340 ms |
| Tuile vers fiche ou genre | l'image vole, son halo devient la teinte de la page |
| Retour | même page, même défilement, focus sur la tuile de départ |

L'envol existe déjà ; le halo qui s'étend est nouveau. S'il coûte des images par
seconde, l'envol seul est gardé.

## 9. Découpage

Un plan et une validation à l'écran par lot. L'app reste utilisable et cohérente
à la fin de chacun.

1. **Matière** : verre, commandes, halo, marges des rangées, barre du haut,
   bouton retour, barre latérale. Toute l'app change d'un coup.
2. **Panneau unique** : menus, sous-menus, confirmations, collections, critique.
3. **Accueil** : « Votre fil », « Après … », genres et leur page.
4. **Pages** : fiche film, Découvrir, bibliothèque.
5. **Fenêtres longues**, après leur maquette.
6. **Lecteur**, après sa maquette.

Le lot 1 commence par un essai jetable : le verre et la gélule active, sur Linux
au minimum, avec une mesure du défilement de l'accueil avant et après. Si le
flou coûte trop, la barre du haut passe à un flou précalculé.

## 10. Vérification

- **Tests** : états des commandes (focus avant survol), pages et retours du
  panneau, focus rendu, contenu du fil (sans date, même jour, côté vide, profil
  neuf), titre « Après … » sous 4 sur 5, image de genre et son repli.
- **Rendu** : contraste sur image blanche, noire et très colorée ; coupures de
  couleur (section 1) ; fiches des cinq films de la maquette.
- **À l'écran** : chaque écran aux flèches seules, puis validation de
  l'utilisateur, lot par lot.
- **Plateformes** : Linux à chaque lot ; Windows et macOS par la version d'essai.

## 11. Règles à réécrire dans `CLAUDE.md`

À la fin du lot concerné, jamais avant :

- barre latérale et capsule graphite ; barre du haut en gélule permanente ;
- « Matériau des boutons et panneaux » et « Boutons de verre » ;
- `KinosWindow` et fenêtres à bandeau d'image ;
- place des informations dans « Vos séances » ;
- ajouts : verre unique, halo, aucune coupure de couleur, panneau unique,
  « Votre fil ».

## Réglages (maquette validée et construite le 22 décembre)

- Onze pages : Profil, Serveurs, Services ; Apparence, Accueil, Lecture,
  Langues et sous-titres, Raccourcis, Téléchargements ; Avancé, À propos.
- Fenêtre large : la liste des pages à gauche, les réglages en deux colonnes.
  Fenêtre étroite : la liste devient un menu, les réglages une colonne.
- Une seule forme de ligne (`SettingRow`) : le nom à gauche, la valeur à
  droite. Un choix s'ouvre en petit menu sous sa ligne ; un formulaire (compte,
  service) dans une fenêtre de verre. Jamais de boîte autour d'un groupe.
- Ce qui se voit se choisit en image : teinte, intro, affiches, sous-titres.
- La recherche remplace la page par les réglages trouvés, avec leur valeur, et
  mène à la ligne.
- Page noire et sans image : les menus et fenêtres y prennent un voile un peu
  plus clair (`PlainGround`), sinon ils s'y fondent.

## La fiche d'une série (maquette validée et construite le 22 décembre)

- À l'ouverture, en grande fenêtre, la saison se lit sans défiler : logo,
  boutons, deux lignes de synopsis, saisons, épisodes, résumé.
- Une ligne de boutons : Lire (« Reprendre », « Revoir » une fois tout vu),
  Noter, « Suivre » si la série n'est pas finie, vu, favori, trois points, puis
  l'audio et les sous-titres. Oublier les langues de la série est dans les
  trois points.
- Ligne des saisons : onglets, coche de la saison, avancée, et « Tout voir » au
  bout à droite, qui déplie la saison sur place (plus de cinq épisodes). Trop de
  saisons : les onglets défilent et s'effacent au bord.
- La rangée s'ouvre sur l'épisode en cours, le précédent entier à sa gauche. Un
  seul résumé, dessous, suit le survol ou le focus.
- « Fins de saison » : une pile, son texte à droite.
- Au clavier, on entre par le haut sur la saison ouverte, par le bas sur le
  dernier épisode montré, où que soit l'élément quitté.
- L'image et le flou de ses couleurs s'éteignent avant la rangée : jamais un pan
  clair à côté des épisodes.
