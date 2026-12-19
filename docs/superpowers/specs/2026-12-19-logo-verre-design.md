# Logo Kinos : le K de verre (design)

Design du 19 décembre 2026, validé pendant le brainstorming. L'étude des
tendances qui l'a précédé est dans `2026-12-19-logo-tendances-etude.md`.
Les maquettes sont dans `.superpowers/brainstorm/` (non versionné) :
`k-lames-hauteur.html` et `logo-maquettes.html`.

## Intention

Le logo actuel a la bonne forme, mais il est plat alors que l'app est passée
au verre et à la lumière. Il doit aussi devenir une identité de marque pour la
version distribuable : icône de dock, page de release, favicon.

Ce qui a été écarté pendant le brainstorming :
- les nouvelles formes de K (gélule, coupé) ;
- les symboles sans K (faisceau, billet) ;
- les wordmarks en Barlow Condensed tapé ou dessiné, en Inter et en Fraunces ;
- le verre fumé pour l'icône ;
- un nouveau geste d'intro.

**Critère de réussite :** à côté des autres icônes du dock, on voit un objet
de verre clair, et c'est toujours le K de Kinos. En petit (16 à 24 px), il
reste aussi net qu'aujourd'hui.

## 1. La forme : lames L3

Les plats des lames sont ramenés vers le fût. Ils gardent 3 unités de
dépassement optique, contre 11 aujourd'hui. Seuls le plat et le point de
courbe qui le rejoint bougent. La jonction avec le fût et la pointe
intérieure ne bougent pas.

| | Aujourd'hui | L3 |
|---|---|---|
| Fût | `M20 26H80V230H20Z` | inchangé |
| Lame haute | `M80 123C118 80 124 15 198 15H239L168 95C145 123 113 123 80 123Z` | `M80 123C118 80 124 23 198 23H239L168 95C145 123 113 123 80 123Z` |
| Lame basse | `M80 133C118 176 124 241 198 241H239L168 161C145 133 113 133 80 133Z` | `M80 133C118 176 124 233 198 233H239L168 161C145 133 113 133 80 133Z` |

Sources du K à mettre à jour (même géométrie partout) :

- `icons/kinos_icon.svg`, `kinos_signature_final.svg`, `kinos_app_icon.svg`,
  `kinos_wordmark_final.svg`, `kinos_wordmark_signature.svg`,
  `kinos_icon_outline.svg`.
  `kinos_signature.svg`, `kinos_wordmark.svg` et `assets/Icon.svg` sont des
  versions de travail : on ne les touche que si du code les charge (à vérifier
  par recherche dans `lib/` et `pubspec.yaml`).
- `lib/screens/shared/startup_mark.dart` et
  `lib/screens/shared/classic/startup_mark.dart` : les `cubicTo` et `lineTo`
  des lames (15 → 23, 241 → 233). Ce sont les tracés de l'intro, et leur
  animation ne change pas.
- `tools/blender/intro_concepts.py` : le K de la scène, pour le prochain
  rendu.

## 2. L'icône d'app : verre clair, en trois pièces

**Matière.** Le K reste blanc, mais devient du verre clair.
- Corps : dégradé vertical de `#F7F7F9` à `#B9B9C2`.
- Liseré : vif en haut, plus sombre et faible en bas.
- Point de brillance vers 10 h, en haut à gauche du fût. Chaque lame a un
  petit reflet sur son plat.
- Lueur en croissant en bas à droite.
- Les lames sont un cran devant le fût, avec une ombre fine à la jonction.

C'est le langage de `AppMaterial`, sans le renforcer. La tuile reste
`#141414`, avec son liseré discret et le K au même placement
(`translate(32.69 28.67) scale(0.736)`).

**Trois pièces séparées :** le fût, la lame haute et la lame basse. C'est la
construction en couches d'Apple depuis la version 27. Elle sert aussi aux
styles système.

**Seuils.** Le verre sert de 32 px à 1024 px. En dessous, c'est la version
plate (K blanc `#FAFAFA` sur `#141414`). Aucune matière ne survit à 16 px.

**Source unique :** un fichier par pièce, en SVG plat (contour seul), dans
`icons/source/` : `k_fut.svg`, `k_lame_haute.svg`, `k_lame_basse.svg`. La
matière est appliquée par l'outil de chaque plateforme, ou par le script de
rendu.

### Par plateforme

- **macOS.** Une icône Icon Composer (`.icon`) avec les trois pièces en
  couches, pour que le système produise lui-même Sombre, Transparent et
  Teinté.
  **À vérifier en premier :** Icon Composer demande macOS Tahoe 26.4 ou plus
  récent. Il faut savoir si la CI (`.github/workflows/desktop-test.yml`,
  runner macOS) et Flutter savent intégrer un `.icon` dans `macos/Runner`.
  **Repli :** l'`AppIcon.appiconset` actuel (16 à 1024), avec les PNG rendus
  depuis le verre (plats à 16 px).
- **Windows.** `windows/runner/resources/app_icon.ico` : le K de verre sans
  tuile, sur fond transparent, à 48 et 256 px, comme le recommande
  Microsoft ; le K plat à 16, 24 et 32 px.
- **Linux.** Des PNG de l'icône verre (AppImage, `icons/production/`).
- **`icons/production/`** : à régénérer (`kinos_icon.png`,
  `kinos_icon_512.png`, `kinos_icon_desktop.png`, `kinos_macos_icon.png`,
  `kinos_store_icon.png`, `kinos_icon.ico`). `kinos_icon.png` sert aussi à
  `flutter_native_splash`.

**Rendu des PNG.** Un script reproductible, `tools/icons/render_icons.sh`.
Il assemble les trois pièces dans un SVG de verre
(`icons/source/kinos_app_icon_glass.svg`, avec dégradés, flou et ombre),
puis le rend en PNG par taille avec un moteur qui gère les filtres SVG
(resvg). Il produit aussi les `.ico`. Les PNG ne doivent jamais être
retouchés à la main, pour que la prochaine modification refasse tout d'un
coup.

## 3. Le wordmark : inchangé

C'est `kinos_wordmark_final.svg` tel quel, avec le K en L3. Les lettres INOS
ne changent pas (`wordmark_letters.dart` non plus).

## 4. Dans l'app

- **Le K plat** (`KinosIcon`, SVG) : capsule latérale, notifications, petites
  tailles, Wrapped. Sur du verre déjà dépoli, un K de verre ferait du verre
  sur du verre.
- **Le K de verre** : page À propos (`about_settings_page.dart`), accueil de
  l'onboarding (`welcome_step.dart`), écran de connexion (`KinosLogo`). Il est
  à côté de « INOS », qui reste blanc et plat.
- **Le K de verre est un widget Flutter dessiné en code** (`KinosGlassMark`,
  avec un `CustomPainter`), pas un SVG : `flutter_svg` ne gère ni le flou ni
  les ombres. Il reprend les tracés L3 de `startup_mark.dart` (une seule
  définition partagée) et les jetons de lumière de `AppMaterial`. Il n'a pas
  de couleur codée en dur hors des jetons : ceux qui manquent sont ajoutés à
  `app_theme.dart`.
- Le K de verre ne prend pas la teinte du film. Ce serait une option future,
  hors de ce design.

## 5. Intros : inchangées, sauf la vidéo Galaxie plus tard

Les styles Galerie de verre et Aurore dessinent le K en code : ils prennent
les lames L3 automatiquement, par le point 1.

**Galaxie** (`assets/intro/intro.mp4`) est un rendu Blender de l'ancien K :
1920×1080, 60 i/s, 960 images. Le refaire avec les lames L3 prendrait
**une nuit de rendu**. La seule mesure connue est de 3 à 7 s par image à
640×360 sous Cycles (RX 6700 XT). En 1080p, il faut compter de l'ordre de
30 à 60 s par image, soit environ 8 à 16 h pour 960 images. Moins si l'on ne
refait que les images où le K est visible.
**Décision (19 décembre) : reporté, on laisse comme c'est.** La vidéo garde
l'ancien K. Contrairement à ce que cette spec supposait, l'écart se voit :
à la fin de l'intro, Flutter redessine le K exactement sur la dernière image
figée de la vidéo (`StartupVideo.markSizeFor`), donc chaque plat de lame saute
d'environ 7 px à 1920 px de large, à chaque lancement sous Galaxie (le style
par défaut sous Linux et macOS). L'utilisateur l'accepte pour l'instant.
Les deux sorties, quand on y reviendra : refaire le rendu avec
`tools/blender/intro_concepts.py` (le K y est déjà en L3 ; même animation, puis
réexporter `blade_track.json` si la lame bouge), ou garder dans
`KinosMarkGeometry` un K de secours aux anciennes lames, utilisé seulement
pour ce raccord, jusqu'au nouveau rendu.

**Icône Windows (19 décembre) :** laissée telle que commitée, K de verre sans
tuile à 48 px et plus. Il est pâle sur une barre des tâches claire. Si cela
gêne, la tuile sur toutes les tailles tient en une ligne de
`tools/icons/render_icons.sh`.

## Hors périmètre

Nouveau wordmark, nouvelles intros, teinte du film sur le logo, logo animé
hors intro, refonte de `kinos_notification_icon.png` (déjà plat).

## Vérification

- Comparer avant et après aux tailles 16, 24, 32, 64, 128 et 1024, sur fond
  sombre et sur fond clair.
- Faire une capture des intros Galerie et Aurore, pour vérifier que le K
  tracé tombe juste (pas de saut entre le tracé et le K plein final).
- Vérifier l'icône dans le dock macOS (styles Défaut, Sombre, Transparent,
  Teinté) et dans la barre des tâches Windows, sur la CI de release.
- Les widgets touchés restent atteignables au clavier comme avant. Le logo
  n'est pas interactif, rien ne change de ce côté.
