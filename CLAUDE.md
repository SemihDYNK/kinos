# Contexte projet

Kinos, fork de Fladder (client Jellyfin Flutter, GPL-3.0-only — cf.
NOTICE pour l'attribution complète).
Cible : desktop. Développement et usage principal sous Linux — CachyOS /
Ryoku (Arch + Hyprland) / AMD RDNA2. Depuis v0.12.0 (6 novembre 2026), les
versions publiées sur GitHub sont pour Windows (x64 portable) et macOS
(universel, signature ad hoc) — `.github/workflows/desktop-test.yml`, sur
tag `v*`. L'AppImage Linux est construite par la CI mais pas publiée.
Chaque version a ses notes, courtes, en français, dans
`docs/releases/<tag>.md` (Nouveau / Corrigé) : la CI les publie et la mise
à jour intégrée de Kinos les affiche.

## Règles de fork

| Zone | Politique |
|---|---|
| `lib/providers/`, `lib/models/`, `lib/wrappers/` | Rester au plus près de l'amont. Corrections et ajouts seulement. |
| `lib/screens/`, `lib/widgets/` | Divergence libre. C'est notre UI. |
| `lib/arr/` (Sonarr/Radarr) | Livré. Code neuf, dossiers séparés, zéro conflit avec l'amont. |

`upstream` est un remote. Ne jamais restructurer la couche données sans raison :
chaque divergence coûte à chaque merge. Exception validée le 21 décembre 2026 :
les profils à plusieurs serveurs (`lib/profiles/servers/`), qui divergent là où
il le faut.

### Serveurs Plex

`PlexTranslator` (`lib/plex/`) répond aux demandes Jellyfin de Kinos à la place
d'un serveur Jellyfin : écrans, fiches et journal ne savent pas à quel serveur
ils parlent. Une demande ou un filtre non traduit échoue (`PlexUnsupported`),
jamais une liste vide. Un compte est Plex d'après `isPlexServer(serverId)`
seulement ; ce qui manque sur Plex se masque par `serverCapabilitiesProvider`.
Une adresse d'image ne contient jamais de jeton. Un film daté dans le journal
Letterboxd ne reçoit aucune séance de Plex. Ne jamais contourner la règle de
Plex sur la lecture à distance. Un titre sans logo choisi sur Plex en prend un,
lisible sur fond sombre, dans la liste de Plex, pour l'affichage seulement.
Des titres marqués en masse sur Plex (`withoutBulkMarks`) restent vus, sans
date ni heures : ils ne comptent que « Depuis toujours ». Parcourus en avance
rapide (`atRealPace`), ils gardent leur date et comptent le temps réel passé.

### Profil et serveurs

Ce qui décrit la personne va au profil Kinos (journal, notes, goûts,
Letterboxd, AniList, clé TMDB) : `letterboxdScopeProvider` ou
`currentProfileProvider`. Ce qui dépend d'un serveur va à son compte Jellyfin
(bibliothèque, reprise, Seerr) : `userProvider`. Un identifiant Jellyfin ne vaut
que sur son serveur : dans une donnée du profil, toujours par `localIdentity`.
Pour ouvrir ou montrer un titre du journal, passer par
`serverItemResolverProvider` (`server_item_resolver.dart`), qui le retrouve par
TMDB sur le serveur ouvert : jamais `event.jellyfinId` directement. Un seul
serveur est ouvert à la fois ; une tâche longue passe par `onThisServer`.
« Continuer à regarder » propose l'épisode qui suit le dernier vu sur un autre
serveur (`follow_elsewhere.dart`), sans rien écrire sur le serveur ouvert.
« Déjà vu » sur un autre serveur est un affichage : l'état « vu » du serveur
n'est jamais modifié pour autant.

## Contraintes techniques

- **Pas de HDR.** Flutter compose en SDR 8-bit, quel que soit le compositeur
  — même Hyprland, qui gère `wp-color-management-v1` dans ses versions
  récentes, n'y change rien : la limite est en aval, pas côté protocole
  Wayland. Le tonemapping libplacebo vers SDR est définitif. Ne pas
  proposer de chemin passthrough. Vaut pour le desktop ; seule exception
  envisagée : la future version TV (cf. Feuille de route).
- **Moteur mpv obligatoire** sur Linux (`lib/wrappers/players/lib_mpv.dart`),
  jamais MDK. Vérifier que `gpu-next` reste actif. mpv est aussi le moteur
  par défaut sous Windows et macOS (MDK y reste sélectionnable, hérité
  d'amont).
- **Cadence sous Linux.** Le moteur de Flutter y est figé à 60 images par
  seconde ; `linux/frame_rate.cc` corrige sa constante en mémoire pour suivre
  l'écran. Après une mise à jour de Flutter, le journal dit si Kinos est revenu
  à 60 (« Cadence de l'écran non suivie ») ; mesurer avec
  `tool/diagnostics/home_scroll_probe.dart`.
- Le `DeviceProfile` natif est volontairement permissif (direct play sans
  restriction de codec). Ne pas y ajouter de `codecProfiles`.

## Direction UI

Austère dans les éléments, spectaculaire dans la typographie et l'imagerie.
Le caractère vient de l'échelle typographique, du mouvement et de l'image —
jamais de l'ornement. Pas de couleur d'accent décorative.

Jetons : voir `lib/theme/app_theme.dart`. Ne jamais coder une couleur ou une
taille en dur dans un widget.

### Règles anti-mobile-first

- Aucune navigation en bas d'écran
- États de survol partout
- Menus contextuels au clic droit
- Grilles à 6–8 colonnes, jamais 3 centrées
- Aucun bouton flottant
- Raccourcis clavier visibles dans l'interface

### Règle absolue

**Tout élément interactif doit être atteignable au clavier directionnel**,
avec un focus visible. À tenir sur chaque écran, dès le premier. Une UI en
mode salon est prévue (double densité, même code).

### Bandeau teinté

La dominante du film (`heroTint`) part du bandeau d'accueil et s'étend au
fond de la zone de contenu par un dégradé vertical, résorbé à 100% avant la
fin de "Continuer à regarder" — jamais au-delà. La grille "Ajouts récents"
et tout ce qui suit restent sur `#0A0A0A` pur, pour que les jaquettes
gardent leur contraste. Toujours un dégradé de couleur, jamais un
`BackdropFilter` sur l'image : cette zone défile et change à chaque diapo.

Luminance bridée 0.06–0.22, saturation ≤ 0.40, contraste texte ≥ 4.5:1,
repli `#141414` en cas d'échec.

La barre latérale n'est pas une colonne séparée : c'est un calque
semi-transparent posé par-dessus un contenu plein cadre
(`SideNavigationRail`). Depuis la validation utilisateur du 27 octobre 2026,
la bannière et son fond teinté passent volontairement derrière la navigation,
jusqu'au bord de la fenêtre. Aucun fond noir rectangulaire derrière la capsule.
Repliée, la barre n'a aucun fond ; dépliée, elle se pose sur le verre
(`BareGlass`), découpé à ses contours, jamais appliqué au bandeau. La largeur
`AdaptiveLayout.of(context).sideBarWidth` réserve l'espace des textes et actions,
pas celui de l'image ou du dégradé. Les grilles de jaquettes restent neutres.

Contenu de la barre, validé le 21 décembre 2026 : en haut, seulement des pages
(Accueil, bibliothèques, Demandes, Prochainement, Statistiques,
Téléchargements), la page ouverte toujours allumée. En bas, les réglages. Le K
replie et déplie la barre (raccourci dans son infobulle). Ni chevron, ni ligne
du serveur parmi les pages. « Arr » ne s'affiche plus : c'est
« Téléchargements ». Le profil est dans sa bulle, en haut à droite, à la
hauteur de la capsule : la photo presque au bord du verre, et un menu avec les
serveurs et « Changer de profil ».

Changer de serveur (piste B de `kinos-changement-serveur-maquette.html`) : deux
lames de verre se ferment en biais sur la page, le nom du serveur s'y écrit en
grand, puis elles s'ouvrent sur le nouvel accueil une fois prêt. Toujours par
`openServer`, jamais un écran vide.

Depuis le 3 décembre, la zone teintée de l'accueil reçoit aussi un
maillage discret (`HomeMeshPainter`) : les couleurs de l'image de la
diapo, là où elles s'y trouvent (`meshZones` : cinq colonnes lues sur la
part basse), prolongées sous le bandeau en ovales de tailles inégales.
Jamais de taches à positions fixes : elles sonnaient faux. Fondu d'une
diapo à l'autre, éteint avant la fin de « Continuer à regarder ».

Ne se teignent jamais non plus : anneau de focus, barres de progression.

Fiches (film, série, épisode — `MediaDetailScaffold`), validé le
2 décembre 2026 : toute la page prend l'ambiance de l'image, façon Apple
Music. Le fond descend de la teinte vers `heroDeep` (teinte assombrie) ;
depuis le 3 décembre il est maillé : les couleurs de l'image, là où
elles s'y trouvent (`pageMeshZones`), se reflètent sous le bandeau en
ovales — le bas de l'image juste dessous, son haut plus loin — et
s'éteignent avec la descente. Comme la teinte, elles suivent le réglage
bridée / vive. Les textes secondaires prennent `heroTextSecondary`, et sous `GlassTint`
les boutons de verre reçoivent un voile de la teinte claire
(`heroLight`) ; le bouton Lire est un verre de cette teinte, plus profonde. Teinte bridée (règles
ci-dessus) ou vive au choix dans les réglages (« Teinte des fiches »).
Hors des fiches et du bandeau d'accueil, les boutons sont neutres.

Matière de la 1.0, validée sur maquette le 22 décembre 2026 (conception
`docs/superpowers/specs/2026-12-22-direction-artistique-1-0-design.md`) :

- **Un seul verre** (`glassFilter`, `FrostedSurface`), mat, sans contour, ni
  liseré, ni reflet. Il assombrit d'autant plus que l'image est claire, les
  trois couleurs ensemble : la teinte du film reste, et un texte blanc garde
  4,5:1 même sur du blanc. Jamais un gris posé par-dessus. Le flou passe après la couleur, sinon
  Impeller le rend en pavés. 
- **Mode léger** (Réglages › Apparence › Petit PC, `lib/theme/light_mode.dart`),
  par paliers, chacun reprend le précédent. Moyen : ni halo ni fond maillé,
  intro rapide, aperçu de la barre par les vignettes du serveur seulement.
  Fort : en plus, le verre devient un voile dense sans flou (`AppGlass.flatVeil`),
  l'ancienne intro, et mpv met l'image à l'échelle au plus simple (`gpu-next`
  reste). Un effet coûteux nouveau dit à quel palier il s'éteint.
- **Un seul panneau** (`showGlassPanel`, `glass_panel.dart`) pour les menus,
  confirmations, collections et dates : il s'ouvre où l'on a cliqué, sans
  assombrir la page, et la suite est une page de plus (`PanelPage`,
  `PanelMenuItem(opensPage: true)`), jamais une fenêtre par-dessus. Une question
  passe par `confirmInPanel`. Le focus part sur « Annuler », seul ce qui efface
  est rouge. Gauche revient, Échap ferme tout.
- **Barres de la direction A** : ni fond ni forme, la page ouverte se lit à une
  lueur (`NavGlow`). Au défilement, une ombre plus forte en haut
  (`AppNavigation.topShade`), jamais de verre. Dans le coin, les voiles du haut et de gauche n'en
  font qu'un (`sideVeilShare`).
- **Une seule forme de commande** : la gélule (`PillFace`), sans contour.
  Repos : voile léger ; choix d'un groupe non choisi : aucune forme ; choisi
  ou survolé : voile plus fort ; clavier : blanc plein, texte noir. Toutes ont
  un grain à peine perceptible (satiné, jamais de points visibles). Lire est un verre coloré dans la teinte
  profonde de l'image (`deepOf`), texte blanc, sur l'accueil comme sur les
  fiches ; un verre blanc ailleurs. Jamais d'aplat plein, sauf au focus. Seuls
  Lire et le focus ont une lueur autour d'eux.
- **Halo** (`PosterHalo` dans une `HaloLayer`) : l'affiche survolée ou
  focalisée diffuse ses couleurs autour d'elle, et d'elle seule ; la page ne
  change jamais de couleur. Elle part dès le survol et sort en douceur de
  derrière l'affiche (0,4 s), à partir de l'image déjà en mémoire. Au clavier s'ajoutent un bord blanc net et une
  brillance blanche.
- **Aucune couleur diffuse n'est coupée** par un bord : la couche du halo
  entoure la rangée, jamais dans son défilement. Un voile s'éteint tout seul.
- **Navigation** : la barre du haut n'a pas de fond ; seul le bouton retour
  d'une fiche défilée se pose sur le verre (`ScrollGlass`). Un voile couleur du
  fond la garde lisible sur une image claire (`NavigationVeil`), dosé d'après
  la clarté de l'image (`veilStrength`) : nul sur une image sombre. Pas
  d'autre ombre en haut du bandeau. Jamais
  d'`Opacity` autour d'un `BackdropFilter`.

Sur une fiche, les icônes des boutons prennent la teinte claire (`GlassInk`),
les libellés restent blancs ; le cercle du « vu » occupe près des deux tiers de
son bouton. Sous le bandeau d'une fiche : teinte pleine (le bas de l'image s'y
fond exactement), puis une descente en courbe vers `heroDeep` sur la hauteur du
contenu.

### Réglages

Validé le 22 décembre 2026 (`lib/screens/settings/`) : onze pages, en deux
colonnes quand la fenêtre est large. Une seule forme de ligne (`SettingRow`) ;
un choix s'ouvre en petit menu sous sa ligne, un formulaire dans une fenêtre de
verre, jamais de boîte autour d'un groupe. Une page noire et sans image se
déclare par `PlainGround` : ses menus et fenêtres prennent un verre un peu plus
clair, sinon ils s'y fondent.

### Fiche série

Validé en maquette le 22 décembre 2026 (`series_episodes.dart`,
`episode_row.dart`) : la saison entière se lit à l'ouverture, sans défiler. La
rangée s'ouvre sur l'épisode en cours. Pas de résumé d'épisode (retiré le
23 décembre) : le bandeau, plus haut, prend sa place. La teinte à gauche de
l'image est plus légère que sur un film, sauf sur une image claire. « Tout voir » déplie la saison sur place. L'audio et les
sous-titres ont leur propre ligne, toujours sous les boutons, comme sur un film
ou un épisode (choix utilisateur du 25 décembre). « Fins de saison » est une pile, son
texte à droite. Détail : « La fiche d'une série » dans la conception de la 1.0.

### Lecteur

Validé le 12 décembre 2026 (maquettes `kinos-lecteur-maquette.html`, piste
A, et `kinos-lecteur-boutons.html`) : le logo du titre en haut à gauche,
une ligne dessous avec l'heure de fin ; réduire et arrêter en haut à
droite. Image, vitesse et qualité sont derrière les trois points
(`PlayerMoreMenu`). Pas de bouton lecture au centre. En pause, après une
seconde, l'image s'assombrit et une ligne donne le chapitre et le détail
technique, sans synopsis (retiré le 13 décembre). Les icônes sont
dessinées (`PlayerGlyphIcon`) : chacune a son mouvement, joué au clic comme
au raccourci, sans jamais retarder l'action. L'accélération (Espace tenu)
se lit sur la barre de progression : « 2× » à la tête de lecture, la barre
seule, effacée après deux secondes.

Refait pour la 1.0 (22 décembre 2026) : le verre mat de l'app, un voile en bas
et deux ombres de coin, jamais croisés. Le halo des boutons prend les couleurs
du film. La barre est coupée aux chapitres et aux bornes du générique, sans
couleur. Vitesse, qualité, style et recherche de sous-titres, informations :
des pages du menu, au-dessus de la barre. Volume, saut et capture : une petite
gélule en haut au centre.

Fin de lecture : la tuile de l'épisode suivant, ou celle de la fin d'un film,
propose de noter (`EndRatings`). La note est gardée tout de suite ; le « vu »
part après le rapport d'arrêt, une seule fois. Rien en incognito. Une entrée
Letterboxd datée de la veille à sept jours après une séance Kinos la rejoint :
un seul ticket, et la note Kinos l'emporte.

Sous-titres, validé le 15 décembre 2026 : leurs réglages sont une page du
menu ancré au bouton Sous-titres (`PlayerSubtitleMenu`), jamais une fenêtre
au centre du film : l'image et les sous-titres restent visibles pendant le
réglage. Une ligne par réglage, − et + (flèches gauche et droite au
clavier) ; le décalage se lit en clair (« 0,35 s plus tôt »). Le recalage
automatique ne part que sur action de l'utilisateur, jamais seul : la
première demande fait lire tout le fichier au serveur.

### Historique des séances

Validé le 17 décembre 2026, refondu le 19 (études et maquettes
`kinos-ticket-*` dans `docs/superpowers/specs/references/`, étude
`2026-12-19-tickets-collection-etude.md`) : sous « Jour par jour », une
bande de tickets de la période, la plus récente d'abord
(`lib/stats/history/`). Chaque ticket a deux faces, jamais deux largeurs :
le recto est l'affiche en plein cadre avec sa matière, le verso une grille
fixe (titre, séance, réalisation, distribution, note, critique, lieu) ;
on les retourne au R ou à la flèche du coin, et « Lire la suite » ouvre la
critique entière dans un panneau couché. La sorte se lit à la matière :
verre à la maison, billet de cinéma (grain, perforation en points, bas
déchiré), verre éteint ailleurs (l'affiche, elle, garde ses couleurs).
Une seule matière spéciale par ticket, la plus rare l'emporte : fin de série, avant-première (affiche sur métal),
jour de sortie (dorure du logo), oscarisé (tranche dorée), ressortie
(tirage refait à neuf : marge blanche nette, filet, affiche en couleurs
sous un pelliculage brillant, légende en sans-serif), classique. Classique : 50 ans ou plus entre la sortie et la
séance, hors des salles (au cinéma, c'est une ressortie) ; matière « papier
qui vieillit », où l'image reste intacte et seul le papier vieillit
(contour irrégulier propre à la séance, bords jaunis, rousseurs) — la
pellicule sépia qui dénaturait l'affiche est écartée. Une séance Letterboxd
lue par Jellyfin dans les 45 jours de la sortie en salle est au cinéma. Le
N° 1 de l'année et chaque centième sont frappés en or. Un 5/5 est un
modificateur, jamais une matière de plus : nacre sur les clairs de l'affiche
sans matière, or relevé sur les autres, relief et reflet dans la teinte du
film sur les matières déjà dorées ; jamais de bande ni de cadre ajouté, le
platine est écarté. Les effets qui suivent la souris sont figés à l'export
(l'or reste uni). Le verre de chaque ticket reflète les couleurs de
l'affiche, là où elles s'y trouvent — comme les fiches.

Prix (validé le 22 décembre, maquette `kinos-ticket-prix-maquette.html`) :
Oscar, Palme d'or et César du meilleur film ont chacun leur tranche (or, cristal
aux couleurs du film, bronze froissé), dans cet ordre si le film en a plusieurs ;
la ligne gravée les cite tous. Un Emmy (série dramatique, comédie, mini-série) se
pose sur la fin de saison primée ou la fin de série, sans changer leur matière :
le rond de la saison est plein, en or. À 5/5 seulement, le prix se dessine dans
le grain (`PrizeGrain`), à peine visible, plus net sous la souris. Listes
embarquées (`award_lists.dart`, `season_lists.dart`) : à compléter après chaque
cérémonie, avec la version de `SeanceCacheStore`.

Fins de saison (étude du 20 décembre, carte à poinçons) : le dernier épisode
vu de chaque saison finie a son ticket, l'affiche de la saison en plein cadre
et un rond par saison, percé jusqu'à celle-ci ; au dernier épisode d'une
série terminée, la « Fin de série » reprend les affiches des saisons côte à
côte, avec la note de la série entière et un verso qui parle de la série.
Ces tickets sont réunis sur la page de la série (« Fins de saison »).

Collection (« Tout voir › » à côté de « Historique », `collection_screen.dart`) :
tous les tickets du journal, pas seulement ceux de la période, en grille de 6 à
8 colonnes. Filtres par matière (avec leur compte), 5/5, lieu et année,
recherche par titre, tri par date, rareté ou note. Le résultat de chaque
séance est gardé sur le disque (`seance_cache.dart`) : seules les nouvelles,
ou celles d'une série en cours après une semaine, sont relues, par paquets
(`collectionBatch`), un seul à la fois, et les fiches d'épisodes demandées
ensemble — ménager le serveur Jellyfin.
Les épisodes d'une saison font une pile (validé le 22 décembre) : devant,
la fin de saison, sinon le dernier épisode vu avec l'affiche de la saison, et
« 5 épisodes » dans le coin, saison finie ou non. Au clic, sans autre page,
ses tickets se soulèvent et se déplient sur la grille floutée, chacun avec
son numéro d'épisode ; un clic à côté ou Échap les referme. Films et fins de série restent seuls ; les filtres
portent sur les épisodes.

Sur la fiche d'un film ou d'un épisode déjà vu, « Vos séances » (piste A
de `kinos-fiche-seances-maquette.html`, 18 décembre) : ses tickets sous le
synopsis, avant la distribution ; revu, une pile qui s'étale au survol ou
au focus, d'un seul mouvement (jamais refermée entre deux tickets). Ni
sous-titre ni ligne de raccourcis, ici comme dans l'historique (choix
utilisateur). Le bouton Lire garde « Lire » ; son halo, sur une fiche,
est dans la teinte vive. Jamais de sceau ni de talon spécial (écartés). Le partage
s'ouvre en plein cadre, sans fenêtre : l'image (story 9:16) au centre,
les réglages dans une capsule — les deux faces (au choix celle de devant),
recto ou verso seul, toutes les séances d'un film, ou l'affiche plein cadre ;
critique choisie dans la case du verso ; Copier (Ctrl C) met l'image dans le
presse-papiers sans la sauvegarder, Enregistrer (Ctrl S) garde un fichier.
L'affiche choisie est retenue pour la séance.

### Mouvement

Validé le 2 décembre 2026 (planche « Mouvement ») : jamais deux contenus
superposés — l'ancien sort (140 ms, accélère), puis le nouveau entre
(240 ms, décélère). Changement de page : `pageSwapTransition`
(`page_motion.dart`, aussi dans le thème pour toutes les pages) ;
`AnimatedSwitcher` de contenu : `AppMotion.swapIn` / `swapOut`. Seules
deux images peuvent se fondre l'une dans l'autre (bandeau, fond
d'ambiance). Les images et titres partagés volent par-dessus
(`MediaArtwork`) ; depuis le carrousel, l'envol vers la fiche est gardé
tel quel. Menus : déroulés depuis leur bouton, lignes en cascade, fermés
en 90 ms.

### Intro « 1.0 »

Validée le 22 décembre 2026, refaite le même jour (`lib/update_intro/`,
conception `docs/superpowers/specs/2026-12-22-intro-1-0-design.md`). Deux
durées, une seule intro ; le mot est « KINOS », « 1.0 » n'est que son nom.

- **Longue** : au premier démarrage avec un compte (une seule fois, rejouée pour
  tous en v1.0.1), puis pour qui choisit le style « 1.0 » avec l'animation
  « Complète ». Rien devant : la première ligne, tout de suite. Le premier film
  s'ouvre sur sa ligne, chaque film vu est une ligne de lumière, des 5/5
  tirés au hasard s'ouvrent avec leur titre, tout se rejoint dans le faisceau, « KINOS » en verre
  fin s'allume avec ses rayons, et l'accueil s'ouvre. `KINOS_UPDATE_INTRO=1` la
  force sans rien noter, `KINOS_STARTUP_INTRO=films-long` aussi.
- **Courte** (`brief`) : le même style avec l'animation « Rapide ». Quatre films
  au hasard. L'écran est plein de lignes de toutes les
  couleurs dès le début, même sans film connu (`fullCrowd`).
  `KINOS_STARTUP_INTRO=films` la force.
- « Automatique » : la longue au premier lancement depuis le démarrage de
  l'ordinateur, puis la courte. Les deux se jouent pendant que l'accueil charge
  et restent sur le mot s'il n'est pas prêt.
- Les films du démarrage suivant, courte ou longue, se chargent pendant qu'on se
  sert de Kinos (`nextIntroFilmsProvider`).
- La dernière ligne et la lumière de « KINOS » prennent la couleur du dernier
  film ouvert, lue dans son image (`endHues`), avec quelques reflets des autres.
  En noir et blanc : celle du film d'avant.

La galerie ne reste que pour les lancements rapides des autres styles et en secours. Jamais
d'arc-en-ciel dans le faisceau, la brume ou les lettres : quelques teintes, celles
des films ouverts.

### Texte sur image

Les jetons de texte secondaire (`AppColors.textSecondary`, `context.tokens
.heroTextSecondary`) supposent un fond plat : ils n'ont pas de garantie de
contraste sur une jaquette. Sur une image (bandeaux, jaquettes), utiliser
`AppColors.textPrimary` pour le texte principal et `textPrimary` à 75 %
d'opacité pour le texte secondaire, toujours accompagnés d'un voile sombre
dégradé (`AppColors.scrim` à 0,85 en bas vers transparent, sur ~60 % de la
hauteur) qui garantit la lisibilité indépendamment de la dominante de
l'image.

## Conventions

- Riverpod pour tout l'état. Aucun appel `jellyApiProvider` depuis un widget.
- Drift pour la base locale. Toute nouvelle table passe par une migration.
- Les rapports de lecture passent par `playback_queue`, jamais en appel direct.
- Les secrets vont dans `flutter_secure_storage`, jamais dans SharedPreferences.
  Exception temporaire macOS : sans profil Developer ID, le Trousseau est
  inaccessible aux versions ad hoc ; `lib/services/platform_secure_storage.dart`
  remplace le backend par un fichier `credentials.json` local à permissions
  restreintes. À remplacer par le Trousseau dès qu'un Developer ID existe.
- Répondre en français.
- Retouches UI : privilégier le rechargement à chaud Flutter sur l’instance
  ouverte (`flutter attach` si nécessaire), sans relancer Kinos à chaque retouche.

## Périmètre

Films et séries uniquement. Hors périmètre : musique, Live TV, livres,
photos, SyncPlay, contrôle à distance.

Plusieurs profils, et plusieurs serveurs Jellyfin par profil, un seul ouvert à
la fois (v1.0.0). Un serveur Plex se relie de la
même façon (`lib/plex/`, 22 décembre).

**Seerr (Overseerr/Jellyseerr)** est dans le périmètre : demander
l'ajout d'un titre absent de la bibliothèque, suivre le statut d'une
demande, gérer les demandes côté admin. Visible seulement si un
service Seerr est configuré sur le profil actif. Ses identifiants
(clé API, cookie de session) vivent dans `flutter_secure_storage`, au
même titre que Jellyfin et Arr — jamais dans `SharedPreferences`.

## Reste à faire

Module Arr, réécriture UI (langage visuel du projet), renommage
Fladder → Kinos (package, identité, icônes), AniList (`lib/anilist/`),
import Letterboxd (`lib/letterboxd/`), connexion en deux étapes et
releases Windows/macOS sont livrés (v0.12.4 au 8 novembre 2026).
v0.13.0 (12 novembre) ajoute la recherche intégrée à la capsule, les
langues retenues par série et l'intégration Letterboxd publique (notes des
amis, rangées d'accueil) — détail dans `PROJET.md`.
v0.14.0 (12 novembre) ajoute la rangée « Genres » et les pages de genre.
v0.15.0 (16 novembre) nettoie les réglages et étend le langage de mouvement
(fiches, tuiles, démarrage) — détail dans `PROJET.md`.
v0.16.0 (18 novembre) ajoute la page Prochainement (suivis, pages personne,
studio, chaîne et saga, personnes dans la recherche), la nouvelle intro de
démarrage avec ses sons et la synchronisation du journal Letterboxd —
détail dans `PROJET.md`.
v0.17.0 (24 novembre) ajoute le journal de visionnage, la note Kinos, la
page Statistiques, le Wrapped (diapos, musique, export PNG, carte de
décembre) et les critiques Letterboxd des amis — détail dans `PROJET.md`.
v0.17.1 (24 novembre) ajoute la mise à jour intégrée (Windows, macOS) et
répare la connexion Seerr locale et le Finder sous macOS.
v0.17.2 (25 novembre) corrige le faux hors-ligne, l'ouverture sur PC lent et
les teintes du Wrapped sur connexion lente.
v0.17.3 (25 novembre) fiabilise la mise à jour intégrée et allège l'intro.
v0.18.0 (26 novembre) ajoute le menu au clic droit sur les affiches, les
chapitres et l'aperçu au survol dans le lecteur, et le nouvel écran de
chargement.
v0.18.1 (27 novembre) répare la mise à jour intégrée sous Windows.
v0.18.2 (27 novembre) ajoute l'identification manuelle Letterboxd et F11.
v0.19.0 (29 novembre) ajoute l'intro Galaxie (vidéo précalculée sous
Blender, ouverture par une lame de verre), le choix du style de l'intro
(Galaxie, Galerie de verre, Aurore), les sons de l'intro (cloches,
célesta), la deuxième vague du Wrapped, la nouvelle fenêtre de demande
Seerr et l'aperçu au survol du lecteur — détail dans `PROJET.md`.
v0.20.0 (3 décembre) ajoute les fiches teintées, le matériau de verre
unifié, le choix de la date de visionnage et le Wrapped redessiné (tickets
des fidèles et du profil, huit stories, fenêtre d'export), ouvert dès le
3 décembre.
v0.20.1 (3 décembre) ajoute les fonds maillés aux couleurs de l'image sur
les fiches et l'accueil.
v0.20.2 (3 décembre) ajoute le tutoriel de premiers pas et l'aperçu de
l'intro dans les réglages.
v0.21.0 (8 décembre) ajoute la rangée « Du moment », l'index local de la
bibliothèque, les fenêtres à bandeau d'image (`KinosWindow`), la photo de
profil, l'onglet Vignette et les filtres de bibliothèque en menus
déroulants — détail dans `PROJET.md`.
v0.22.0 (13 décembre) ajoute le lecteur redessiné (logo, boutons animés,
menu des trois points, pastille de vitesse), la tuile de l'épisode suivant
et répare les sous-titres (réglages, téléchargement) — détail dans
`PROJET.md`.
v0.22.1 (14 décembre) allège la charge du serveur : une seule synchro par
saison marquée, requêtes étalées — détail dans `PROJET.md`.
v0.22.2 (14 décembre) ajoute la recherche dans les réglages et la lecture
au clic sur un épisode, remonte « Continuer à regarder », allège encore le
serveur et fiabilise la mise à jour Windows — détail dans `PROJET.md`.
v0.23.0 (15 décembre) ajoute le recalage automatique des sous-titres, leurs
réglages dans le menu du lecteur et la reprise au clic dans « Continuer à
regarder » — détail dans `PROJET.md`.
v0.24.0 (19 décembre) ajoute les tickets du journal refaits (recto-verso,
matières, 5/5, papier qui vieillit), le partage à deux faces avec copie, une
clé TMDB facultative, la relecture du journal Letterboxd et le K en verre —
détail dans `PROJET.md`.
v0.25.0 (20 décembre) ajoute les tickets de fin de saison et de fin de série,
le choix de l'affiche d'une saison, toutes les affiches au partage et la revue
de la fiche film — détail dans `PROJET.md`.
v0.25.1 (20 décembre) ajoute le format de projection, la citation sur
l'affiche, sa propre affiche, la ressortie refaite à neuf et le grain nacré des
5/5 — détail dans `PROJET.md`.
v0.25.2 (21 décembre) ajoute la page Collection (tous les tickets) et répare
l'actualisation du journal Letterboxd — détail dans `PROJET.md`.
v0.25.3 (21 décembre) ajoute le filtre de type de la Collection, le choix
d'affiche retenu à la sortie du partage (clé TMDB pour tous les profils) et
répare la bande noire de la Collection, le plantage du partage et les faux
doublons du journal — détail dans `PROJET.md`.
v1.0.0 (22 décembre) ajoute la nouvelle direction artistique, plusieurs serveurs
par profil, Plex, « Votre fil », le lecteur, les réglages et la fiche série
refaits, et l'intro de la mise à jour — détail dans `PROJET.md`.
v1.0.1 (22 décembre) met les mêmes boutons de pistes sur toutes les fiches et
rejoue l'intro une fois.
v1.0.2 (23 décembre) fait de l'intro « 1.0 » un style au choix, ajoute la Palme,
le César et les Emmy sur les tickets, le défilement doux et répare les pages
personne sur Plex.
v1.0.3 (23 décembre) ajoute le nouvel essai à la main quand Letterboxd refuse et
répare la tranche des tickets primés.
v1.0.4 (23 décembre) répare les pages « Voir tout » vides et ne cherche les mises à
jour qu'à l'ouverture de Kinos.
v1.0.5 (25 décembre) répare l'enregistrement des séances (absent depuis la
v0.18.0), le cache d'images et cinq pertes de données, et suit la cadence de
l'écran sous Linux.
v1.0.6 (25 décembre) ajoute le mode léger à deux paliers, pour les petits PC
et une éventuelle version TV.
La vue qBittorrent dédiée et la blocklist Arr sont abandonnées, hors périmètre.
Les clients et identifiants qBittorrent existants ne sont pas supprimés.

Feuille de route, priorité validée le 29 octobre 2026 :

- [ ] Stabilisation de Kinos normal : fluidité, navigation, lecteur.
      Seerr est validé sur le vrai serveur (décembre 2026)
- [x] AniList : mapping d'identifiants, plages manuelles, liens conservés
      hors ligne, synchronisation des épisodes marqués à la main
- [x] Import Letterboxd : alimente le profil de goût, jamais les
      candidats recommandés
- [x] Plusieurs serveurs par profil, Jellyfin et Plex : validés par
      l'utilisateur sur ses vrais serveurs (22 décembre 2026), changement
      pendant un film, retrait et modification des fiches Plex compris
      (v1.0.0).
      Conception Plex :
      `docs/superpowers/specs/2026-12-21-plex-design.md`
      Conception :
      `docs/superpowers/specs/2026-12-21-profil-multi-serveurs-design.md`
- [ ] Extension compagnon Jellyfin (marquage par lot, bibliothèque
      partagée entre profils, garde-fou de charge) : proposée le
      14 décembre 2026, place dans l'ordre à décider après mesure.
      Feuille de route :
      `docs/superpowers/specs/2026-12-14-extension-compagnon-feuille-de-route.md`
- [ ] Mode salon (double densité, déjà porté par le thème — reste
      l'activation/bascule de bout en bout), après stabilisation
- [x] Tutoriel de premier démarrage (`lib/onboarding/`), livré en
      v0.20.2. Une fenêtre de verre, une fois par profil
      (existants compris) : apparence, lecture, Seerr et Prochainement,
      Letterboxd, AniList, Sonarr/Radarr (administrateurs). Tout peut être
      passé ; relançable depuis les réglages du profil. Les formulaires
      sont ceux des réglages, jamais des copies. Sans raccourcis affichés
      (choix utilisateur) ; conception dans `docs/superpowers/specs/`
- [ ] Version TV (après stabilisation et mode salon) : Android TV,
      Google TV et Fire TV en priorité ; Tizen possible mais projet à
      part (lecteur AVPlay, profil de codecs, dépendances à porter) ;
      webOS et tvOS écartés. Le HDR y est jugé indispensable (TV HDR,
      box trop faibles pour un tone mapping 4K, Dolby Vision profil 5) :
      le lecteur TV affiche la vidéo dans une surface native (ExoPlayer /
      Media3 sur Android, AVPlay sur Tizen) avec l'UI Flutter par-dessus
      — exception assumée à « pas de passthrough », limitée à la TV.
      Valider tôt la lecture et le HDR sur une vraie box
- [ ] Version distribuable propre, en toute fin : validation globale,
      rangement des modifications, traductions, sécurité et licences

En attente pour la version distribuable finale :

- [ ] Traductions : le français et l'anglais sont complets ; les autres langues,
      héritées d'amont, retombent sur l'anglais (plus de 130 messages chacune)
- [ ] Captures d'écran du README à refaire avec l'interface de la 1.0

Dette connue :

- [ ] ~20 fichiers d'overlays/indicateurs du lecteur vidéo (volume,
      luminosité, vitesse, capture d'écran, plein écran audio,
      sélecteur de sous-titres) en couleurs/rayons bruts plutôt qu'en
      jetons du thème
- [ ] `localPin` (verrouillage local de l'app) stocké en clair sur
      disque — risque moindre qu'un secret de compte distant, mais pas
      blanchi
- [ ] Identifiants macOS dans un fichier local plutôt que le Trousseau
      (cf. Conventions), en attendant un Developer ID
