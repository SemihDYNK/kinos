# Tickets de séance : étude des tickets de collection

19 décembre 2026. Étude préalable ; le concept recto-verso plaît à
l'utilisateur (19 décembre), le détail reste à valider. Maquettes :
`references/kinos-ticket-recto-verso-maquette.html` (la bande, le
retournement) et `references/kinos-ticket-partage-maquette.html` (le
partage).

## 1. Les références

Trois « Original Tickets » de Megabox (Corée) fournis par l'utilisateur :
*Taxi Driver*, *Happy Together*, *Aladdin*. Format long, environ 1:2
(les revendeurs donnent 7 × 14 cm), deux faces.

- **Recto** : l'affiche, en plein cadre, avec sa propre typographie.
  Aucun habillage Megabox sur cette face.
- **Verso** : un formulaire. Sa grille est la même pour tous les films :
  Title (avec l'année), Replay/Release, Director, Cast, Rating ( /5),
  Review, Date, Time, Theater, Screen, Seat. En haut, la ligne de série
  « MEGABOX ORIGINAL TICKET · Re. 33 » ; en bas, la marque.
- Les cases Rating, Review, Date, Time, Theater, Screen et Seat sont
  **vides** : c'est le spectateur qui les remplit.
- Le fond du verso et les icônes de la note changent d'un film à l'autre :
  revolvers et éclaboussures sur papier kraft pour *Taxi Driver*,
  cigarettes sur le ciel du film pour *Happy Together*, lampes et ciel
  étoilé pour *Aladdin* (marqué « SPECIAL », séance Dolby).
- Tout le contour est découpé en festons, en haut et en bas.
- Des matières d'imprimerie : dorure à chaud pour la grille et les
  libellés, gaufrage à sec (l'écusson de *Taxi Driver* ressort en relief
  au recto), papier teinté dans la masse.

Ces tickets ont des cousins. CGV a sa ligne « TTT » (*That's The
Ticket*), lancée en 2023 et numérotée, qui doit atteindre son 100ᵉ numéro.
La carte y est glissée dans une enveloppe, l'affiche au recto, la fiche du
film au verso. Les « Signature Art Cards » de Lotte Cinema, plus grandes,
portent au dos une réplique du film ou un mot signé du réalisateur ou d'un
acteur (Korea Herald, 2021). Au Japon, les cartes de bienvenue (入場者特典)
sont distribuées par vagues, semaine après semaine, et le spectateur ne
choisit pas le modèle qu'il reçoit.

## 2. Ce qui fonctionne, et pourquoi

1. **La grille fixe, la matière variable.** On reconnaît la collection à
   son gabarit et chaque film à sa matière. Rien ne bouge dans la mise en
   page, tout change dans la surface. C'est la grande leçon, et c'est
   l'inverse de Kinos aujourd'hui : trois mises en page (vertical, double
   largeur, story), une seule sorte de verre.
2. **Deux faces, deux rôles.** L'image d'un côté, les faits de l'autre.
   Ils ne se disputent jamais la place. L'affiche reste entière, sans
   fenêtre ni bandeau de texte par-dessus.
3. **Le formulaire attend le spectateur.** Les cases vides en font un
   objet personnel. Une fois remplies, elles portent ce que le distributeur
   ne pouvait pas savoir : la salle, la place, la note.
4. **Le numéro de série.** « Re. 33 », ou le 100ᵉ TTT : on collectionne
   une suite. Kinos a déjà ce numéro, sans le mettre en valeur :
   « N° 2026-0112 », le rang de la séance dans l'année
   (`seanceSerials`). Je l'ai dit faux dans la proposition précédente :
   c'est une erreur, il est vrai. Seul le code-barres est décoratif.
5. **Le titre en deux langues.** Le titre coréen et le titre original
   (*Happy Together* en a même trois). Une ligne de plus, et le ticket
   devient tout de suite plus riche.
6. **Le motif de la note pris dans le film.** C'est le détail qu'on
   montre aux autres, et aussi le seul qui demande une main par film.
7. **Le contour dit l'objet.** Les festons signalent un objet découpé et
   gardé. Ce n'est pas un billet déchiré au contrôle.

À ne pas reprendre :

- Le slogan de pied de page (« MEET PLAY SHARE ») : un ornement.
- Le gaufrage en écusson : trop proche du sceau, que nous avons écarté
  le 18 décembre.
- Le hasard des cartes japonaises : il fait sens pour un objet physique
  qu'on échange, pas pour un journal.
- Les répliques en métal doré vendues en boutique (« replica ticket »),
  le « ADMIT ONE » et la carte d'embarquement : tous des clichés.

## 3. Ce que Kinos a déjà, ce qui manque

| Référence | Kinos aujourd'hui | Écart |
|---|---|---|
| Recto = affiche plein cadre | Affiche en fenêtre, le talon dessous | À créer |
| Verso = grille fixe | Talon libre, mesuré (`storyStubHeight`) | À créer |
| Matière par séance | Verre, billet, irisé, satiné, argentique, pellicule ancienne | **Déjà là**, c'est notre « matière variable » |
| Numéro de série | « N° 2026-0112 » au pied | À remonter en haut |
| Titre en deux langues | Titre seul | `originalTitle` existe sur `MovieModel`, pas dans `ViewingEvent` |
| Réalisation, distribution | Absentes du ticket | Déjà dans `ViewingEvent` (`directors`, `cast`) |
| Note | Étoiles blanches | Étoiles aux couleurs du film (cf. 4.4) |
| Salle, place | Rien | Nouvelle donnée, saisie à la main |
| Festons | Deux encoches latérales, bas en dents de scie au cinéma | À choisir |
| Code-barres | Dessiné à partir d'un nombre arbitraire (`_Barcode`) | À retirer |

## 4. Proposition : le ticket recto-verso

### 4.1 Les deux faces

**Recto.** L'affiche (image `Primary`) en plein cadre, recadrée au
format du ticket. Rien par-dessus, sauf la matière de la séance
(irisé, satiné, argentique, pellicule ancienne) et le liseré du verre.
L'affiche porte déjà son titre, on n'en ajoute pas un second.

**Verso.** La grille, la même pour toutes les séances, posée sur le verre
teinté par l'image floutée (comme aujourd'hui, et comme le verso d'*Happy
Together* qui garde le ciel du film). Des filets fins en `textPrimary` à
30 %, les libellés en petites capitales espacées.

```
KINOS · SÉANCE                      N° 2026-0112
┌──────────────────────────────────────────────┐
│ Titre                                 (1997) │
│            HAPPY TOGETHER                    │
│            春光乍洩                           │
├──────────────────────────────────────────────┤
│ Séance       mar. 15 déc. · 21:04            │
│ Réalisation  Wong Kar-wai                    │
│ Avec         Leslie Cheung, Tony Leung…      │
├──────────────────────────────────────────────┤
│ Note         ● ● ● ● ○                       │
├──────────────────────────────────────────────┤
│ Critique     …                               │
├───────────────┬───────────────┬──────────────┤
│ Cinéma        │ Salle         │ Place        │   (au cinéma)
│ Début         │ Fin           │ Pauses       │   (à la maison)
└───────────────┴───────────────┴──────────────┘
```

Seule la dernière ligne change selon le lieu. Au cinéma : Cinéma, Salle,
Place, remplis à la main (4.3). À la maison : Début, Fin, Pauses, que
Kinos connaît. Ailleurs : une seule case, « Lieu inconnu ». Une case vide
reste visible, avec son filet : c'est l'invitation à la remplir, comme sur
le papier. Sur la page, elle se remplit au clic. Dans l'image partagée,
elle disparaît.

### 4.2 Quelle face dans la bande

La bande « Jour par jour » montre le **verso**. On y vient pour retrouver
des séances, et le verso garde l'image en fond teinté. Retourner un ticket
à chaque déplacement du focus coûterait 380 ms par ticket et rendrait le
parcours au clavier pénible. Le recto s'ouvre sur demande :

- **R**, ou « Retourner » dans le menu au clic droit, avec sa touche
  affichée dans le menu. Pas de ligne de raccourcis sous la bande : le
  choix de l'utilisateur est maintenu.
- Ouvert en plein cadre (Entrée), le ticket montre ses deux faces côte à
  côte, comme les photos de référence.

Le retournement suit la règle du mouvement : la face sort (rotation de 0
à 90°, 140 ms, accélérée), puis l'autre entre (de 90 à 0°, 240 ms,
décélérée). On ne voit jamais deux faces à la fois. Si l'animation est
réduite, la face change sans rotation.

Sur la fiche d'un film, « Vos séances » garde sa pile. Le ticket de
devant montre le recto, c'est l'affiche du film que l'on regarde ; ceux
d'en dessous dépassent par leur verso.

### 4.3 Les cases à remplir

Pour une séance au cinéma : le cinéma, la salle et la place, en texte
libre. On les range comme le lieu choisi (`SeanceVenueStore`, une clé par
séance dans le scope du profil, `kinos:…:venue:v1`), dans un second
scope `…:ticket:v1`, sous forme de JSON court. Pas de nouvelle table, donc
pas de migration. Ce ne sont pas des secrets, `SharedPreferences` n'entre
pas en jeu : c'est la base Drift, comme le lieu.

Le cinéma se propose à partir des séances précédentes (les 5 derniers
saisis). Pas d'annuaire en ligne : Kinos n'a pas à savoir où l'on habite.

### 4.4 La note : les étoiles aux couleurs du film

Megabox dessine un motif par film. Kinos ne peut pas dessiner pour chaque
titre. Choix de l'utilisateur (19 décembre) : garder les étoiles, et les
teindre des couleurs du film. Les deux idées sont fusionnées.

- Cinq étoiles, chacune dans une couleur de l'image, de gauche à droite,
  à l'endroit où elle s'y trouve (`meshZones` en donne déjà cinq). La
  note se lit comme aujourd'hui, et chaque film a pourtant la sienne.
- Une étoile pleine est remplie de sa couleur, une demie l'est jusqu'au
  milieu, une vide ne garde que son contour (`textPrimary` à 35 %).
- Chaque étoile garde un contour fin (`textPrimary` à 50 %), qui la rend
  lisible sur n'importe quel fond.
- Les couleurs sombres de l'image (le vert nuit de *Perfect Days*) se
  liraient comme des étoiles vides. Leur luminance est donc relevée à
  0,45 au moins, et leur saturation bornée à 0,60. Vu sur la maquette.
- Sans couleurs encore lues, les étoiles restent blanches.
- La règle « pas de couleur d'accent décorative » tient : la couleur
  vient de l'image, comme la teinte des fiches.
- « Note seule » au partage : la ligne Note passe en grand (38 px dans
  la grille de base), centrée.

Écartés : les pastilles seules, moins lisibles comme note, et un motif
par genre (fort risque de kitsch, et un film a souvent trois genres).

### 4.5 Le contour

- **Au cinéma** : des festons en haut et en bas, comme les tickets de
  collection, à la place du bas déchiré. Le billet de cinéma se lit par
  son grain et ses festons.
- **À la maison** : le verre lisse, les deux encoches latérales de la
  perforation, comme aujourd'hui.
- **Ailleurs** : le verre éteint, sans encoche.

C'est un changement par rapport à la validation du 17 décembre (« bas
déchiré »), qu'il faudra valider à nouveau.

### 4.6 Les matières, inchangées

Le grain, l'irisé, le métal satiné, le tirage argentique et la pellicule
ancienne restent tels quels. Ils jouent déjà le rôle des « éditions »
Megabox : l'avant-première est l'équivalent de « SPECIAL ». Une seule
correspondance à ajouter : sur une séance spéciale, les filets et les
libellés du verso prennent la matière (le métal satiné fait une dorure à
chaud, l'irisé un film holographique). Sur les autres séances, ils restent
blancs.

### 4.7 Ce qui sort du ticket

Le code-barres. Le talon mesuré de la story, que la grille rend inutile.
La double largeur des critiques : la critique tient dans sa case, coupée
avec « Lire la suite », et s'affiche en entier dans le ticket ouvert.

## 5. Le partage

La page reste celle d'aujourd'hui (`history_share.dart`) : plein cadre,
sans fenêtre, l'image story 9:16 (1080 × 1920, `storyDesign`) au centre,
← et → pour la séance voisine, réglages dans une capsule sous l'image.
Maquette : `references/kinos-ticket-partage-maquette.html`.

### 5.1 La capsule

De gauche à droite :

- **Image** : Les deux faces (par défaut), Recto, Verso, Toutes vos
  séances. Remplace `ShareLayout { ticket, poster }`.
- **Devant** : Recto, Verso. La face au premier plan dans « Les deux
  faces » (grisé pour les autres images). Un clic sur la face de derrière
  la fait aussi passer devant.
- **Critique** : Note seule, Début, Passage choisi, Entière. Ce sont
  les réglages d'aujourd'hui (`ShareShow`, `ShareCut`), qui ne jouent plus
  que sur la case Critique du verso. Sans critique, seul « Note seule »
  reste actif.
- **Fond** : Affiche floutée, Image, Teinte, Noir (`ShareBackground`,
  inchangé). Teinte par défaut pour les deux faces : `heroDeep` et un
  léger maillage des couleurs du film, comme les photos de collection.
- **Lieu** : une bascule, active par défaut (4.3, et 5.3).
- **Copier** (Ctrl C), bouton principal, puis **Enregistrer** (Ctrl S).

R retourne : dans « Les deux faces », il fait passer la face de derrière
devant (les deux tickets échangent leur place en 240 ms, décélérés) ;
dans « Recto » ou « Verso », il passe à l'autre face. Les réglages du
dernier partage sont repris à l'ouverture suivante. La capsule se parcourt
au clavier, chaque groupe de boutons avec ← et →, comme aujourd'hui.

### 5.2 Les images

- **Les deux faces.** Les tickets remplissent la story, en diagonale.
  Celui de derrière est en haut à droite et son haut reste lisible (série,
  titre, séance). Celui de devant est en bas à gauche. Ils sont tournés de
  +3° et −2,5°, l'ombre de l'un sur l'autre, à environ 680 × 1350 px
  chacun dans les 1080 × 1920. Le recto est devant par défaut.
- **Recto.** L'affiche seule, avec la matière de la séance, à environ
  860 × 1720 px.
- **Verso.** La grille seule, à la même taille.
- **Toutes vos séances.** Les versos d'un film revu, en éventail, la plus
  récente devant, à environ 660 × 1320 px chacun, avec au-dessus le titre et « 3 séances · du 28 févr.
  2024 au 15 déc. 2026 ». Proposé seulement quand le titre a au moins
  deux séances (grisé sinon, avec une bulle d'aide). On y arrive aussi
  depuis « Vos séances » sur la fiche du film.

Avec « Entière », la case Critique s'allonge et le ticket avec elle : à
l'export seulement, il quitte le format 1:2 (hauteur mesurée comme le
fait déjà `storyStubHeight`). Le reflet des matières est figé, comme
aujourd'hui. En bas de l'image, une seule mention discrète : « KINOS ».

### 5.3 Ce qui part dans l'image

- Les cases vides disparaissent. Une ligne dont toutes les cases sont
  vides disparaît entière.
- Sans « Lieu », la dernière ligne de la grille disparaît de l'image
  (cinéma, salle, place, ou début, fin, pauses). Le ticket, dans Kinos,
  la garde.
- Le nom du profil reste facultatif, comme maintenant.

### 5.4 Copier sans enregistrer

**Copier** met le PNG dans le presse-papiers du système. On le colle
ensuite directement (Ctrl V) dans Discord, une conversation ou un
éditeur, sans fichier à retrouver. Le bouton affiche « Copiée ✓ » pendant
1,6 s, et une bulle « Image copiée · collez-la avec Ctrl V » apparaît
au-dessus de la capsule. **Enregistrer** reste là pour garder un fichier,
avec « Ouvrir le dossier » dans sa bulle.

Mise en œuvre : `Clipboard` de Flutter ne copie que du texte (c'est ce
qu'utilise `lib/util/clipboard_helper.dart`). Il faut un paquet :

- **`super_clipboard` (recommandé).** Écrit un PNG
  (`Formats.png`) sous Linux, Windows et macOS ; sous Windows, il le
  convertit à la demande en DIB, ce qu'attendent les applications
  natives. Une partie est écrite en Rust : avant de l'adopter, vérifier
  comment il se construit dans la CI Windows et macOS
  (`desktop-test.yml`) et sur l'AppImage. Binaires précompilés, ou
  chaîne Rust à ajouter ?
- **Repli sans paquet**, si ce paquet coûte trop cher à la
  construction : écrire le PNG dans un fichier temporaire, puis le
  confier à l'outil du système (`wl-copy --type image/png` sous Wayland,
  `xclip` sous X11, PowerShell sous Windows, `osascript` sous macOS).
  Moins fiable : `wl-copy` ou `xclip` ne sont pas toujours installés.

Le rendu est le même que pour Enregistrer (`toImage` puis PNG, cf.
`history_share.dart`) ; on ne rend l'image qu'une fois si l'on copie puis
enregistre sans rien changer entre les deux.

## 6. Mise en œuvre

Par étapes, chacune livrable seule :

1. **Le verso en grille.** Livré le 19 décembre (237632f9), avec deux
   écarts. Le titre original vient de la fiche de la bibliothèque
   (`item.originalTitle`), sans rien ajouter au journal : une séance sans
   fiche (Letterboxd seul) n'en a pas. À la maison, la ligne du bas donne
   Début, Durée et Lu dans (Kinos ou Jellyfin) : le journal ne connaît ni
   l'heure de fin ni les pauses. Prévu à l'origine : `history_ticket.dart` : un widget `_Verso`
   (grille fixe, filets peints), qui remplace le talon libre. Retrait de
   `_Barcode`, numéro de série remonté en haut. Ajout de `originalTitle`
   à `ViewingEvent` (champ JSON facultatif, rempli par
   `viewing_recorder.dart` et `viewing_backfill.dart`) : la donnée existe
   déjà côté `MovieModel`, aucune modification de `lib/models/`.
2. **Les étoiles aux couleurs du film** (4.4), avec repli sur des étoiles
   blanches si l'image n'a pas encore été lue.
3. **Le recto et le retournement.** `TicketFace { recto, verso }`, un
   `_FlipSwitcher` dans `page_motion.dart` (140 ms puis 240 ms, rotation
   Y avec perspective), la touche R et l'entrée de menu dans `SeanceTile`.
   Focus : le ticket garde le focus pendant le retournement, l'anneau ne
   tourne pas avec lui.
4. **Les festons du cinéma** dans `_TicketClip` (un chemin d'arcs, rayon
   et pas en jetons dans `AppHistoryLayout`).
5. **Les cases cinéma, salle, place** : `SeanceTicketStore`, un champ
   de saisie inline dans le ticket ouvert, la suggestion des derniers
   cinémas.
6. **Le partage** (§5) dans `history_share.dart` : les quatre images,
   la bascule Lieu, puis Copier (paquet à choisir, 5.4).

Jetons à ajouter dans `app_theme.dart` (`AppHistoryLayout`) : ratio du
ticket (1:2), épaisseur et opacité des filets, rayon et pas des festons,
taille des étoiles de note (normale et « Note seule »), plancher de
luminance (0,45) et plafond de saturation (0,60) des couleurs de note. Aucune valeur en dur dans les widgets.

Tests : un test de widget pour le retournement (focus conservé, R et
menu), un pour la grille (la ligne du bas change selon le lieu, une case
vide n'apparaît pas à l'export), un pour la note (demi-point, repli sans
couleurs).

## 7. Ce qui reste à décider

- Les festons remplacent-ils le bas déchiré ? (Non pour l'instant : le bas
  déchiré reste.)
- Quelle face par défaut dans la pile de « Vos séances » ? (Le recto, comme
  la bande.)
- Le ruban de la proposition précédente peut devenir une ligne de la grille
  (« Durée »), sous la note. Une étape de plus, une fois les vignettes
  trickplay lues.

## 8. Ce qui a été livré (19 décembre)

Les choix faits en voyant les écrans, qui remplacent ce que proposaient les
parties 4 et 5 quand ils diffèrent.

**Le ticket**

- La bande montre le recto (l'affiche) par défaut. Une flèche dans le coin
  haut gauche, R ou le menu au clic droit le retournent.
- « Lire la suite » couche le ticket d'un quart de tour vers un panneau 2:1
  sans forme de ticket : les infos à gauche, la critique entière à droite.
- Au cinéma, la ligne du bas est remplie par Kinos : Sortie, Écart
  (« Jour J », « J-2 », « +29 ans ») et Durée (celle de TMDB, par Seerr,
  pour un film que le journal ne chronomètre pas). Plus de cases Cinéma,
  Salle, Place à remplir.
- La note : cinq étoiles, les pleines dans les couleurs de l'affiche, les
  vides en contour blanc pâle. Sur un ticket spécial, elles prennent l'encre
  de sa matière. La source (« Letterboxd ») n'est plus écrite.

**Les matières** (maquette `references/kinos-ticket-matieres-maquette.html`)

- Avant-première : l'affiche sur métal. L'arc-en-ciel ne prend que sur les
  clairs de l'affiche et glisse avec la souris ; les ombres restent mates.
  Fait en fusions simples (un masque de luminance, puis l'arc-en-ciel) :
  les modes de fusion avancés ne dessinent rien sous Linux.
- Jour de sortie : le logo du film frappé en dorure sur l'affiche.
- Ressortie : un tirage refait à neuf (21 décembre) : marge blanche nette, filet fin, affiche intacte sous un pelliculage brillant dont le reflet suit la souris. Le vieux tirage (sépia, voile d'argent) est écarté ; des pistes plus radicales (l'écart en années, la restauration au curseur, le double tirage) sont en maquette dans `kinos-ticket-ressortie-maquette.html`.
- Classique : la pellicule ancienne, au recto seulement.
- Fin de série (nouveau) : les affiches des saisons côte à côte,
  poinçonnées. Il faut que Jellyfin donne la série terminée et que ce soit
  son dernier épisode.
- Oscarisé (nouveau) : la tranche dorée et « Meilleur film · année ». La
  liste des lauréats est celle de `season_lists.dart`.
- Numéro rond (le N° 0001 et chaque centième) : frappé en grand, en
  dorure, dans le talon du recto, à gauche. Il se cumule avec toutes les
  matières.
- Une seule matière par ticket, la plus rare : Fin de série, Avant-première,
  Jour de sortie, Oscarisé, Ressortie, Classique.
- Écartés : Anniversaire (peu utile), la carte lenticulaire et l'épreuve
  d'imprimeur pour l'avant-première (elles ne marchent que sur un objet
  physique). Les 5 étoiles comme marque cumulable : à rediscuter.
- Dans l'app, l'or a son reflet qui suit la souris ; dans l'image exportée,
  il reste d'or d'un bout à l'autre (`foilFlat`).

**Le partage**

- Image : Les deux faces (par défaut), Recto, Verso, Toutes vos séances
  (en éventail, au plus quatre, seulement pour un film revu), Affiche plein
  cadre. Devant : Recto ou Verso ; R fait passer l'autre devant.
- Les deux faces : celle de derrière légèrement assombrie, dans l'ombre de
  celle de devant. Quand le recto est devant, la note du verso passe juste
  sous le titre, la seule partie visible.
- Une critique courte grandit pour remplir sa case (au plus 2,6 fois sa
  taille), sauf sur la face de derrière.
- Copier (Ctrl C), gélule blanche, est l'action principale. Il passe par
  l'outil du système (`wl-copy` ou `xclip`, `osascript`, PowerShell), sans
  nouveau paquet. Enregistrer (Ctrl S) reste à côté.
- Étoiles est dans le panneau Critique ; Lieu et Mon nom sous Fond.
- L'affiche et le cadrage choisis sont retenus pour la séance (table
  `Settings`, sans migration) : la bande, la fiche et le partage montrent
  la même.
- Plus d'affiches pour un film hors bibliothèque : une clé TMDB facultative
  (réglages du profil, « Affiches TMDB », gardée dans le coffre du
  système). Seerr ne donne qu'une affiche et un fond par film.

**Reste**

- La critique « Entière » ne fait pas encore grandir le ticket des deux
  faces : elle est coupée dans sa case.
- L'ancien ticket à talon n'est plus proposé au partage ; son code reste.
- Le retournement en vidéo (boucle MP4) : plus tard.

## Sources

- `super_clipboard`, écriture d'images et plateformes :
  https://pub.dev/packages/super_clipboard

- Annonces de revendeurs pour les Megabox Original Tickets (double face,
  7 × 14 cm) : https://www.ebay.com/itm/286295587029
- CJ News sur la ligne TTT de CGV : https://cjnews.cj.net/?p=43373
- Korea Herald sur les tickets de collection (Lotte Signature Art Card,
  Megabox Original Ticket) :
  https://www.koreaherald.com/view.php?ud=20210221000127
- Cartes de bienvenue au Japon :
  https://anime.eiga.com/news/column/tokuten_list/124442/
