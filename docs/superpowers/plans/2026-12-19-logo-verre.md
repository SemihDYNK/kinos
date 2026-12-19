# Logo Kinos : le K de verre — plan d'implémentation

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Donner au K de Kinos ses lames L3 partout, une icône d'app en verre
clair en trois pièces sur toutes les plateformes, et un K de verre dessiné en
code pour les grands usages dans l'app.

**Architecture:**
- Une seule définition Dart du K (`KinosMarkGeometry`) sert aux deux intros
  et au nouveau `KinosGlassMark`.
- Les icônes de plateforme sont produites par un script (resvg + ImageMagick)
  à partir de SVG sources versionnés. On ne retouche jamais un PNG à la main.
- Le wordmark et les intros gardent leur dessin et leur mouvement.

**Tech Stack:** Flutter (CustomPainter), flutter_svg, resvg, ImageMagick,
Python (Blender, géométrie seulement).

**Spec:** `docs/superpowers/specs/2026-12-19-logo-verre-design.md` (avec
l'étude `2026-12-19-logo-tendances-etude.md`).

## Global Constraints

- Lames L3 :
  - lame haute `M80 123C118 80 124 23 198 23H239L168 95C145 123 113 123 80 123Z` ;
  - lame basse `M80 133C118 176 124 233 198 233H239L168 161C145 133 113 133 80 133Z` ;
  - fût `M20 26H80V230H20Z` (inchangé).
- Verre clair :
  - corps en dégradé vertical `#F7F7F9` → `#B9B9C2` ;
  - liseré vif en haut, plus sombre et faible en bas ;
  - point de brillance vers 10 h, sur le haut à gauche du fût ;
  - un petit reflet sur le plat de chaque lame ;
  - lueur en croissant en bas à droite ;
  - lames un cran devant le fût, avec une ombre fine à la jonction.
- Le verre sert de 32 à 1024 px. En dessous, c'est la version plate (K
  `#FAFAFA` sur tuile `#141414`, `rx` 57,6 sur 256, K en
  `translate(32.69 28.67) scale(0.736)`).
- Aucune couleur ni taille codée en dur dans un widget : tout passe par
  `lib/theme/app_theme.dart`.
- Le wordmark (`kinos_wordmark_final.svg`, lettres INOS) est inchangé, sauf
  son K. Le mouvement des intros est inchangé.
- `dart format` seulement sur les fichiers créés. Ne jamais lancer
  `build_runner`.
- Chaque tâche :
  1. lancer les tests ;
  2. si et seulement si la sortie contient « All tests passed », commiter
     (sans push) ;
  3. puis `fvm flutter build linux --release`.
- Hors plan :
  - le nouveau rendu Galaxie (`assets/intro/intro.mp4`), reporté ;
  - l'icône Icon Composer `.icon`. La CI macOS tourne sur `macos-15`, donc
    Xcode 16, qui ne lit pas le `.icon` : c'est le repli de la spec, un
    `AppIcon.appiconset` en PNG, qui s'applique ;
  - `icons/production/kinos_adaptive_icon.png` (Android, hors cible).

## Review Focus

1. **Icône Windows sur un thème clair.** Un K de verre blanc sans tuile peut
   disparaître sur la barre des tâches claire (`#F3F3F3`). On attend un
   contraste lisible. Couvert par la vérification visuelle de la tâche 3, et
   par un repli : on garde la tuile sous Windows si ça ne tient pas.
2. **L'intro qui saute à la fin du tracé.** Si une seule des deux intros garde
   l'ancien K, le K tracé et le K posé ne coïncident plus. On attend aucune
   différence entre les deux. Couvert par le test de géométrie de la tâche 1,
   qui vérifie les deux painters.
3. **Une icône à 16 px brouillée.** Si le script applique le verre partout,
   le 16 px devient une tache grise. On attend un K plat net. Couvert par le
   test des assets de la tâche 3, qui vérifie que la couleur dominante du
   16 px vaut `#FAFAFA` ou `#141414`.
4. **Un SVG oublié avec l'ancien K.** Un fichier encore chargé (par exemple
   `kinos_icon_outline.svg`, préchargé dans `svg_utils.dart`) garderait des
   lames qui dépassent. Couvert par le test des SVG de la tâche 1, qui
   parcourt tout `icons/`.
5. **Le K de verre en très petit dans l'app.** Si quelqu'un pose
   `KinosGlassMark` à moins de 32 px, la matière se brouille. On attend le K
   plat à la place. Couvert par le test de bascule de la tâche 2.

---

### Task 1 : le K en lames L3, une seule définition

**Files:**
- Create : `lib/screens/shared/kinos_mark_geometry.dart`
- Modify :
  - `lib/screens/shared/startup_mark.dart:59-84` (`_parts`, `_signature`) ;
  - `lib/screens/shared/classic/startup_mark.dart:54-79` (même bloc) ;
  - `tools/blender/startup_intro.py:40-45` (`TOP_LEAF`, `BOTTOM_LEAF`) ;
  - `icons/kinos_icon.svg`, `kinos_signature_final.svg`, `kinos_app_icon.svg`,
    `kinos_wordmark_final.svg`, `kinos_wordmark_signature.svg`,
    `kinos_icon_outline.svg`, `kinos_signature.svg`, `kinos_wordmark.svg`.
- Test : `test/screens/kinos_mark_geometry_test.dart`

**Interfaces:**
- Produces : `abstract final class KinosMarkGeometry` avec :
  - `static const double extent = 256` ;
  - `static final Path stem`, `upperBlade`, `lowerBlade` ;
  - `static final List<Path> parts` (dans cet ordre : fût, lame haute, lame
    basse) ;
  - `static final Path signature` (les trois réunis).

  Les deux `_StartupMarkPainter` y lisent leurs tracés, à la place de leurs
  copies.

- [ ] **Step 1 : écrire les tests qui échouent**

```dart
test('les lames restent à 3 unités du fût', () {
  expect(KinosMarkGeometry.stem.getBounds(), const Rect.fromLTRB(20, 26, 80, 230));
  expect(KinosMarkGeometry.upperBlade.getBounds().top, 23);
  expect(KinosMarkGeometry.lowerBlade.getBounds().bottom, 233);
  expect(KinosMarkGeometry.signature.getBounds(), const Rect.fromLTRB(20, 23, 239, 233));
});

test('aucun SVG de icons/ ne garde les anciennes lames', () {
  for (final f in Directory('icons').listSync().whereType<File>()
      .where((f) => f.path.endsWith('.svg'))) {
    final svg = f.readAsStringSync();
    expect(svg, isNot(contains('124 15 198 15')), reason: f.path);
    expect(svg, isNot(contains('124 241 198 241')), reason: f.path);
  }
});

test('les deux intros tracent le même K', () {
  // Lire les deux fichiers source : aucun ne doit redéfinir ses tracés.
  for (final p in ['lib/screens/shared/startup_mark.dart',
                   'lib/screens/shared/classic/startup_mark.dart']) {
    final src = File(p).readAsStringSync();
    expect(src, contains('KinosMarkGeometry'), reason: p);
    expect(src, isNot(contains('cubicTo(118, 80')), reason: p);
  }
});
```

- [ ] **Step 2 : vérifier l'échec**
  Run : `fvm flutter test test/screens/kinos_mark_geometry_test.dart`
  Expected : FAIL (`KinosMarkGeometry` n'existe pas).

- [ ] **Step 3 : créer `kinos_mark_geometry.dart`** avec les tracés des
  Global Constraints, en `Path()..moveTo/cubicTo/lineTo` comme dans les
  painters actuels. Puis remplacer `_parts` et `_signature` dans les deux
  `startup_mark.dart` par des renvois à `KinosMarkGeometry.parts` et
  `.signature`. Le reste (`_kLeft`, `_extent`, les métriques) est inchangé.

- [ ] **Step 4 : mettre les SVG à jour** avec
  `sed -i 's/124 15 198 15/124 23 198 23/; s/124 241 198 241/124 233 198 233/' icons/*.svg`.
  Si un fichier écrit les lames autrement (repère transformé), le test le
  dira : corriger ce fichier à la main.
  Dans `tools/blender/startup_intro.py`, remplacer `(124, 15), (198, 15)`,
  `(239, 15)`, `(124, 241), (198, 241)` et `(239, 241)` par 23 et 233.

- [ ] **Step 5 : relancer les tests**
  Run : `fvm flutter test test/screens/ test/onboarding/intro_preview_test.dart`
  Expected : « All tests passed! ».

- [ ] **Step 6 : vérifier l'intro dans l'app**
  Lancer Kinos, sur la Galerie de verre puis sur l'Aurore (Réglages →
  Apparence). Le K tracé doit se fondre dans le K posé, sans saut.

- [ ] **Step 7 : commiter et reconstruire**
  `git add` des fichiers de la tâche, puis
  `git commit -m "feat(brand): K blades level with the stem (L3), one shared geometry"`,
  puis `fvm flutter build linux --release`.

---

### Task 2 : `KinosGlassMark`, le K de verre dans l'app

**Files:**
- Create :
  - `lib/screens/shared/kinos_glass_mark.dart` ;
  - `test/screens/kinos_glass_mark_test.dart`.
- Modify :
  - `lib/theme/app_theme.dart` (jetons `AppBrand`) ;
  - `lib/screens/shared/kinos_logo.dart` ;
  - `lib/onboarding/steps/welcome_step.dart:19` ;
  - `lib/screens/settings/about_settings_page.dart:82`.

**Interfaces:**
- Consumes : `KinosMarkGeometry.stem/upperBlade/lowerBlade/signature` (tâche 1),
  `wordmarkLetters` et `wordmarkRight` (`wordmark_letters.dart`).
- Produces :
  - `KinosGlassMark({double size = 64})` : le K de verre seul, carré. En
    dessous de `AppBrand.glassMarkMinSize`, il rend `KinosIcon(size:)` à la
    place.
  - `KinosGlassWordmark({double width = AppBrand.wordmarkWidth})` : le K de
    verre, puis les lettres INOS pleines en `AppColors.textPrimary`, au ratio
    `AppBrand.wordmarkAspectRatio`.
  - Libellé sémantique « Kinos » sur les deux.

- [ ] **Step 1 : écrire les tests qui échouent**

```dart
testWidgets('en dessous de 32 px, le K redevient plat', (t) async {
  await t.pumpWidget(const Center(child: KinosGlassMark(size: 24)));
  expect(find.byType(KinosIcon), findsOneWidget);
});
testWidgets('à 64 px, le K est en verre et garde sa taille', (t) async {
  await t.pumpWidget(const Center(child: KinosGlassMark(size: 64)));
  expect(find.byType(KinosIcon), findsNothing);
  expect(t.getSize(find.byType(KinosGlassMark)), const Size(64, 64));
  expect(find.bySemanticsLabel('Kinos'), findsOneWidget);
});
testWidgets('le wordmark de verre garde le ratio du wordmark', (t) async {
  await t.pumpWidget(const Center(child: KinosGlassWordmark(width: 237.2)));
  expect(t.getSize(find.byType(KinosGlassWordmark)).height, closeTo(64, .1));
});
```

  Ajouter un aperçu, sur le modèle de
  `test/stats/ticket_materials_preview_test.dart` : avec
  `KINOS_MARK_PNG=chemin.png`, il écrit le K de verre à 32, 64 et 256 px, et
  le wordmark de verre, sur `#0A0A0A`.

- [ ] **Step 2 : vérifier l'échec**
  Run : `fvm flutter test test/screens/kinos_glass_mark_test.dart`
  Expected : FAIL (les widgets n'existent pas).

- [ ] **Step 3 : ajouter les jetons dans `AppBrand`**
  - `glassMarkMinSize = 32.0` ;
  - `glassBodyTop = Color(0xFFF7F7F9)` et `glassBodyBottom = Color(0xFFB9B9C2)` ;
  - `glassRimTop = Color(0xFFFFFFFF)`, `glassRimMid = Color(0x598D8D96)`,
    `glassRimBottom = Color(0x996D6D76)` ;
  - `glassRimWidth = 6 / 256` (fraction de la taille du signe) ;
  - `glassSeamShadow = Color(0xA6000000)`, `glassSeamOffset = Offset(-2.5 / 256, 2 / 256)`,
    `glassSeamBlur = 2.4 / 256` ;
  - `glassGlow = Color(0x4DFFFFFF)`.

  Les valeurs viennent de `logo-maquettes.html` (style `bright`).

- [ ] **Step 4 : écrire le painter**, dans `kinos_glass_mark.dart`
  (`_GlassMarkPainter`, dans le repère de 256 unités du signe, mis à
  l'échelle). Pour chaque pièce, dans l'ordre fût, lame haute, lame basse :
  1. pour les lames seulement, une ombre de jonction (`MaskFilter.blur`,
     décalage `glassSeamOffset`) ;
  2. le corps en dégradé, dans la pièce (`clipPath`) ;
  3. le liseré (trait du contour, deux fois plus épais, clippé dans la pièce) ;
  4. le reflet (dégradé radial). Centres et rayons pris dans
     `logo-maquettes.html` : fût (34, 34) r 62, lame haute (196, 26) r 34,
     lame basse (150, 150) r 30.

  Puis la lueur en croissant, clippée dans `signature` (ellipse centrée en
  (176, 250), rayons 120 × 42, flou de 18). Le centre du reflet de la lame
  haute passe à (196, 34) : le plat est descendu de 8 unités.
  `KinosGlassWordmark` peint le même K, puis `wordmarkLetters` en plein.

- [ ] **Step 5 : brancher les widgets**
  - `KinosLogo` (connexion, À propos) passe à `KinosGlassWordmark`, et garde
    son `Hero` ;
  - `welcome_step.dart` passe à
    `KinosGlassWordmark(width: AppOnboardingLayout.wordmarkWidth)` ;
  - la `applicationIcon` de la page À propos passe à
    `KinosGlassMark(size: 55)`.

  La capsule (`side_navigation_bar.dart`), le Wrapped et les réglages
  gardent `KinosIcon` et `KinosWordmark`, plats.

- [ ] **Step 6 : relancer les tests et regarder l'aperçu**
  Run :
  `fvm flutter test test/screens/ test/onboarding/ test/screens/login/`
  Expected : « All tests passed! ».
  Puis :
  `KINOS_MARK_PNG=/tmp/claude-1000/s/842779441062/scratchpad/mark.png fvm flutter test test/screens/kinos_glass_mark_test.dart`.
  Le PNG doit ressembler à la carte « Verre clair » de la maquette.

- [ ] **Step 7 : commiter et reconstruire**
  `git commit -m "feat(brand): clear-glass K for the login, about and welcome screens"`,
  puis `fvm flutter build linux --release`.

---

### Task 3 : les icônes de plateforme en verre

**Files:**
- Create :
  - `icons/source/k_fut.svg`, `k_lame_haute.svg`, `k_lame_basse.svg` (contour
    plat, une pièce chacun) ;
  - `icons/source/kinos_app_icon_glass.svg` (tuile et K de verre, repris de
    la maquette `bright`) ;
  - `icons/source/kinos_k_glass.svg` (le K de verre sans tuile) ;
  - `tools/icons/render_icons.sh` ;
  - `test/assets/app_icon_assets_test.dart`.
- Regenerate (par le script, jamais à la main) :
  - `macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_{16,32,64,128,256,512,1024}.png` ;
  - `windows/runner/resources/app_icon.ico` (16, 24, 32, 48, 64, 96, 128, 256) ;
  - dans `icons/production/` : `kinos_icon.png` (512), `kinos_icon_512.png`,
    `kinos_icon_desktop.png` (512, AppImage), `kinos_macos_icon.png` (1024),
    `kinos_store_icon.png` (1024), `kinos_icon.ico` (16, 32, 48, 64, 256,
    installeur).

**Interfaces:**
- Consumes : les tracés L3 (tâche 1) et les valeurs du verre (jetons
  `AppBrand.glass*`, tâche 2). Les SVG sources reprennent les mêmes
  couleurs : le script ne lit pas le Dart.
- Produces : `tools/icons/render_icons.sh`, sans argument, idempotent. Il
  régénère tous les fichiers ci-dessus.

- [ ] **Step 1 : écrire le test qui échoue**

```dart
// Pour chaque PNG de l'appiconset et de icons/production : la largeur lue
// dans l'en-tête PNG vaut la taille attendue.
test('les tailles des icônes macOS correspondent à leur nom', () { ... });

// Le 16 px est plat : sa couleur dominante (histogramme de package:image)
// est #FAFAFA ou #141414, et aucun gris intermédiaire ne dépasse 30 % des
// pixels opaques.
test('l\'icône 16 px est plate', () { ... });

// Le 1024 px est en verre : il contient au moins 200 couleurs distinctes.
test('l\'icône 1024 px est en verre', () { ... });

// Le .ico Windows contient les tailles 16, 24, 32, 48, 64, 96, 128, 256
// (lues dans le répertoire ICONDIR).
test('l\'ico Windows a toutes ses tailles', () { ... });
```

  Utiliser `package:image` (déjà une dépendance directe, `^4.5.4`) pour
  décoder les PNG et les `.ico`.

- [ ] **Step 2 : vérifier l'échec**
  Run : `fvm flutter test test/assets/app_icon_assets_test.dart`
  Expected : FAIL (16 px ou `.ico` pas encore conformes, ou seuil de
  couleurs du 1024 non atteint par l'icône plate actuelle).

- [ ] **Step 3 : écrire les sources et le script**
  - Le script fait `resvg --width N --height N` pour chaque taille :
    `kinos_app_icon_glass.svg` à 32 px et plus, `kinos_app_icon.svg` (plat)
    en dessous.
  - Sous Windows, il prend `kinos_k_glass.svg` à 48 px et plus, et le plat en
    dessous, puis assemble le tout avec `magick ... app_icon.ico`.
  - `kinos_macos_icon.png` passe de 1024×1031 à 1024×1024.
  - `set -euo pipefail`. Le script vérifie au début que `resvg` et `magick`
    sont là.

- [ ] **Step 4 : lancer le script, puis les tests**
  Run :
  `bash tools/icons/render_icons.sh && fvm flutter test test/assets/`
  Expected : « All tests passed! ».

- [ ] **Step 5 : vérifier sur fond clair (Review Focus 1)**
  `magick -size 300x120 xc:'#F3F3F3' windows/runner/resources/app_icon.ico[0] -geometry +20+20 -composite /tmp/claude-1000/s/842779441062/scratchpad/win-light.png`,
  puis regarder l'image. Si le K de verre ne se détache pas du fond clair,
  le montrer à l'utilisateur et lui proposer de garder la tuile sous
  Windows (`kinos_app_icon_glass.svg` à toutes les tailles ≥ 48).
  Ne rien décider seul.

- [ ] **Step 6 : commiter et reconstruire**
  `git commit -m "feat(brand): clear-glass app icons from one script, flat below 32 px"`,
  puis `fvm flutter build linux --release`. Vérifier l'icône dans le dock
  (`kinos_icon_desktop.png` sert à l'AppImage, pas au bundle du dock :
  regarder le PNG lui-même). Le rendu macOS et Windows se vérifie sur la
  prochaine CI de release, lancée par l'utilisateur.
