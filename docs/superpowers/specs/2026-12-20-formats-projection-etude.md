# Formats de projection et citation sur l'affiche — étude

20 décembre 2026. Maquettes :
[`kinos-ticket-formats-maquette.html`](references/kinos-ticket-formats-maquette.html)
(formats, zones réservées) et
[`kinos-ticket-citation-maquette.html`](references/kinos-ticket-citation-maquette.html)
(citation). Rien n'est codé.

## 1. Le format, un paramètre de la séance

Ni Jellyfin, ni Seerr, ni le flux RSS de Letterboxd ne disent dans quel format
on a vu un film en salle. Le format est donc **un choix de l'utilisateur**,
posé au partage (menu « Format » dans la capsule) ou depuis le ticket (clic
droit, avec le lieu). Il n'existe que sur une séance « Au cinéma » ; sur une
séance à la maison ou ailleurs, il est ignoré.

- Stockage : à côté du lieu choisi à la main, par séance, sans nouvelle table
  (à confirmer au codage).
- Les tags de l'export zip de Letterboxd (« imax 70mm ») pourraient préremplir
  le choix à l'import. Non vérifié pour le flux RSS : à ne pas promettre.
- Un menu avec : Standard (rien), 35 mm, 70 mm, IMAX 70 mm, VistaVision, IMAX
  laser, Dolby Cinema, 4DX, ScreenX, 3D, Cinerama, et « Autre » (champ libre,
  libellé seul).

## 2. Ce que sont ces formats

Vérifié auprès de sources publiques (liste en bas) :

| Format | Ce qui le distingue |
|---|---|
| 35 mm | 4 perforations par image ; le format courant. |
| 70 mm | 5 perforations par image, image environ 2,20:1 (lignée Todd-AO). |
| IMAX 70 mm | 15 perforations par image, 1,43:1 ; la pellicule passe **à l'horizontale** ; le plus grand cadre de pellicule. |
| VistaVision | 8 perforations par image ; la pellicule 35 mm passe aussi à l'horizontale. |
| Ultra Panavision 70 | 2,76:1, anamorphose 1,25 sur 65 mm. |
| Cinerama | trois projecteurs, écran très courbe, 2,59:1 environ ; les jointures entre panneaux. |
| ScreenX | les deux murs de la salle servent d'écran (270°). |
| 4DX, Dolby Cinema | non vérifiés dans les sources trouvées : je n'ai gardé que ce que la salle fait de visible (fauteuils qui bougent ; noirs et hautes lumières). |

« 70 mm » désigne la bande, pas un format : une copie 70 mm peut être à 5
perforations ou à 15 (IMAX).

## 3. Trois familles de modificateurs

Un format n'ajoute pas une matière à l'affiche : les matières, le 5/5 et le
reste s'en chargent déjà. Il agit sur ce qui est libre.

1. **Pellicule : le contour.** Encoches sur le bord du ticket, comme des
   perforations. Taille, nombre et endroit selon la pellicule : 35 mm petites
   et serrées à gauche et à droite ; 70 mm plus grandes et espacées ; IMAX 70
   mm une dentelle fine de 15 en haut et en bas (le film passe à l'horizontale) ;
   VistaVision 8 plus grosses, en haut et en bas. Le bas du ticket de cinéma est
   déjà déchiré : les encoches du bas s'y fondent. Option : deux ronds, les
   marques de bobine, en haut à droite.
2. **Lumière : un effet qui suit la souris.** IMAX laser : un trait de
   lumière vertical. Dolby Cinema : noirs absolus (contraste, bords dans le
   noir, liseré du haut avivé). 3D : anaglyphe rouge et cyan, recalé au centre.
3. **Salle : un mouvement ou un prolongement.** 4DX : le ticket tremble au
   survol (éteint si le mouvement est réduit). ScreenX : l'image se prolonge
   sur deux marges. Cinerama : deux jointures verticales.

Le libellé (« IMAX 70 mm · 1,43 ») s'écrit en haut du recto, à droite, et dans
la tête du verso (« AU CINÉMA · IMAX 70 MM »), sur tous les formats.

## 4. Compatibilité

Ordre d'effet sur l'affiche : matière, puis 5/5, puis format.

| Famille | Touche | Avec une matière ou un 5/5 | Avec « Classique » |
|---|---|---|---|
| Pellicule | le contour | compatible | **cède** : le papier a déjà son contour irrégulier ; libellé et marques de bobine seulement |
| 4DX | le mouvement | compatible | compatible |
| Lumière, ScreenX, Cinerama | la surface de l'affiche | **cède** : libellé seul | cède |

Ce qui s'affiche dans l'image partagée : les effets qui suivent la souris sont
figés (laser et 3D au tiers de la largeur) ; le tremblement du 4DX n'existe pas
à l'export, le libellé le dit.

## 5. Coûts

- Pellicule, 4DX, Cinerama, laser : des formes et un trait, peu coûteux.
- Dolby : un filtre de contraste sur l'affiche, moyen.
- ScreenX : deux copies floutées de l'affiche, moyen.
- 3D : deux copies de l'affiche filtrées chacune (rouge, cyan), le plus cher ;
  limité aux tickets concernés, qui sont rares.

## 6. Ce que je recommande

Quatre formats sur pellicule en premier (35, 70, IMAX 70, VistaVision) : ils
passent avant tout le reste dans l'esprit d'un collectionneur, ils ne
touchent pas l'affiche, ils sont les moins chers, et le contour distingue le
format d'un coup d'œil. Puis 4DX, laser et Dolby, qui ont un vrai geste. ScreenX
et 3D en dernier ; Cinerama si on le veut.

Point à trancher : les marges du ScreenX sont deux bandes verticales étroites,
ce que tu as écarté ailleurs. Je les garderais, parce qu'elles sont le format ;
sinon, libellé seul.

## 7. La citation sur l'affiche

Une courte citation de la critique, signée du nom du profil, posée sur le
recto, façon couverture de DVD (« Cage is ferocious! », Film Buster). Sans
note, elle prend la place des étoiles.

- **Le choix** : dans le partage, un mode « Citation » à côté de « Passage
  choisi » ; six mots au plus ; jamais proposée toute seule. Retenue par séance,
  comme l'affiche choisie.
- **La hauteur** se glisse (aucun endroit fixe n'est libre sur toutes les
  affiches : le titre imprimé est en haut ou en bas selon le film).
- **Le fond** : pas de grand voile, seulement un fond fondu derrière le texte,
  qui part du bord quand la citation en est proche.
- **Les zones réservées** : le curseur ne parcourt que ce qu'aucun autre
  élément de Kinos n'occupe.
  - le haut (environ 76 px sur 464) : flèche de retournement, libellé du
    format, marques de bobine ;
  - le talon (environ 52 px) : numéro, numéro rond, étoiles en nacre ;
  - sur une matière à logo (jour de sortie, Oscarisé, ressortie, fin de
    série) : le logo doré, environ 100 px de plus au-dessus du talon.
- **Dans l'historique**, la bande est étroite : je commencerais par l'image
  partagée et la fiche.

## 8. Mise en œuvre (non commencée)

1. Le paramètre « Format » (store, menu du ticket, capsule du partage).
2. Le libellé du format au recto et au verso.
3. Les encoches de pellicule dans le tracé du contour (`ticketPath`), avec le
   repli sur le papier qui vieillit.
4. 4DX, laser, Dolby, puis ScreenX, 3D, Cinerama.
5. La citation : mode de choix, curseur, fond fondu, zones réservées.

## Sources

- [Engadget, IMAX contre IMAX 70 mm](https://www.engadget.com/2220571/differences-between-imax-70mm/)
- [Sortiraparis, 70 mm et IMAX 70 mm](https://www.sortiraparis.com/en/what-to-do-in-paris/cinema-series/articles/358309-70mm-and-imax-70mm-what-s-the-difference-at-the-cinema)
- [Kodak, choix de formats de pellicule](https://www.kodak.com/content/products-brochures/Film/Film-Format-Choices-Infographic.pdf)
- [Wikipédia, Cinerama](https://en.wikipedia.com/wiki/Cinerama)
- [in70mm, Ultra Panavision 70](https://in70mm.com/presents/1957_ultra_panavision/library/introduction/index.htm)
- [Wikipédia, ScreenX / formats larges](https://en.wikipedia.com/wiki/Ultrawide)
