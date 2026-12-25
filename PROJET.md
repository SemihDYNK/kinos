# État des lieux — Kinos

Dernière mise à jour : 2026-12-22 (v1.0.0). Les
sections par module datent en partie du 2026-10-08 ; les sections de version
qui suivent disent ce qui a changé depuis. Ce document est un instantané factuel
pour reprendre le travail sans repartir de zéro. Il ne répète pas les
règles et contraintes de `CLAUDE.md` (zones de fork, contraintes mpv/HDR,
direction UI, conventions, feuille de route déclarée) — seulement l'état
réel du code : ce qui est implémenté, comment, et ce qui reste à faire.

## Concept de l'app

Kinos est un client Jellyfin desktop, fork de Fladder (GPL-3.0-only).
Développé et utilisé d'abord sous Linux (CachyOS/Hyprland, AMD RDNA2) ;
les versions publiées depuis v0.12.0 visent Windows et macOS. Périmètre : **films et séries
uniquement** — musique, Live TV, livres, photos, SyncPlay et contrôle à
distance sont explicitement hors scope, bien que largement présents dans
le code hérité d'amont (encore branché, juste jamais utilisé par ce fork ; le
code mort, lui, a été retiré le 25 décembre 2026).
Plusieurs profils ; chacun peut relier plusieurs serveurs, Jellyfin ou Plex.

Trois intégrations serveur composent l'app :
- **Jellyfin** — le cœur : authentification, bibliothèque, lecture,
  rapports de visionnage, synchronisation/téléchargement offline.
- **Arr (Sonarr/Radarr)** — gestion de la file de téléchargement, du
  calendrier de sorties et de la recherche interactive de releases,
  depuis l'app plutôt que depuis les interfaces Sonarr/Radarr natives.
- **Seerr (Overseerr/Jellyseerr)** — demander l'ajout d'un titre absent
  de la bibliothèque, suivre son statut, gérer les demandes côté admin.

Deux intégrations de compte externes s'y ajoutent : **AniList** (suivi
de progression des séries) et **import Letterboxd** (profil de goût).

Direction produit : UI desktop sans concession (pas de navigation basse,
survol partout, clic droit, raccourcis visibles, focus clavier directionnel
sur tout élément interactif dès le premier écran), austère dans les
éléments mais typographiquement affirmée. Une UI "mode salon" à double
densité est prévue, portée par le même code (cf. `AppDensity`).

## Vue d'ensemble technique

- ~1850 commits depuis le fork d'amont. Stack : Flutter 3.47.0 (fvm),
  Dart 3.13.0, Riverpod 2.6.1, Drift 2.28.1, auto_route 10.1.2,
  dart_mappable 4.6.0, chopper 8.3.0 (clients API générés), media_kit
  1.2.2 (via mpv), flutter_secure_storage 10.3.1, Freezed 3.1.0.
- *Au 3 décembre 2026 : **1267 tests** passaient (relevé de session,
  avant la v0.21.0). Le détail ci-dessous date d'octobre.*
- **640 tests** passaient en octobre (74 fichiers de tests, en forte hausse depuis le
  dernier instantané — 412 au 23 septembre, +99 pour Seerr, +quelques
  dizaines pour la migration/résilience des identifiants, puis +30 pour
  la découverte Seerr et sa migration Drift). Répartition
  large : `test/arr/`, `test/recommendations/`, `test/seerr/` (8
  fichiers, 99 tests), `test/providers/` (migration et résilience des
  identifiants Jellyfin/Seerr), `test/widgets/`, `test/database/`,
  `test/models/`, `test/services/`, `test/theme/`, `test/bootstrap/`.
  **Zéro test** reste sur le système de synchronisation/téléchargement
  offline (~1300+ lignes, `sync_provider.dart` et alentours).
- `flutter analyze` : **37 issues stables**, toutes `info`/`warning`
  préexistantes (style `curly_braces_in_flow_control_structures` dans
  `service_provider.dart`, un `prefer_const_constructors`, un
  `unused_import` dans un test Arr). Origine jamais tracée précisément,
  seulement confirmées non régressives à chaque session.
  *Au 2026-11-12 : 156 fichiers de test (dont `test/anilist/` et
  `test/letterboxd/`, 26 fichiers à eux deux) ; le nombre de tests n'a pas
  été recompté.*
- CI : une seule chaîne, `.github/workflows/desktop-test.yml` (celles
  héritées d'amont ont été retirées le 2026-12-25) : analyse et tests sur une PR ou `main` ; sur tag `v*`
  (ou à la main, sans release), builds Windows/macOS/Linux en plus, puis
  release GitHub avec `kinos-windows-x64-portable.zip`,
  `kinos-macos-universal.zip` et `SHA256SUMS.txt`. Le tarball et
  l'AppImage Linux sont construits et validés mais pas publiés.
- Le lot découverte Seerr, non committé au 2026-10-08, a été intégré
  depuis (`1c0d0942` / `35216f93`). `AGENTS.md` est une copie de
  `CLAUDE.md`.

## À venir

- **Prix sur les tickets** (`lib/stats/history/awards.dart`, `award_lists.dart`,
  `award_paint.dart`) : Palme d'or, César et Emmy rejoignent l'Oscar ; dessin du
  prix dans le grain à 5/5 ; ligne « Prix » au verso ; filtres par prix dans la
  Collection, dont le cache est relu une fois (`collection:v2`). Huit Palmes
  manquantes (1972 à 1982) ajoutées à `palmeDor`, qui sert aussi « Du moment ».

## v1.0.6 (25 décembre)

Mode léger (`lib/theme/light_mode.dart`, Réglages › Apparence › Petit PC),
pour les petits PC et une éventuelle version TV. `LightMode` (off, medium,
strong) est gardé dans les préférences locales et transmis aux surfaces par
`LightModeScope`. Moyen : `PosterHalo` ne s'allume pas, les fonds maillés
de l'accueil et des fiches perdent leurs zones, l'intro passe en rapide
(`lightIntroMode`), l'aperçu de la barre ne s'ouvre pas sans trickplay du
serveur. Fort : `FrostedSurface` et `BareGlass` sans `BackdropFilter`
(`AppGlass.flatVeil`), ancienne intro, mise à l'échelle mpv du profil
`fast` (`gpu-next` gardé).

## v1.0.0 : plusieurs serveurs par profil

Un profil Kinos relie plusieurs serveurs Jellyfin, un seul ouvert à la fois.
Conception et plan : `docs/superpowers/specs/2026-12-21-profil-multi-serveurs-design.md`
et `docs/superpowers/plans/2026-12-21-profil-multi-serveurs.md`. Sur un vrai
deuxième serveur, l'utilisateur a validé les affiches des tickets, l'ouverture
d'une fiche depuis un ticket, la pastille « Déjà vu », le changement de serveur
pendant un film et le retrait d'un serveur (22 décembre).

- **Profil** (`lib/profiles/servers/`) : `KinosProfile` et ses
  `ProfileServer`. Le serveur d'origine a la clé vide : les données d'avant
  gardent leur forme. Ajout, renommage et retrait par `ServerLinker`,
  changement par `ServerSwitcher` (le film en cours est noté d'abord, 5 s au
  plus). `ServerSession` et `onThisServer` arrêtent une tâche si le serveur
  change en route.
- **Écrans** : Réglages › Profil › Serveurs, choix du serveur dans le menu de
  la bulle du profil dès deux serveurs, une tuile par profil à la connexion.
- **Barre latérale refaite** (21 décembre, `profile_menu.dart`) : en haut,
  seulement des pages (Accueil, bibliothèques, Demandes, Prochainement,
  Statistiques, Téléchargements — l'ancien « Arr »), la page ouverte allumée.
  Le K règle la largeur de la barre (raccourci Q). Plus de chevron ni de ligne
  du serveur.
- **Bulle du profil** (`profile_bubble.dart`), en haut à droite, à la hauteur
  de la capsule : la photo presque au bord, un menu avec les serveurs et
  « Changer de profil ». Absente des fiches, comme la capsule.
- **Passage d'un serveur à l'autre** (`server_passage.dart`, piste B de
  `kinos-changement-serveur-maquette.html`) : deux lames de verre se ferment
  en biais, le nom du serveur s'écrit, l'accueil change derrière, puis elles
  s'ouvrent quand il est lu et l'image du bandeau chargée (8 s au plus). Le
  verre est une image réduite et floutée une fois, jamais un `BackdropFilter`.
- **Journal** : chaque séance retient ses serveurs. Les serveurs fermés sont
  relus au plus toutes les 12 h (`OtherServersBackfill`). Une séance vue sur
  deux serveurs à un jour près ne compte qu'une fois.
- **Tickets depuis n'importe quel serveur** (`ServerItemResolver`) : le titre
  est retrouvé ici par TMDB (film), ou par série, saison et numéro (épisode).
  Affiche : celle d'ici, sinon celle du serveur d'origine, sinon TMDB. Absent
  d'ici, « Ouvrir sur <serveur> » change de serveur puis ouvre la fiche
  (`open_elsewhere.dart`).
- **« Déjà vu »** (`lib/stats/seen_elsewhere.dart`) : pastille sur les films et
  épisodes vus sur un autre serveur. Un film, ou une série dont un épisode a
  été vu, n'est plus recommandé ; les films comptent dans les goûts.
- **TMDB des séries** : demandé seulement à partir de deux serveurs. Les
  épisodes déjà au journal le reçoivent à la première relecture de leur
  serveur, y compris ceux notés par Kinos.
- **Limite** : les tickets de fin de saison et de fin de série d'une série
  absente du serveur ouvert y paraissent comme des tickets ordinaires.

## v0.25.3 (21 décembre)

- **Collection** : filtre « Type » (`HistoryFilter`, sans « Ailleurs » : c'est
  « Lieu »). La page est en plein cadre sous la capsule du haut
  (`CatalogNavigationBar`, comme Statistiques) et se range elle-même : le
  `Padding` du shell laissait une bande noire et décalait la superposition des
  menus de 100 px.
- **Partage** : l'affiche et le cadrage choisis sont retenus à la sortie de la
  page (`_pending`, `_flushLooks`), pas au geste : les vignettes se
  réordonnaient sous la main. Pour un film de la bibliothèque, la clé TMDB
  complète la liste de Jellyfin (réservée aux administrateurs). Le `clamp` sur
  zéro affiche plantait la page (« Invalid argument(s): 0 »).
- **Journal** : `workKeys` relie les séances d'une même œuvre par identité,
  identifiant Jellyfin, TMDB, ou titre et année ; les faux doublons
  Jellyfin/Letterboxd disparaissent à la prochaine relecture.

## v0.25.2 (21 décembre)

- **Collection** (`lib/stats/history/collection_screen.dart`, route
  `CollectionRoute` écrite à la main) : tous les tickets du journal en grille
  de 6 à 8 colonnes ; filtres par matière (avec leur compte), 5/5, lieu et
  année ; recherche par titre ; tri par date, rareté ou note. Les séances se
  lisent par paquets de 40 (`collectionBatch`) pour limiter les demandes à
  Seerr. `watchResolvedSeance` en est la partie légère (lieu et matière, sans
  image).
- **Letterboxd** : après la relecture du journal ou un import, la liste des
  séances (`viewingEventsProvider`) est relue ; avant, rien ne s'actualisait
  avant un redémarrage.

## v0.25.1 (20 décembre)

- **Tickets** : format de projection (`SeanceFormat`, 12 formats, dans la
  tête du ticket, réglé au partage ou au clic droit) ; citation sur l'affiche
  (`SeanceQuote` : texte, police, taille, placement ; encre de la matière) ;
  « Mon affiche… » (fichier local) ; lieu de la séance corrigé au partage ;
  ressortie refaite à neuf (marge nette, filet, pelliculage) ; grain nacré
  des 5/5 (or sur l'or). Étude `2026-12-20-formats-projection-etude.md`.
- **Partage** : panneaux repliables (Critique et Citation à gauche, Affiche et
  Séance à droite), trois lignes de vignettes ; la critique agrandie ne coupe
  plus de mot.
- **Seerr** : un titre déjà disponible ouvre sa fiche de bibliothèque.
- **Fiche série** : le ticket de fin de série est aussi sur sa page.

## v0.25.0 (20 décembre)

- **Fins de saison** (`SeanceSpecial.seasonFinale`, `seriesEndsProvider` dans
  `lib/stats/history/history_providers.dart`) : le dernier épisode vu de
  chaque saison finie donne un ticket « carte à poinçons » (affiche de la
  saison en plein cadre, un rond par saison). La dernière saison d'une série
  en cours ne compte qu'à 21 jours du dernier épisode. Le dernier épisode
  d'une série « Ended » est la « Fin de série » : affiches des saisons côte à
  côte, verso de la série (années, saisons, épisodes, chaîne, casting), note
  de la série entière. Ordre de rareté : fin de série, fin de saison,
  avant-première, jour de sortie, oscarisé, ressortie, classique.
- **Page d'une série** : section « Fins de saison » (`SeriesEndsSection`).
- **Partage** : jusqu'à 150 images par type (Jellyfin et TMDB), quatre lignes
  de vignettes puis « Voir plus » ; choix de l'affiche de chaque saison, gardé
  par saison (`seasonLookKey`).
- **Fiche film** (revue du 20 décembre, maquette
  `kinos-fiche-film-revue-maquette.html`) : « Vos séances » est sous le
  bandeau (`MediaDetailScaffold.afterHero`) et ne l'agrandit plus ; « tout
  voir » suit « Casting & équipe » ; la saga tient sur une ligne
  (`RecommendationTileGrid.maxRows`) ; Informations : libellés lisibles, filet,
  « Note » ; note en « ★ 7,8 » (`buildMediaMetaLine`) ; « Voir plus » aligné ;
  libellés des pistes plus clairs (`LabeledSelector`).
- **Tickets** : « Ailleurs » garde les couleurs de l'affiche (le verre seul
  est éteint) ; un classique compte son âge depuis l'année la plus ancienne
  connue.

## v0.24.0 (19 décembre)

- **Tickets du journal** (`lib/stats/history/`) : recto (affiche + matière) et
  verso (grille fixe : titre, séance, réalisation, distribution, note,
  critique, lieu), retournement au R ou à la flèche du coin, critique entière
  dans un panneau couché. Fini le faux code-barres et les tickets larges.
  Étude : `docs/superpowers/specs/2026-12-19-tickets-collection-etude.md` ;
  maquettes dans `docs/superpowers/specs/references/kinos-ticket-*`.
- **Matières** : avant-première (affiche sur métal, masque de luminance),
  jour de sortie (dorure du logo), ressortie (vieux tirage), classique à
  50 ans (`AppHistoryLayout.classicYears` : papier qui vieillit, contour
  irrégulier tiré de la séance), fin de série (saisons poinçonnées), oscarisé
  (tranche dorée, liste dans `lib/seasonal/`). Une seule matière par ticket,
  la plus rare l'emporte. N° 1 et centièmes frappés en or.
- **5/5** : modificateur, pas une matière (nacre sans matière, holo champagne,
  tirage doré, tranche dorée, relief et reflet couleur du film sur or).
- **Lieu** : une séance Letterboxd lue par Jellyfin dans les
  `cinemaOnlyDays` (45) après la sortie en salle est au cinéma ; la ligne du
  cinéma donne sortie, écart et durée (Seerr).
- **Partage** : deux faces, Devant, éventail « Toutes vos séances », Copier
  (Ctrl C : `wl-copy`/`xclip`, `osascript`, PowerShell), affiche et cadrage
  gardés par séance, clé TMDB facultative (`tmdb_key_store.dart`).
- **Letterboxd** : relecture du journal 15 minutes après un film, bouton
  « Relire Letterboxd ».
- **Marque** : K en verre (`KinosGlassMark`), icônes depuis
  `tools/icons/render_icons.sh`.

## v0.23.0 (15 décembre)

- **Recalage automatique des sous-titres** (`lib/playback/subtitle_align.dart`,
  `subtitle_auto_sync.dart`) : compare les horaires de répliques à une autre
  piste texte intégrée, hors fil UI ; décalage et vitesse (23,976/24/25),
  refus clair si la confiance est faible. Sur action seulement : la première
  demande fait lire tout le fichier au serveur. Sans effet sur les pistes
  image, les titres hors ligne ou sans autre piste texte. Mesures et étude :
  `docs/superpowers/specs/2026-12-14-recalage-automatique-sous-titres.md`.
- **Menu Sous-titres** (`player_subtitle_menu.dart`) : les réglages sont une
  page du menu ancré ; la fenêtre centrale est supprimée.
- **Calage retenu** par titre et par piste (`subtitle_delay.dart`) : décalage
  et vitesse, sans fuite vers l'épisode suivant.
- **Clics** : un clic dans « Continuer à regarder » relance la lecture ; un
  double-clic dans le lecteur ne met plus en pause (`pointer_clicks.dart`).

## v0.22.2 (14 décembre)

- **Accueil** : « Continuer à regarder » monte sur le bas du bandeau
  (`AppHeroLayout.rowOverlap`) ; image et textes du carrousel ne bougent
  pas (choix utilisateur).
- **Épisodes** : dans la fiche d'une série, clic ou Entrée lance
  l'épisode ; sa fiche s'ouvre depuis le menu du clic droit.
- **Recherche dans les réglages** (`lib/screens/settings/search/`) : toute
  nouvelle ligne de réglage s'ajoute aussi à `settings_search_index.dart`.
- **Charge du serveur** : l'accueil charge une fois au démarrage, puis
  seulement ce qui est dû (`home_freshness.dart`) ; un titre marqué ne
  relit que lui-même dans le journal ; totaux non lus plus demandés.
- **Mise à jour Windows** : Kinos attend le verrou du script, plus son
  journal ; un journal occupé n'interrompt plus rien.

## v0.22.1 (14 décembre)

- **Marquage d'une saison** : chaque épisode marqué relançait une synchro
  complète de la bibliothèque, et les synchros remplacées continuaient.
  Une seule synchro par lot désormais, 20 s après le dernier marquage
  (`libraryMarkQuiet`) ; épisodes marqués deux par deux.
- **Requêtes étalées** (`lib/util/request_pacing.dart`) : six listes à la
  fois ; fiches, recherche et actions passent devant. Une lecture sans
  réponse est renvoyée après 15 s puis 60 s, si le serveur répond à un
  petit test.
- **Extension compagnon** : feuille de route dans
  `docs/superpowers/specs/2026-12-14-extension-compagnon-feuille-de-route.md`.

## v0.22.0 (13 décembre)

- **Lecteur** (`video_player_controls.dart`) : logo et heure de fin en
  haut, icônes dessinées et animées (`player_glyphs.dart`), menu des trois
  points (`player_more_menu.dart`), écran de pause sans synopsis
  (`player_pause_details.dart`), pastille de vitesse en haut au centre.
  Maquettes : `docs/superpowers/specs/references/kinos-lecteur-*.html`.
- **Épisode suivant** : tuile de verre sur la vidéo en plein cadre
  (`video_player_next_wrapper.dart`). Entrée lance, Échap reste.
- **Réglages des sous-titres** transmis à mpv
  (`mpv_subtitle_style.dart`) : il les dessine lui-même sur ordinateur.
- **Téléchargement des sous-titres** : Jellyfin répond 204 même en cas
  d'échec. Kinos récupère donc le fichier, l'affiche depuis une copie
  locale, puis l'envoie au serveur. Le lecteur n'a pas de `Scaffold` :
  pas de `SnackBar` là, les messages vont dans la fenêtre.
- **Accueil** : « À suivre » pour un épisode non commencé.

## v0.21.0 (8 décembre)

- **Rangée « Du moment »** (`lib/seasonal/`) : une période de l'année à la
  fois (`Season.at`), films de la bibliothèque puis à demander (Seerr),
  silencieuse hors période ou sous six titres.
- **Index local de la bibliothèque** : synchronisation incrémentale, lue
  par les rangées de l'accueil — conception et mesures dans
  `docs/superpowers/specs/2026-12-07-index-bibliotheque-design.md`.
- **Fenêtres** (`lib/widgets/shared/kinos_window.dart`) : titre sur son
  image, raccourcis en pied. Collections, playlists, métadonnées,
  téléchargements, connexion rapide, profils.
- **Photo de profil** (`lib/profiles/profile_photo*.dart`), enregistrée
  sur Jellyfin ; **onglet Vignette** (image Thumb) dans l'éditeur.
- **Bibliothèques** : `FilterMenu`, plus de panneau latéral ni de dialogue.
- La page saison est supprimée : la fiche série s'ouvre sur la saison.
- À noter : sur desktop, Favoris et Téléchargements n'ont pas d'entrée
  dans la barre latérale.
- **Genres** : un genre ouvert depuis « Séries » n'affiche plus les rangées
  Letterboxd (films seuls) ; depuis les Statistiques, films seulement. Le
  mélange films/séries signalé le 3 décembre n'a pas été reproduit ; ces
  deux incohérences en sont peut-être la cause (non confirmé).
- **Letterboxd, amis** : la synchronisation s'arrêtait vers 30 amis sur 65
  (vérification anti-robots). Elle reprend là où elle s'est arrêtée,
  demande moins par passage, lit les critiques plus anciennes aux passages
  suivants (30 pages au plus par synchro) et en rattrape un peu à chaque
  lancement.
- **Rangée « Du moment »** : gardée sur disque entre deux lancements ; un
  titre demandé à Seerr en sort aussitôt.
- **Index** : « vu » répercuté tout de suite, « Vider le cache de la
  bibliothèque » dans les réglages ; « À découvrir » lit le même index
  (`discovery_library.dart` supprimé). Relevé de départ dans § Mesures.
- **Boutons de verre** (règle dans `CLAUDE.md`, validée le 8 décembre) :
  lueur qui suit la courbe, point de brillance unique, bouton Lire monté
  dans une bande de verre ; même lumière sur sélecteurs, onglets, puces,
  cœur du carrousel et fiches Sonarr/Radarr. Image de la fiche série
  prolongée jusqu'à 86 %, comme les films.
- **Réglages** : page des rangées d'accueil avec l'en-tête commun.

## v0.20.2 (3 décembre)

- **Tutoriel de premiers pas** (`lib/onboarding/`) : voir § Tutoriel de
  premier démarrage.
- **Aperçu de l'intro** depuis les réglages.
- Focus clavier gardé sur le bouton principal (« Commencer » / « Passer »).
- Non vérifié à l'écran : le changement d'utilisateur depuis l'écran de
  verrouillage.

## v0.20.1 (3 décembre)

- **Fonds maillés** aux couleurs de l'image sur les fiches et l'accueil
  (`HomeMeshPainter`, `meshZones`, `pageMeshZones` ; règles dans
  `CLAUDE.md`).

## v0.20.0 (3 décembre)

- **Wrapped redessiné**, ouvert dès le 3 décembre : tickets de verre des
  réalisateurs et acteurs, profil de spectateur en ticket, huit stories,
  fenêtre d'export (stories ou diapos, choix par acte).
- **Fiches teintées** façon Apple Music, matériau de verre unifié, capsules
  en gélule (`GlassTabs`).
- **Journal** : date de visionnage au choix, saison entière marquée d'un
  coup. Saisons en capsule, épisodes sans spoil.
- **Mouvement** : jamais deux contenus superposés, menus en cascade.

## v0.19.0 (29 novembre)

- **Intro Galaxie** (style par défaut sous Linux ; ailleurs la galerie, la
  vidéo faisant tomber Kinos au lancement sur le Mac de la CI) : version longue précalculée sous
  Blender (`tools/blender/intro_concepts.py`, concept v6, Cycles HIP),
  jouée par mpv et teintée à l'affichage d'une rotation de teinte vers la
  dominante (`startup_video.dart`). Un seul fichier
  (`assets/intro/intro.mp4`) : boucle d'attente, intro, boucle de fin de
  secours, lame de verre. L'ouverture découpe la vidéo le long de l'arête
  arrière de la lame d'après sa trace (`assets/intro/blade_track.json`),
  l'accueil derrière, sous une traînée de lumière.
- **Attentes** : la vidéo s'arrête sur sa première ou sa dernière image et
  Kinos la pousse d'un zoom lent, parti à la vitesse de la caméra ; la
  lame part dès que l'accueil est prêt. L'accueil se construit 0,9 s avant
  la fin de l'intro, pendant que mpv joue encore.
- **Style de l'intro** (`StartupIntroStyle`) : Galaxie, Galerie de verre,
  ou Aurore, l'intro de la v0.18.2 gardée telle quelle
  (`lib/screens/shared/classic/`, temps d'origine dans `AppClassicIntro`).
  Les lancements rapides gardent l'intro calculée.
- **Galerie de verre** : travelling dans une galerie de lames de verre
  (`shaders/startup_liquid.frag`, plans empilés, lames qui s'allument une à
  une, irisées aux teintes du film), le K rétroéclairé au fond, rayons et
  poussière, reflet d'objectif au clap (`StartupAurora.galleryAt`). Sons :
  nappe de cristal et bol chantant dès le noir, célesta et interrupteur au
  clap, ouverture silencieuse (`startup_sounds.dart`, CC0 crédités dans
  `NOTICE`). Les autres pistes explorées restent sur des branches locales
  (`intro/*`).
- **Wrapped** : quatre actes ; heures et jours de visionnage, rythme et
  séries terminées, profil de spectateur et sa story d'archétype, l'an
  prochain ; puis l'an dernier, tour du monde (pays de production en cache
  `film-facts:v3`), records, chaîne, anime (genre ou catalogue AniList),
  séries laissées en chemin, séries qui reviennent (frise Prochainement),
  âme sœur cinéphile (`wrapped_more.dart`, `wrapped_slides_more.dart`).
- **Seerr** : fenêtre de demande « cinéma » (`seerr_request_popup.dart`)
  avec profil de langue Sonarr.
- **Lecteur** : aperçu au survol avec timecode sur l'image et trickplay
  local (`seek_preview.dart`).
- **Letterboxd** : séries reconnues (`tmdb:tv`), tolérance de date selon le
  pays.
- **Fermeture** : sortie directe (`hard_exit.dart`) et lecteurs d'appoint
  libérés avant la fenêtre ; fondus arrêtés quand leurs lecteurs le sont.

## v0.18.2 (27 novembre)

- **Letterboxd** : identification manuelle (`letterboxd_identify_dialog.dart`)
  pendant l'aperçu et sur l'import enregistré (bibliothèque puis TMDB par
  Seerr) ; rapprochement tolérant à un an près s'il n'y a qu'un candidat ;
  filtre des non reconnus.
- **F11** : raccourci global « Plein écran » (`GlobalHotKeys.fullScreen`,
  carte d'énumération ajoutée à la main dans le `.g.dart`).

## v0.18.1 (27 novembre)

- **Mise à jour intégrée (Windows)** : PowerShell lancé détaché (sans
  console) mourait aussitôt ; Kinos essaie maintenant `cmd /c start`, puis
  le shell, puis le lancement direct, et garde le premier dont le script
  note son départ (verrou : un seul remplacement). Le test CI Windows passe
  par ce même chemin détaché.

## v0.18.0 (26 novembre)

- **Menu contextuel** (`lib/screens/shared/media/item_context_menu.dart`) :
  clic droit ou touche Menu / Maj+F10 sur les tuiles de l'accueil ; en-tête
  du titre, seule l'action « vu / non vu » utile, « Supprimer » à part en
  rouge. Les menus en verre s'ouvrent en 140 ms depuis le point d'appel.
- **Lecteur** : temps de part et d'autre de la barre, transport à gauche,
  options et volume à droite ; chapitre précédent / suivant ; boutons
  d'épisode absents sur un film. Film ouvert en pause jusqu'au réglage des
  pistes ; annulation du chargement mémorisée (elle arrête le lecteur).
- **Aperçu au survol** (`seek_preview.dart`) : sans trickplay, un mpv caché
  et muet ouvre le même fichier (lecture directe ou hors ligne seulement) et
  tire des vignettes de 320 px. Fermés avant la fenêtre (SIGSEGV sinon).
- **Écran de chargement** (`playback_loading_screen.dart`) : plein cadre,
  image qui avance, logo ou titre, trait de progression, Échap.

## v0.17.3 (25 novembre)

- **Mise à jour intégrée** : sous Windows, le téléchargement allait à 100 %,
  Kinos se fermait et rien ne se passait. Kinos ne quitte plus qu'une fois
  le script démarré ; chaque étape est notée dans `kinos-update.log`
  (dossier temporaire) ; un Kinos qui ne se termine pas est arrêté au bout
  de 20 s ; copie par robocopy ; relance dans tous les cas ; une mise à jour
  qui n'a pas pris est signalée au lancement suivant. Scripts testés pour de
  vrai (macOS en local et en CI, Windows en CI).
- **Intro** : l'aurore est peinte dans une image de 256 px puis agrandie
  (le clap seul ramait sous Windows).

## v0.17.2 (25 novembre)

- **Connectivité** (`connectivity_provider.dart`, `api_provider.dart`) : une
  réponse réussie ne relance plus la sonde (sauf hors ligne) ; sonde à 6 s
  au lieu de 2 ; sur ordinateur, un « pas de réseau » du système est vérifié
  auprès du serveur. Les 404 journalisent méthode et chemin.
- **Démarrage** : si l'attente du calme expire avec des images à plus de
  66 ms en moyenne, l'ouverture saute le faisceau (constaté sous Windows :
  raster 110–165 ms par image).
- **Wrapped** : teintes publiées au fil de l'extraction (prioritaires
  d'abord) et extraites d'images réduites ; acte III « Le palmarès » ;
  titres d'une ligne réduits pour tenir.

## v0.17.1 (24 novembre)

- **Mise à jour intégrée** (`lib/update/`) : sous Windows et macOS, la
  nouvelle version est proposée une fois par lancement depuis l'accueil
  (ignorable par version), et dans Réglages → À propos. Téléchargement,
  vérification contre `SHA256SUMS.txt`, extraction (`ditto` sur macOS),
  puis un script remplace l'app en place et la relance.
- **Notes de version** : écrites à la main dans `docs/releases/<tag>.md`,
  publiées par la CI et affichées par la mise à jour intégrée.
- **Seerr** : connexion locale réparée (les champs d'un onglet gardaient les
  contrôleurs de l'onglet précédent, corrigé dans `OutlinedTextField`) ;
  adresse ramenée à la racine du serveur ; pas de HTML brut dans les
  erreurs ; plus d'exception au démarrage sans serveur.
- **macOS** : droit `files.user-selected.read-write`, exigé par
  `file_picker` même hors bac à sable (import ZIP, dossier de
  téléchargement) ; vérifié par la CI.
- **Letterboxd** : « Synchroniser » lève la pause et retente une fois.

## v0.17.0 (24 novembre)

- **Journal de visionnage** (`lib/stats/`) : table Drift locale, alimentée
  par les lectures Kinos, l'historique Letterboxd (export, journal RSS) et
  la dernière lecture Jellyfin en repli, doublons fusionnés. L'import
  Letterboxd peut aussi marquer les films de la bibliothèque comme vus
  dans Jellyfin.
- **Note Kinos** : cinq étoiles par demi-étoile sur les fiches de films et
  de séries, dans un menu déroulant comme le choix des sous-titres.
- **Statistiques**, derrière la photo de profil : par année ou depuis
  toujours ; bandeau teinté par le film à l'affiche, activité et
  calendrier, genres en tuiles, réalisateurs et acteurs en portraits
  (meilleur portrait TMDB), records. Changement d'année sans attente :
  fiches chargées une fois, images et teintes préparées d'avance, fondu
  entre les bannières.
- **Wrapped** (`lib/stats/wrapped/`), dès le 1er décembre et pour chaque
  année passée : plein écran, trois actes (le temps, les goûts, les films),
  navigation manuelle (Espace pour la lecture automatique). Frise de
  l'année, rythme, genre, séries, marathon, réalisateur et acteur avec une
  citation Wikiquote, notes, amis Letterboxd, avis à contre-courant,
  voyage dans les décennies, série et film de l'année, récap. Musique par
  acte (Kevin MacLeod, CC BY 4.0, cf. `NOTICE`) et thème Jellyfin du film
  de l'année. Export PNG (E) : récap de l'année, un par acte, toutes les
  diapos ; story 9:16, écran 16:9 comme les diapos ou comme les stories.
- **Accueil** : en décembre, une carte « Votre année » sous « Continuer à
  regarder », masquable par sa croix.
- **Letterboxd** : critiques écrites des amis, lues dans une carte dépolie
  née de leur photo ; pause de 24 h sur la vérification anti-robots de
  Cloudflare, gardée d'un lancement à l'autre ; import en arrière-plan.
- **Fluidité** : les grilles ne se reconstruisent plus à chaque image du
  défilement.

## v0.16.0 (18 novembre)

- **Prochainement** (`lib/upcoming/`) : page masquée par défaut, activée
  avec sa région dans les réglages du profil (Seerr requis). Frise unique
  des suivis, des grandes sorties de la région et de ce que Radarr/Sonarr
  surveillent, à la semaine ou au mois ; carrousel de l'accueil en tête.
  Suivis depuis « Suivre… » sur les fiches.
- **Pages personne, studio, chaîne et saga** : à venir, bibliothèque, reste
  à demander ; rôles principaux seulement, le reste dans « Apparaît
  dans ». Remplacent la page personne héritée quand Seerr est relié ;
  réalisateur et scénariste cliquables sur les fiches ; personnes et
  studios dans la recherche de la capsule.
- **Intro de démarrage** : version longue (gros plan, pièces venues des
  bords, clapperboard K, KINOS, faisceau de projecteur, aurore aux
  couleurs du film) au premier lancement depuis le démarrage de la
  machine, courte ensuite ; sons (clap, faisceau, fenêtre, nappe) ;
  réglage Animation de démarrage (auto, complète, rapide, ancienne).
- **Letterboxd** : le journal public est relu toutes les 12 h ; les films
  vus ailleurs sont marqués vus dans Jellyfin et nourrissent le goût.
- **Accueil** : le bandeau recule en profondeur au défilement ; démarrage
  à froid plus rapide (cache d'images persistant).
- **Fluidité** : fonds TMDB des fiches Seerr en `w1280` (plus en
  `original`), jaquettes en `w342`, frise en cache lue hors du fil de
  l'interface ; `KINOS_FRAME_LOG=1` consigne les images lentes par écran.
- **Un seul appel à demander** : « + À demander » sur la jaquette,
  partout.
- **macOS** : mpv sort enfin l'image (CocoaPods, SwiftPM désactivé).
- **CI** : miroirs apt plus rapides ; releases 0.12.2–0.12.4 retaguées
  (`v1.12.x` était une faute de frappe).

## v0.15.0 (16 novembre)

- **Réglages** : une vingtaine de réglages sans effet retirés de l'interface
  (thème, ancien bandeau d'accueil, ReplayGain, fondu enchaîné, réglages
  mobiles ; les champs restent dans les modèles), sections regroupées, pages
  passées aux jetons du thème, interrupteurs et cases monochromes. Les champs
  numériques affichent la saisie et enregistrent à la sortie du champ.
- **Mouvement** : rangées « Action »… de l'accueil → page du genre avec vol
  du titre ; zoom des tuiles de genre ; rangées de la page de genre en fondu
  ; carrousel directionnel ; jaquettes soulevées au focus clavier ; tuiles
  qui s'enfoncent au clic, la page partant de la tuile enfoncée
  (`PressBounce`) ; marge des rangées horizontales (`PosterLiftRoom`) ;
  bouton retour épinglé sur toutes les fiches, même verre au repos ; contenu
  tardif des fiches absorbé en douceur (`SmoothSize`, `AppearIn`).
- **Démarrage** : trait d'attente sous le K, pivot en vraie perspective, plus
  d'échos de profondeur, remplissage en balayage, sortie qui plonge dans le
  creux du K, texte d'accueil qui se pose à l'ouverture.
- **Stabilité** : reconnexion automatique toutes les 20 s hors ligne, délais
  réseau Jellyfin/Seerr, journal des erreurs mpv/MDK (jetons masqués).
- **Connu, non résolu** : écran noir à la lecture sous macOS (mpv et MDK) ;
  les journaux ajoutés doivent en donner la cause.

## v0.14.0 (12 novembre)

- **Genres** : rangée de tuiles paysage « Genres » sous le bandeau des trois
  accueils (remplace une rangée par genre ; fusion « Action » / « Action &
  Adventure » propre à la rangée). Page de genre = vraie route
  (`GenrePageRoute`, écrite à la main dans `auto_router.gr.dart`) : bandeau
  à 42 % de la fenêtre, rangées (mieux notés, récents, pas encore vus, films
  et séries sur « À la une », décennies) et rangées Letterboxd du genre
  (watchlist et Top 500 via les pages filtrées par genre, conseils d'amis via
  les genres lus sur les fiches). Transition partagée tuile ↔ bandeau
  (`genre_hero.dart`). La watchlist « tout voir » est aussi une route.
- **Affiches** : titre et année sous toutes (`PosterCaption`).
- **Notes d'amis** : étoiles de taille fixe, sept amis et « +N » sur une ligne.
- **Trait d'un pixel au bas des bandeaux, résolu le 23 décembre** : deux blocs
  bord à bord (ou un masque `dstIn` au ras de son calque) lissent chacun leur
  bord à une position fractionnaire, et le fond passe entre eux. L'un des deux
  doit dépasser sous l'autre (`AppHeroLayout.seamGuard`).
  `test/widgets/page_seam_test.dart` cherche ces lignes sur l'accueil, les
  fiches, les genres et les studios ; à lancer aussi avec `--enable-impeller`.

## v0.13.0 (12 novembre)

- **Recherche** (`ae84b562`) : le bouton loupe devient le champ dans la
  capsule du haut ; résultats dans un voile ancré qui se déroule sous la
  capsule, groupés « Dans la bibliothèque » / « À demander ». Titres
  traduits retrouvés via Seerr (TMDB, langue de l'interface).
  `AnchoredPopover` gagne alignement à droite, ancre externe, écart,
  déroulé et un mode sans prise de focus.
- **Fiches** (`e995fe75`) : langues audio et sous-titres retenues par
  série et par profil (`lib/playback/series_track_preferences.dart`,
  table `Settings`), appliquées au lancement suivant ; synopsis replié à
  4 lignes avec « Voir plus » animé.
- **Letterboxd** (`ddc5967f`, `lib/letterboxd/friends/`,
  `lib/letterboxd/home/`) : pseudo public relié au profil ; notes des
  comptes suivis et de soi synchronisées depuis les pages publiques (une
  requête par seconde, incrémental, requêtes visibles prioritaires) ;
  bloc de notes dans le bandeau des films, carrousel préchargé ; rangées
  d'accueil après « Pour vous » (conseils des amis, watchlist disponible /
  à demander avec page « tout voir », tirage du Top 500), tirages
  tournants tous les 3 jours. Une seule tuile « À demander » partagée.
- Dépendance assumée aux pages publiques de letterboxd.com (pas d'API
  ouverte) : un changement de HTML vide les blocs sans erreur ; à
  remplacer par l'API officielle si l'accès est accordé.

## Travail depuis le 8 octobre (→ v0.12.4, 8 novembre)

- `1c0d0942` (30 oct.) — refonte desktop, mouvement et stabilisation
  intégrés.
- `35216f93` (3 nov.) — consolidation des intégrations Kinos et premiers
  builds de test desktop.
- 4–5 nov. — **AniList** : correspondance d'identifiants (requête par
  identifiant unique), plages manuelles d'épisodes enregistrées hors
  ligne, liens conservés hors ligne, liens de série respectés à la
  synchronisation, épisodes marqués à la main synchronisés, réutilisation
  d'une correspondance périmée plutôt qu'une nouvelle demande.
- **Letterboxd** : import livré (`lib/letterboxd/`).
- 4–8 nov. — CI de release desktop, licences des polices embarquées,
  série de correctifs macOS (entitlements, signature ad hoc, stockage des
  identifiants — cf. Secrets).
- `dfde798e` (6 nov.) — connexion en deux étapes (serveur puis compte,
  états de découverte explicites), Quick Connect en secondaire, actions
  de profil sous la grille, focus clavier et tests de widgets.
- Releases : v0.12.0 (6 nov.), puis v0.12.1 → v0.12.4 (8 nov.). Attention : ces quatre
  versions portent par erreur les tags git `v1.12.1` → `v1.12.4` ;
  `pubspec.yaml` est revenu à la bonne numérotation avec 0.13.0.
- `f0fe54be` (8 nov., v0.12.4) — téléchargement des sous-titres distants
  amélioré, options du lecteur enrichies
  (`video_player_options_sheet.dart`), ajustements de `lib_mpv.dart`.

## Travail committé depuis le dernier instantané (23 sept → 24 sept)

Dans l'ordre chronologique :

1. `a0f887d8` — lecteur vidéo : volume fiable, centrage piste/pouce de la
   barre de progression, correctifs UI barre du bas.
2. `7d6403e0` — moteur de recommandations complet + accueil enrichi
   (rangées par graine, inventaire du catalogue).
3. `634791d6` — module Arr : calendrier de sorties (vue mois/semaine).
4. `1e4c285c` — module Arr : fiche détail, recherche interactive
   auto-développée, résumé de saisons.
5. `ad06157d` — fiabilisation de la migration des données héritées au
   démarrage.
6. `12ec0f32` — correctifs desktop divers, mise à jour d'environnement.
7. `d5d26c51` → `e2a03894` (4 commits) — **sécurité Seerr** : identifiants
   migrés en coffre sécurisé, résilience du coffre indisponible,
   migration sans course ni boucle de retentatives, `CredentialsModel`
   ne montre plus le jeton Jellyfin en clair (cf. détail plus bas).
8. `95485198` — deux commentaires de code périmés corrigés
   (`playback_queue_table.dart`, `recommendation_cache_table.dart`).
9. `9a7e39f5` — `CLAUDE.md` mis à jour : module Arr marqué livré, Seerr
   ajouté explicitement au périmètre, feuille de route réécrite.
10. `ef2704ef` — 99 tests unitaires sur le module Seerr (détail plus bas).

Tous les points "Reste à faire" de l'instantané du 23 septembre concernant
le dépôt lui-même (commit du travail en cours, correction de la fuite
Seerr, mise à jour de `CLAUDE.md`) sont donc **faits**.

## Modules — ce qui est fait, et comment

Le bandeau d’accueil prend désormais jusqu’à huit films aléatoires dans toute
la bibliothèque via un provider dédié (`hero_items_provider.dart`), vus ou
non vus. Une seule requête Jellyfin `SortBy=Random` par session/profil ; les
retours à l’accueil et rafraîchissements des informations du profil gardent
la sélection. La rangée « Ajouts récents » conserve sa source actuelle.

### Cœur Jellyfin (auth, providers, bibliothèque, modèles)

Hérité d'amont, mature, aucun TODO trouvé dans les fichiers centraux.

- **Authentification** : `authProvider` (`lib/providers/auth_provider.dart`)
  pilote connexion/sélection de profil. Identifiants Jellyfin dans
  `SecureCredentialsStore` (`flutter_secure_storage`), migrés depuis
  `SharedPreferences` par une migration ponctuelle testée.
- **Point d'entrée réseau unique** : `jellyApiProvider` → `JellyService`
  (`lib/providers/service_provider.dart`, ~2250 lignes) — façade quasi
  exhaustive sur l'API Jellyfin. `lib/providers/` contient aussi des pans
  hors périmètre du fork (Live TV, musique, livres, photos, contrôle
  serveur) hérités et jamais retirés (zone protégée amont) — à ne pas
  confondre avec du travail actif.
- **Modèles** : `ItemBaseModel` (union `dart_mappable`) couvre tous les
  types Jellyfin ; `MovieModel`/`SeriesModel`/`EpisodeModel`/`SeasonModel`
  sont le périmètre actif. `OverviewModel` porte les métadonnées communes
  (notes, genres, chapitres, `providerIds`, `seerrUrl`).
- **Navigation** : `auto_route`, ~60 écrans routés. Navigation clavier
  directionnelle + focus visible via des composants partagés (`FocusRing`,
  `GridFocusTraveler`) réutilisés partout plutôt que réimplémentés par
  écran.
- **Bibliothèque/recherche** : `lib/screens/library_search/` — filtres
  (chips + sauvegardés), tri, bascule grille/liste, recherche à
  suggestions.
- **Écrans de détail** : film/série/saison/épisode au langage visuel du
  projet (bandeau teinté, dégradé, info technique repliable).

### Accueil et recommandations (`lib/recommendations/`)

Module autonome (zone libre), committé (`7d6403e0`).

**Pipeline** : quatre sources de candidats — bibliothèque Jellyfin vue
(`playedItemsProvider`), reprises/abandons (`resumableItemsProvider`),
bibliothèque Jellyfin non vue (`unwatchedLibraryProvider`, paginé — cf.
Performance), bibliothèque Arr (`_arrLibraryEntriesProvider`, lit
directement `ArrCredentialsStore` pour éviter une course avec les
providers de l'onglet Arr). Ces événements construisent un `TasteProfile`
pondéré (`TasteProfileBuilder`, décroissance temporelle, demi-vie 182
jours) sur des traits extraits (genre, acteur, réalisateur, studio, mot-clé,
décennie — `jellyfin_trait_extraction.dart`).

**Notation** (`RecommendationScorer`) : produit scalaire normalisé entre
le vecteur de traits binaire d'un candidat et le profil pondéré.
Correctifs calibrés :
- Diversité par trait dominant (max 2 candidats partageant leur
  justification) et par franchise (max 2 par clé de franchise).
- Justification choisie séparément du score, par spécificité de trait
  (réalisateur > mot-clé > acteur > studio > décennie > genre) parmi les
  traits à ≥75 % de la contribution maximale du candidat.
- Mots-clés rares exclus de la justification et studios trop génériques
  (>5 % de la bibliothèque, ou listés en dur) — un IDF fort sur un mot-clé
  quasi-unique ou un gros distributeur ne dit rien du goût personnel.

**Rangées produites**, dans l'ordre d'affichage : "Pour vous" (Jellyfin),
"Vous l'aviez mis de côté" (Arr seul, trié par date d'ajout), jusqu'à 4
rangées "par graine" (un trait isolé, regroupement par similarité de
Jaccard pour éviter qu'une franchise ne génère plusieurs rangées quasi
identiques — `seed_clustering.dart`, plancher de 8 candidats par graine),
puis un inventaire pur sans scoring (bien notés jamais vus, genres
étroits, décennies, longs métrages — `catalog_inventory.dart`). Un
registre de déduplication (`home_registry.dart`) réserve jusqu'à 8 ids par
rangée déjà affichée au-dessus pour garantir qu'aucun titre n'apparaît deux
fois sur la page.

**Persistance** : `RecommendationCacheEntries` (Drift, v3) fige le dernier
calcul par rangée. Seuil de recalcul à 24 h — un retour à l'accueil ne
relance jamais le calcul complet si le cache est frais.

**Non vérifié manuellement à ce jour** (reporté depuis le plan d'origine) :
lancer l'app et confirmer en conditions réelles qu'aucun titre n'apparaît
deux fois sur la page, que les rangées par graine sont bien titrées, et la
navigation clavier sur ces nouvelles rangées.

### Lecteur vidéo (`lib/screens/video_player/`, `lib/wrappers/players/`)

- Deux moteurs derrière `base_player.dart` : `lib_mpv.dart` (imposé sur
  Linux, défaut sur tous les desktops) et `lib_mdk.dart` (hérité, encore
  sélectionnable sous Windows/macOS via `PlayerOptions.available`). `media_control_wrapper.dart` fait le pont commun ;
  `pip_manager.dart`/`audio_queue_handler.dart` gèrent PIP et la file
  audio.
- Voile desktop repris au langage visuel du projet : titre/métadonnées,
  bouton Réduire et bouton Quitter séparés (auparavant confondus, Échap
  comme seul accès à la fermeture — corrigé). Infobulle de temps de la
  barre de progression reprise aux jetons du thème.
- **Statut à reconfirmer à l'écran** : le recentrage piste/pouce de la
  barre de progression et l'icône du bouton d'arrêt (committés dans
  `a0f887d8`) n'ont jamais été revérifiés visuellement depuis — à
  recontrôler avant de considérer ce point définitivement clos.
- Reste en dette de style (non traité) : ~20 fichiers d'overlays/
  indicateurs (volume, luminosité, vitesse, capture d'écran, plein écran
  audio, sélecteur de sous-titres) en couleurs/rayons bruts plutôt qu'en
  jetons du thème.
- **Mis de côté, pas commencé** : déconnexion automatique de Discord
  pendant la lecture (vérifier `pactl list sinks` avant/pendant la
  lecture avec Discord en vocal) — idée notée, aucun code.

### Module Arr — Sonarr/Radarr (`lib/arr/`)

**Livré et testé** (16 fichiers de test, aucun TODO/FIXME), et désormais
reflété comme tel dans `CLAUDE.md`. Structure : `models/`, `services/`
(`ArrApiClient` abstrait + `RadarrApiClient`/`SonarrApiClient`,
`ArrCredentialsStore` en `flutter_secure_storage`, client + coffre
qBittorrent séparés), `providers/`, `screens/` (accueil à onglets,
bibliothèque, file d'attente, calendrier, recherche interactive,
réglages), `screens/widgets/`.

Fonctionnalités livrées : file d'attente (retrait avec option "retirer du
client"/"blocklist" séparées, import forcé), calendrier (vue
semaine/mois), recherche interactive de releases (tri, tooltip de rejet,
sélection saison/épisode, grab), fiche détail (surveiller, recherche
auto/interactive, édition profil qualité/dossier racine/monitored,
suppression), bibliothèque (grille paginée, tri/filtre), réglages (URL +
clé API par service, test de connexion, config qBittorrent). Lien avec
Jellyfin : recherche par titre normalisé + année (pas d'ID externe exposé
par l'API générée), best-effort, alimente aussi la redirection Jellyfin de
la rangée "Vous l'aviez mis de côté".

**Décision actée** (`CLAUDE.md`) : la blocklist Arr est abandonnée, hors
périmètre — ce n'est plus un manque à combler, c'est tranché.

**Décision du 29 octobre 2026** : la vue qBittorrent dédiée est abandonnée,
hors périmètre. Les clients et identifiants existants sont conservés.

### Module Seerr — Overseerr/Jellyseerr (`lib/seerr/`, `lib/screens/seerr/`)

**Dans le périmètre déclaré de `CLAUDE.md` depuis le 2026-09-24**
(tranché — ce n'était plus "à décider" comme au précédent instantané).
Architecture : client Chopper/Swagger généré (même pattern que le client
Jellyfin, `SeerrChopperService`/`SeerrJsonConverter`), un seul service
actif par compte (pas de multi-instance comme Arr). Deux entrées dans la
barre latérale ("Découverte", "Demandes"), visibles seulement si un
service Seerr est configuré sur le profil actif
(`seerrCredentials?.isConfigured`).

**Sécurité — corrigée** (`d5d26c51` → `e2a03894`) : les identifiants
(`apiKey`, `sessionCookie`) vivent désormais dans `flutter_secure_storage`
via `SeerrCredentialsStore` (clé composite `seerr:serverId:userId`), même
schéma que Jellyfin/Arr. Migration ponctuelle depuis l'ancien stockage en
clair, avec les mêmes garanties que la migration Jellyfin après durcissement
dans le même lot : écriture → relecture de vérification → effacement du
texte en clair seulement après succès ; jamais de perte de données si le
coffre est indisponible (comptes affectés simplement exclus de l'écriture
du coffre jusqu'au prochain lancement) ; migration mémoïsée pour n'être
tentée qu'une fois par session même en cas d'échec durable.
`SeerrCredentialsModel.toString()` ne montre plus la valeur des secrets
(présence seulement), idem pour `CredentialsModel` côté Jellyfin.

**Tests — faits** (`ef2704ef`, 99 tests, 8 fichiers `test/seerr/`) :
mapping statut/média, décodage JSON sur fixtures réalistes (synthétiques,
marquées comme telles — 3 à remplacer par de vraies captures), construction
des en-têtes d'authentification et de l'URL, gestion des erreurs HTTP/
réseau, construction du corps des requêtes de demande (film/série),
extraction des identifiants externes (tmdbId/tvdbId/imdbId — base du futur
mapping AniList), cas de champ inattendu par modèle principal.

**Bug découvert en écrivant ces tests, documenté, non corrigé** — voir
section Bugs connus.

**Validé en conditions réelles** (décembre 2026) : Seerr marche sur le
vrai serveur de l'utilisateur (Jellyfin, Radarr, Sonarr et Seerr hébergés
ensemble). Les demandes passent depuis Kinos, y compris depuis la rangée de
« Du moment » (v0.21.0). Restent seulement la présentation des erreurs HTTP
(Bugs connus 2) et les vraies fixtures de test (point d'hygiène, pas de
validation).

**Lot "découverte hors catalogue" : implémenté, tests automatisés passés,
utilisé sur le vrai serveur.**
Module isolé sous `lib/recommendations/seerr/`, deux rangées « Films à découvrir »
et « Séries à découvrir » après les graines et avant l'inventaire, jusqu’à
15 titres chacune selon les candidats éligibles. Défilement horizontal au
clavier et par boutons fléchés à droite du titre ; sans barre de défilement
ni défilement horizontal à la souris ; quotas séparés. Jusqu'à quinze films
et quinze séries de l'historique, classés par signal positif × décroissance temporelle (éditions dédoublonnées),
une page de similaires et une page de recommandations par œuvre. Pot enrichi
borné à 60 fiches, équilibré entre graines/routes, soit au plus 120 requêtes
Seerr hors nouvelle tentative HTTP. Deux appels simultanés, deux départs par
seconde, timeout de 15 s, respect de `Retry-After`, une seule nouvelle tentative
sur 429 puis délai persistant avant prochain calcul (au moins cinq minutes).

Adaptation des genres (alias français/anglais), quatre premiers acteurs,
vrais réalisateurs, mots-clés, studios et décennie vers le moteur existant ;
score positif requis, diversité du scorer conservée. Calcul du profil et du
classement dans un isolate. Les fiches sont décodées dans un DTO propre au
lot, qui conserve les mots-clés film absents du modèle Seerr historique.
Le client HTTP est dédié, utilise les identifiants existants uniquement en
en-têtes et se ferme à la destruction du provider. Aucun secret en cache.

Exclusions : présence d'un `mediaInfo` non vide (choix conservateur, y compris
anciens refus/statuts inconnus/4K), bibliothèque Jellyfin complète par ID,
Radarr par TMDB et Sonarr par TVDB/IMDb. Chaque calcul prend son propre
instantané des bibliothèques en arrière-plan ; aucune attente ajoutée aux
autres rangées. Les statuts Seerr des candidats retenus sont contrôlés pendant
le calcul courant, jamais autorisés depuis le seul cache. Une demande locale
réussie retire immédiatement le titre. Le registre d'accueil reçoit les IDs
externes typés sans dépendre du calcul réseau de la rangée.

Synchronisation Jellyfin initiale : pages de métadonnées de 50 titres,
séquentielles, délai de 30 s par page ; un instantané incomplet reste rejeté.
Les traits sont ensuite conservés dans le cache Drift existant, sans nouvelle
table ni historique utilisateur. Chaque calcul suivant lit un inventaire
léger de 500 IDs par page avec les données de lecture actuelles, récupère les
métadonnées modifiées via `minDateLastSaved` (recouvrement de cinq minutes),
et cible les IDs manquants. Suppressions et identifiants retirés sont reflétés
immédiatement dans l’instantané. Cache expiré ou invalide : nouvelle
synchronisation complète en arrière-plan. Tests du cache et des quotas passés.
La mise à jour des informations du profil et le retour du focus pendant un
calcul ne le relancent plus. Les traces de debug indiquent le numéro du calcul,
sa progression et distinguent annulation et erreur sans journaliser de secrets.
Deux erreurs de rafraîchissement de l'accueil ont aussi été reproduites et
corrigées : remise à zéro de l'aperçu pendant l'initialisation Riverpod et
notification du carrousel pendant la construction de son parent.

Cache Drift dédié de sept jours, réglable à 1/3/7/14/30 jours dans les réglages
des rangées : listes, fiches et métadonnées Jellyfin versionnées, réponses vides incluses, scope
serveur Jellyfin/utilisateur/instance Seerr/langue. Activation migrée une seule
fois ; une suppression volontaire n'est pas annulée aux lancements suivants.
La rangée démarre après la première frame, reste absente pendant chargement,
revérification ou erreur et en mode hors ligne. Consulter une fiche Seerr ou
revenir au focus conserve le résultat ; une demande réussie retire uniquement
le titre concerné. Carte « À demander » avec
navigation exclusivement vers Seerr, focus directionnel, menu clic droit et
Maj+F10, jetons du thème, libellés français/anglais (repli anglais ailleurs).

Fonctionne sur les instances de l'utilisateur. Aucune mesure des temps de
frame n'a été faite dans l'application. La garantie d'exclusion reste
limitée par les identifiants et la fraîcheur des données exposées côté
serveurs. Depuis la v0.21.0, la bibliothèque de ce lot vient de l'index
local partagé et `discovery_library.dart` est supprimé.

### AniList (`lib/anilist/`)

Livré début novembre. Compte AniList (jeton via `flutter_secure_storage`,
`anilist_account.dart`), client API, correspondance Jellyfin → AniList
(`mapping.dart`, dialogue de choix parmi les candidats résolus), plages
d'épisodes manuelles (`episode_store.dart`, table Drift `Settings`
scopée), progression remontée depuis `playback_report_queue_provider.dart`
(jamais en appel direct). Liens et plages restent utilisables hors ligne.
Points d'entrée UI : fiches série/saison/film, réglages du profil.

### Import Letterboxd (`lib/letterboxd/`)

Livré. Analyse de l'export Letterboxd, rapprochement avec la bibliothèque,
instantané par profil (`letterboxdSnapshotProvider`), dialogue d'import
depuis les réglages du profil. Conformément à la feuille de route, il
alimente le profil de goût des recommandations, jamais les candidats.
Il sert aussi, depuis v0.13.0, à écarter les films déjà vus des rangées
Letterboxd de l'accueil et à afficher sa propre note en repli.

Synchronisation du journal (après v0.15.0) : le flux RSS public du
profil relié (même pseudo et même cadence de 12 h que les amis,
`letterboxdDiarySyncProvider`) donne les ~50 dernières entrées, avec
identifiant TMDB et date de visionnage. Chaque nouvelle entrée est
marquée vue dans Jellyfin si le film est dans la bibliothèque (à sa date
de visionnage), puis fusionnée dans l'instantané pour le profil de goût.
Une entrée n'est appliquée qu'une fois, même démarquée ensuite. L'import
par fichier, lui, ne marque rien dans Jellyfin.

### Persistance locale (Drift, `lib/models/syncing/`)

`AppDatabase`, schéma v4, 6 tables : `DatabaseItems` (cache Jellyfin
synchronisé/téléchargé), `PlaybackQueue` (outbox des rapports de
lecture), `PaletteCache` (couleur dominante de jaquette), `Settings`
(clé/valeur scopée), `RecommendationCacheEntries` (dernier calcul de
recommandations, scope explicite par `userId`), `DiscoveryCacheEntries`
(listes/fiches de découverte Seerr, scope composite explicite). Migrations
v1→v2→v3 et v1/v2/v3→v4 testées avec conservation des données ; schémas
exportés dans `drift_schemas/`.

**Rapports de lecture** : `PlaybackReportQueueWorker`
(`@Riverpod(keepAlive: true)`) draine `PlaybackQueue` en continu (timer
30 s + retour de connectivité + rattrapage au démarrage). Backoff
exponentiel par entrée (base 5 s, doublé par tentative, plafonné à 5 min,
testé). `PlaybackConflictResolver` réconcilie avec l'état serveur avant
envoi.

**Secrets** : trois coffres séparés désormais (`SecureCredentialsStore`
pour Jellyfin, `ArrCredentialsStore` pour Radarr/Sonarr + qBittorrent,
`SeerrCredentialsStore` pour Seerr depuis `d5d26c51`), même schéma de clé
composite, tous sur `flutter_secure_storage`. **Exception restante :
`localPin`** (verrouillage local de l'app, champ d'`AccountModel`) —
toujours en clair dans `SharedPreferences`, jamais traité (risque jugé
moindre qu'un secret de compte distant, mais pas blanchi).

**Exception macOS (depuis `084af800`, v0.12.3)** : sans profil Developer ID,
les builds ad hoc n'ont pas accès au Trousseau.
`lib/services/platform_secure_storage.dart` remplace alors le backend de
`flutter_secure_storage` par un fichier `credentials.json` dans le dossier
Application Support, aux permissions restreintes mais non chiffré. Tous les
coffres (Jellyfin, Arr, Seerr, AniList) en dépendent sur macOS. Raccourci
documenté dans le code, à remplacer par le Trousseau dès qu'un Developer ID
existe.

### Synchronisation / téléchargement offline (`lib/providers/sync_provider.dart` et alentours)

Système hérité d'amont, générique multi-médias (y compris musique, hors
périmètre déclaré), fonctionnel sur la cible desktop de ce fork (chemin de
sauvegarde explicitement branché sur Windows/Linux/macOS via
`clientSettingsProvider.syncPath`). `SyncNotifier` (~1330 lignes) pilote
ajout/suppression/rafraîchissement ; le téléchargement effectif passe par
`background_downloader` ; état persisté dans les colonnes
`DatabaseItems.path`/`videoFileName`/`fileSize`/`syncing`. Écrans dédiés
sous `lib/screens/syncing/`. **Toujours aucun test.** Le point exact qui
fait lire un fichier local plutôt que le flux réseau au moment de la
lecture reste à retracer.

### Thème / design system (`lib/theme/app_theme.dart`)

Un seul thème sombre. Jetons : `AppColors` (`background` #0A0A0A,
`surface` #141414, `surfaceHigh` #1C1C1C — attention, `ColorScheme.dark`
mappe `colorScheme.surface` sur `AppColors.background`, pas sur
`AppColors.surface`), `AppSpacing` (xxs 4 → md 16), `AppRadii` (control 4,
card 8, sheet 12), `AppTypography` (échelle display/section/card/body/
meta, rapport 1:3 entre titre d'écran et métadonnées — principal levier
de caractère du projet), `AppDensity` (bureau vs salon, facteur 1.35 sur
cibles tactiles/espacements en mode salon — thème prêt, bascule de bout en
bout pas encore implémentée). `AppTokens` porte la teinte de bandeau
courante et son texte secondaire dérivé.

### Tutoriel de premier démarrage (`lib/onboarding/`, v0.20.2)

Livré le 3 décembre 2026. `OnboardingGate` (dans `NavigationScaffold`) l'ouvre sur
l'accueil, intro terminée, une fois par profil (drapeau
`onboarding:v1:<serveur>:<utilisateur>` en SharedPreferences). Les étapes de
services reprennent les corps des fenêtres de réglage
(`SeerrConnectionForm`, `LetterboxdFriendsPanel`, `AnilistAccountPanel`,
`ArrServiceSettingsCard`) : toute évolution d'un formulaire vaut pour les
deux. Relance : réglages du profil, « Revoir le tutoriel ».

## Serveurs Plex (v1.0.0)

Conception : `docs/superpowers/specs/2026-12-21-plex-design.md`.

- **Traducteur** (`lib/plex/plex_translator.dart`) : client HTTP de
  `JellyfinOpenApi` pour un compte Plex. Bibliothèque (`plex_browse`,
  `plex_items`, `plex_query`), lecture et rapports (`plex_playback`),
  modification des fiches (`plex_editing`).
- **Connexion** par le navigateur (`plex_auth`, `plex_connection`,
  `plex_link_window`), reconnexion quand l'accès est refusé, messages clairs
  pour un accès retiré ou un Pass manquant (`plex_access`).
- **Lecture** du fichier d'origine, ou convertie par le serveur quand on
  baisse la qualité.
- **Modification** des fiches, images et collections : propriétaire seulement.
- **Journal** (`plex_history`) : chaque séance de l'historique, titres retirés
  compris. Un film daté sur Letterboxd ne reçoit aucune séance de Plex. Ouvrir
  les Statistiques relit le serveur ouvert, au plus toutes les 15 minutes.
- **Seerr** : connexion avec un compte Plex, par un accord réservé à Seerr
  (pas encore essayée sur un vrai Seerr relié à Plex).
- **Validé en vrai** (22 décembre) : reprise dans l'application Plex,
  changement de serveur en plein film, modification d'une fiche par le
  propriétaire, retrait et reconnexion, logos.
- **Pas essayé** : la suppression d'un titre par le propriétaire et le vrai
  refus de Plex à distance.

## Décisions d'architecture transversales

- **Riverpod pour tout l'état, `lib/providers/` protégé** : aucun appel
  API direct depuis un widget. Chaque source de données lente est un
  `FutureProvider.autoDispose` séparé, combiné dans un provider de plus
  haut niveau.
- **`ref.keepAlive()` après succès, jamais avant** : pour qu'un calcul
  coûteux ne soit fait qu'une fois par session, sans garder en mémoire un
  état d'échec qui empêcherait un vrai retry.
- **Secrets dans `flutter_secure_storage`, jamais `SharedPreferences`,
  clé composite systématique** (`serverId:userId`, `arr:<service>`,
  `seerr:serverId:userId`) — appliqué et testé pour Jellyfin, Arr/
  qBittorrent et désormais Seerr. Reste l'exception `localPin` (ci-dessus).
- **Toute indirection réseau différée passe par une file Drift, jamais
  fire-and-forget** : `PlaybackQueue` pour les rapports de lecture,
  `background_downloader` + `DatabaseItems` pour les téléchargements.
- **Diversité calculée sur le même trait que la justification affichée**
  (recommandations) plutôt que deux calculs indépendants qui pourraient
  diverger.
- **Grilles à hauteur de cellule explicite (`mainAxisExtent`), jamais
  `childAspectRatio`, dès qu'une cellule porte un libellé sous l'image**
  — `childAspectRatio` reconverti en pixels par le delegate peut tomber
  en-deçà de la hauteur réelle du libellé → bande de débordement visible.
- **Un test qui révèle un bug dans le code existant se documente, ne se
  corrige jamais en silence** — convention établie pendant le lot de
  tests Seerr (cf. Bugs connus) : rapporter fichier:ligne, comportement
  observé/attendu, laisser la décision de correction à l'humain.

## Bugs connus et suivi

1. **Conversion Seerr et résultats API — corrigés le 29 octobre 2026.**
   Les réponses 2xx malformées ou vides pour un type concret ne provoquent
   plus un second `TypeError`. L’intercepteur préserve l’erreur malgré le
   traitement interne de Chopper ; les deux accès `.apiResult` refusent un
   faux succès. Les réponses sans contenu 204/205 et le JSON `null` pour un
   type nullable ou dynamique sont conservés. Le résultat API synchrone lit
   explicitement `this.body` pour éviter l’annotation Chopper homonyme.
   Aucun contenu de réponse invalide n’est imprimé par le convertisseur.
2. **Seerr : erreurs HTTP encore brutes, attente réseau bornée.**
   L’absence d’`errorConverter` laisse encore les erreurs HTTP non-2xx sous
   forme de chaîne JSON ou HTML. Leur présentation reste à améliorer.
   Depuis le 29 octobre 2026, l’intercepteur borne à 30 secondes la requête
   complète, y compris la réception du corps, et déclenche l’annulation HTTP.
   Une annulation déjà fournie est conservée. Aucune nouvelle tentative
   automatique n’est ajoutée : après un délai dépassé sur une écriture, le
   serveur peut avoir reçu la demande même sans réponse côté client.
3. **`localPin` stocké en clair** sur disque (`SharedPreferences`, via
   `AccountModel`) — risque moindre qu'un secret de compte distant, mais
   pas blanchi. Non traité.
4. **Dette de style dans le lecteur vidéo** — ~20 fichiers d'overlays/
   indicateurs en couleurs et rayons bruts plutôt qu'en jetons du thème.
   Identifié, délibérément non traité, chantier à part entière si
   souhaité.
5. **Zéro test sur la synchronisation/téléchargement offline**
   (`sync_provider.dart` et alentours, ~1300+ lignes). Pas un bug en soi,
   mais une surface sans filet pour toute modification future.
6. **Statut visuel non reconfirmé** : le recentrage piste/pouce de la
   barre de progression vidéo et l'icône du bouton d'arrêt (`a0f887d8`)
   n'ont jamais été revérifiés à l'écran depuis leur commit.
7. **Identifiants macOS en fichier local non chiffré** (cf. Secrets) —
   choix assumé pour les builds ad hoc, à lever avec un Developer ID.

## Mesures de performance actuelles

- **Requête bibliothèque "non vus" (recommandations)** : pagination en
  pages de 200 + concurrence 4 → ~28-29 s (plancher réseau mesuré, pas un
  goulot côté app). Réglage retenu dans
  `recommendation_providers.dart:110-112`.
- **Fréquence d'affichage sous Linux** : Flutter 3.47 y est bloqué à 60 images
  par seconde quel que soit l'écran (`vsync_waiter_fallback.cc`, aucun
  `vsync_callback` dans la version GTK). Windows suit l'écran. La molette
  glisse (`smooth_wheel.dart`) au lieu de sauter d'un cran à l'autre.
- **Calcul de notation lui-même** (hors réseau) : de l'ordre de la
  dizaine de millisecondes, négligeable face au réseau mais sensible pour la
  fluidité. Depuis le 22 décembre, candidats, traits et goûts se calculent une
  fois (`libraryTraitsProvider`, `calculateTaste`), notes comprises, avec une
  pause pour l'affichage entre deux étapes.
- **Blocages retirés le 22 décembre** (bibliothèque réelle de 1 362 titres,
  relevés sous `flutter test`, pour comparer) : écriture de l'index, 55 ms d'un
  coup → tranches de 1 à 3 ms ; correspondance Radarr/Sonarr, près de 10 ms par
  titre → environ 10 ms pour 200 titres (`KnownJellyfinIndex`). Pas d'isolate :
  y copier l'index bloquait encore 40 ms.
- **Seuil de recalcul des recommandations** : 24 h — un retour à l'accueil
  dans cette fenêtre affiche directement le cache Drift.
- **Accueil, relevé du 7 décembre** (`KINOS_TRACE_REQUESTS=1`) : accueil
  révélé à 9,6 s, rangées calculées depuis la bibliothèque à 38,9 s (7 pages
  de 200 côté serveur ; calcul des rangées < 0,4 s). L'index local de la
  v0.21.0 vise un affichage sans attente réseau dès le deuxième
  lancement.
- Aucun autre benchmark automatisé (démarrage à froid, première frame,
  mémoire) n'existe dans le dépôt à ce jour.

## Version 1.0 : chantiers réunis

Chaque chantier a sa conversation, imbriquée sous celle qui prépare la 1.0 ;
publication groupée à la fin, sur accord de l'utilisateur.

- [x] Plusieurs serveurs et Plex : validés en vrai.
- [x] Collection et tickets : piles par saison (déjà sur `main`).
- [x] Optimisations : index, goûts, correspondance Arr (22 décembre).
- [x] Direction artistique, en cinq lots (matière, panneau unique, accueil,
      pages, fenêtres longues) :
      `docs/superpowers/specs/2026-12-22-direction-artistique-1-0-design.md`.
      Lot 1 (matière) fait sur la branche `da/1.0`. Fluidité mesurée au défilement de l'accueil, rendu
      p50/p90/p99 en ms : avant 3,3/8,6/13,7, après 2,4/8,2/14,4 (moyennes de
      trois passages). Retour en arrière : étiquette `avant-da-1.0`.
      Lot 2 (panneau unique) et barres de la direction A faits sur la même
      branche. Lot 3 (« Votre fil », « Après X, noté… », images et pages de
      genre, K aux couleurs du film) fait.
      « Continuer à regarder » suit aussi ce qui a été vu sur un autre serveur
      du profil (`lib/stats/follow_elsewhere.dart`), sans rien y écrire.
      Lots 4 et 5, studios, lecteur, réglages et fiche série faits. Tout est
      validé à l'écran par l'utilisateur (22 décembre).
- [x] Intro de la mise à jour 1.0 (`lib/update_intro/`).
- [x] Dernières fenêtres à l'ancienne forme : filtres des Demandes, modification
      d'un titre Arr, connexion rapide, administration du serveur.
- [x] Version d'essai Windows et macOS, dont une personne sur Plex seul :
      branche `essai/1.0` (0.99.0, consignes dans `docs/desktop-testing.md`),
      construite par « Run workflow » et envoyée à la main (une préversion
      GitHub serait proposée à tous). Ne pas la fusionner dans `main`.
- [x] Mise à jour d'un vrai profil depuis la v0.25.3, sans perte. Vérifié par
      le code dans les deux sens (comptes, journal, notes, Letterboxd,
      AniList) ; au retour, seule la clé TMDB est à ressaisir.
- [x] Premier lancement avec Plex seul.
- [x] Plex : suppression d'un titre, refus de lecture à distance.
- [x] `NOTICE` et README. Le français et l'anglais sont complets.
- [ ] Après la 1.0 : `localPin` en clair, captures du README, essai de la
      nouvelle interface sous Windows et macOS (la version d'essai 0.99.0 date
      d'avant).

## Reste à faire

Feuille de route produit (ordre, justification) : voir `CLAUDE.md` §
Feuille de route. Ordre au 8 décembre 2026 : stabilisation de Kinos normal
→ mode salon → version TV → version distribuable propre, en toute fin.
**AniList, Letterboxd, tutoriel de premier démarrage et validation de
Seerr sur le vrai serveur sont faits.** Plex est
écrit (section « Serveurs Plex »), livré en v1.0.0.

Ouverts côté code, dans un ordre de priorité suggéré :

- **Vérifier à l'écran** : changement d'utilisateur depuis l'écran de
  verrouillage (v0.20.2) ; rattrapage des amis Letterboxd jusqu'au bout de
  la liste (reprise au 34ᵉ ami prévue après le 4 décembre, résultat non
  noté).
- **Fixtures Seerr réelles** (hygiène des tests, Seerr lui-même est
  validé) à capturer (`discover/trending`, `movie/<id>`, `tv/<id>`, `requests`) pour remplacer les 3 fixtures
  synthétiques identifiées dans `test/fixtures/seerr/README.md`, avec
  nettoyage des champs personnels avant capture.
- **Présentation des erreurs HTTP Seerr** — simplifier les messages JSON/HTML
  non-2xx. Le défaut de conversion et le délai maximal du client sont corrigés.
- **Reconfirmer à l'écran** le recentrage piste/pouce et l'icône du bouton
  d'arrêt du lecteur vidéo (Bugs connus 6).
- **Vérification manuelle du module recommandations** (jamais faite,
  reportée depuis le lot d'origine) : absence de doublon sur la page
  d'accueil, titres des rangées par graine, navigation clavier.
- **`localPin` en clair** (Bugs connus 3) — à traiter ou à documenter
  comme risque accepté.
- **Dette de style du lecteur vidéo** (Bugs connus 4) — chantier à part
  si souhaité.
- **Tests sur la synchronisation/téléchargement offline** (Bugs connus
  5) — avant toute modification non triviale de cette zone.
- **Statistiques et Wrapped** — livrés en v0.17.0 (24 novembre 2026).
  Reste : vidéo MP4 du Wrapped, partage sur Mac, diapos masquables avant
  export ; textes du Wrapped en français seulement.
- **Letterboxd vérifie les robots** (21 novembre 2026) — Cloudflare répond
  `403` avec `cf-mitigated: challenge` dès la 3ᵉ requête d'une
  synchronisation (`<pseudo>/following/page/3/`) : une vérification
  anti-robots, pas une limite de débit. Une requête isolée passe, le flux
  RSS du journal aussi. Kinos ne la contourne pas : sur un `challenge`, il
  s'arrête 24 h (30 min sur une limite simple), garde la pause d'un
  lancement à l'autre, et les rangées et notes en cache restent affichées.
  Voie propre : l'API officielle de Letterboxd, à demander plus tard.
  Les synchronisations d'amis longues avancent donc par morceaux d'un
  lancement à l'autre (reprise là où elles se sont arrêtées, v0.21.0).
- **Écrire une critique en fin de visionnage** — mis de côté, loin
  (21 novembre 2026). Pas d'API d'écriture publique chez Letterboxd ; piste
  retenue si on y revient : carte « Votre avis » en fin de film, texte
  copié puis page Letterboxd ouverte, demande d'accès à leur API à côté.
- **Déconnexion Discord au play** — idée notée, mis de côté, aucun code
  (vérifier `pactl list sinks` avant/pendant lecture avec Discord en
  vocal).
- **Trousseau macOS** (Bugs connus 7) — dès qu'un Developer ID existe.
- **9 messages non traduits** et **relecture du `NOTICE`** avant
  publication (déjà notés dans `CLAUDE.md` § En attente).

Livrés et sortis de cette liste : page « Prochainement » (18 novembre,
détail ci-dessous), critiques Letterboxd des amis (21 novembre : cellule
marquée d'un trait de guillemet, extrait au survol, carte de lecture,
spoilers voilés, ← → d'un ami à l'autre), tutoriel de premier démarrage
(v0.20.2).

### Page « Prochainement » (conception validée le 18 novembre 2026)

Une page de la barre latérale avec les films et séries qui sortent
bientôt : ce que l'on suit, puis les grandes sorties.

**Activation.** Masquée par défaut : ni entrée dans la barre latérale ni
rafraîchissement tant qu'elle n'est pas activée. Interrupteur et région
dans les réglages ; plus tard, l'assistant du premier lancement écrira
dans ces mêmes réglages. La désactiver garde les suivis. Sans Seerr
relié au profil, la page n'existe pas (une version réduite à
Sonarr/Radarr serait trop pauvre).

**Sources.**
- Seerr (passerelle TMDB) : personnes, sagas, studios, chaînes, séries,
  grandes sorties. Le cœur du suivi.
- Sonarr/Radarr (calendriers) : dates exactes de ce qu'ils gèrent déjà.
- Jellyfin : prochains épisodes connus, en dernier recours.

**Suivis.** Liste par profil dans la table `Settings` (portée par profil,
comme Letterboxd : pas de nouvelle table), avec la frise en cache ; chaque
élément avec son type et son identifiant TMDB. On suit depuis les
fiches et par clic droit (« Suivre », « Suivre la saga » sur un film
d'une saga), sans écran de gestion dédié.
- Acteurs : rôles principaux seulement, c'est-à-dire les 3 à 5 premiers
  du générique TMDB (`order`). Un second rôle passe s'il a un personnage
  nommé et est dans les 8 premiers (approximation de « dans la promo »).
  Exclus : apparitions dans son propre rôle, doublages courts, émissions,
  talk-shows, courts-métrages. Séries : distribution principale de la
  saison à venir, jamais les invités.
- Réalisateurs : la réalisation seulement, ni production ni écriture.
- Studios et chaînes (Apple TV+, HBO, A24…) : une nouvelle série d'une
  chaîne suivie arrive avec « Demander » mis en avant sur la tuile
  (première saison ; pour une série déjà en bibliothèque, la nouvelle
  saison), puis le statut Seerr de la demande. Toujours au clic, jamais
  automatique.

**Dates.** Région par profil, par défaut le pays de la langue de
l'interface. Pour un film, la date de la région et son type (salle,
numérique, physique, télévision) ; sans date dans la région, la date
mondiale la plus proche marquée « hors région ». Pour une série, la
date de diffusion de la chaîne d'origine.

**Page** (maquettes validées le 18 novembre 2026).
- Bandeau du prochain titre suivi, au traitement de l'accueil : date et
  type de sortie, grand titre, raisons, « À demander » et « Fiche ».
- Rangée « Vos suivis » (pastilles photo/logo vers leur page, clic
  droit pour ne plus suivre).
- Une frise unique : ce que l'on suit et les grandes sorties (sorties à
  venir et tendance de la région, au-dessus d'un seuil de popularité,
  films et séries) mêlés à leur date, la raison « Grande sortie » le cas
  échéant. Un titre suivi et très attendu garde ses raisons et un repère
  « grande sortie », jamais en double.
- Découpage réglable, plus fin par défaut : cette semaine, semaine
  prochaine, puis une section par semaine titrée par sa date marquante,
  puis « Plus tard » ; bascule par mois (`V`), retenue par profil.
- Tuiles au style de l'accueil : « + À demander » (ou le statut de la
  demande, l'épisode, la saison) en bas à gauche sur la jaquette, date en
  pastille en haut à gauche, titre puis raisons en dessous. Grilles de 6
  à 8 colonnes. Un titre trouvé par plusieurs suivis forme une seule
  tuile, avec toutes ses raisons.
- Filtres avec raccourcis visibles : films/séries (`F`), suivis /
  grandes sorties / les deux (`G`). `D` demander, `S` suivre.

**Pages à suivre** (même gabarit pour personne, studio, chaîne, saga).
- Bandeau : photo et nom en très grand (personne), logo sur fond plat
  `#141414` (studio, chaîne), image d'un film (saga) ; bouton Suivre
  (`S`).
- Sections : « À venir », « Dans votre bibliothèque », puis le reste
  du catalogue avec « À demander ». Une saga suit l'ordre de sortie.
- Personne : pas de page à part pour les réalisateurs, la page s'adapte
  au métier ; sélecteur Acteur / Réalisateur (`R`), le suivi porte sur
  le rôle choisi. Les sections ne gardent que les rôles principaux
  (règle ci-dessus), y compris côté bibliothèque ; tout le reste
  (seconds rôles, caméos, propre rôle, voix, épisodes isolés) va dans
  « Apparaît dans », en liste de texte sans jaquettes. Remplace la page
  personne héritée de Fladder.
- Studio, chaîne : filtres type (`F`) et ordre (récents, mieux notés,
  populaires, `O`).
- Accès : distribution et équipe cliquables sur les fiches (réalisateur
  en premier), studios et chaîne en liens avec logo, ligne « Fait
  partie de la saga … », clic droit « Suivre… » partout. Identifiants
  TMDB : celui de la personne dans Jellyfin, ceux des studios, chaînes
  et sagas dans la fiche Seerr. Sans Seerr : contenu Jellyfin seul,
  pas de bouton Suivre.

**Rafraîchissement.** Une fois par jour, avec un cache, seulement si la
page est activée.

**Plus tard.** Suivi implicite (séries regardées, réalisateurs bien
notés), notifications, demande automatique pour une chaîne suivie,
assistant du premier lancement, rangée « Bientôt » sur l'accueil.

**Livré, détails d'implémentation** (18 novembre 2026).
- Bandeau : le carrousel de l'accueil (`HomeHeroSection`), les titres à
  venir convertis en éléments (image, affiche, synopsis, genres de Seerr) ;
  `metaBuilder` pour la ligne de date, `titleScale` (½) faute de logos.
- Radarr et Sonarr : leurs films et séries surveillés qui sortent dans les
  quatre mois entrent dans la frise comme des suivis (« Dans Radarr »,
  « Dans Sonarr »), d'après l'identifiant TMDB de leur calendrier.
- Pages à suivre (`lib/upcoming/entity/`) : personne (mosaïque de ses
  affiches et portrait carré, rôles principaux vérifiés film par film une
  seule fois, cache par personne), studio et chaîne (catalogue Seerr page
  par page, trois tris ; « Dans votre bibliothèque » lu dans Jellyfin par
  le nom du studio), saga (ordre de sortie). La page personne remplace
  celle héritée quand Seerr est relié ; réalisateur et scénariste sont des
  liens sur les fiches.
- Raccourcis d'une tuile : `D` ouvre la demande Seerr, `S` la fenêtre
  « Suivre… » du titre ; rappelés à côté des filtres.
- Performances : la frise en cache n'est lue qu'à l'ouverture de la page,
  décodée et encodée hors du fil de l'interface ; jaquettes en `w342`.
