# Direction artistique 1.0, lot 1 : la matière — plan d'implémentation

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**But :** donner à toute l'app le nouveau verre, les gélules sans contour, le halo des tuiles et une navigation discrète.

**Architecture :** un seul filtre de verre (`glassFilter`) sert aux panneaux et à la navigation. Une seule face de commande (`PillFace`) sert aux boutons du thème, aux filtres et aux onglets. Le halo est une petite image floutée d'avance, peinte par une couche qui entoure chaque rangée, **hors** de son défilement : rien ne peut le couper.

**Technique :** Flutter 3.47.0 (`.fvm/flutter_sdk/bin/flutter`), Riverpod, aucun paquet ajouté.

**Conception :** `docs/superpowers/specs/2026-12-22-direction-artistique-1-0-design.md` (sections 1, 2 et 10)

## Contraintes générales

- Couleurs, tailles et durées : jetons dans `lib/theme/app_theme.dart`, jamais en dur dans un widget.
- Contraste du texte : 4,5:1 au moins, même sur une image blanche.
- Tout élément interactif reste atteignable aux flèches, avec un focus visible. Le focus l'emporte sur le survol.
- Pas de shader : `ImageFilter` et `ColorFilter` seulement.
- Aucun `BackdropFilter` dans un contenu qui défile, sauf les badges d'affiche existants.
- Animations réduites : états appliqués sans fondu. Contraste élevé : panneaux opaques, sans flou.
- Le lecteur garde son verre actuel. Tickets, Wrapped, intro et logo ne changent pas.
- Ne jamais lancer `build_runner`. `dart format` sur les fichiers touchés seulement, jamais sur un dossier ni un fichier d'amont.
- Textes en français. Un commit local par tâche ; aucun push.
- `flutter` désigne ci-dessous `.fvm/flutter_sdk/bin/flutter`. État de départ : 356 tests réussis dans `test/widgets test/theme test/profiles`.

## À surveiller en relecture

1. **Page déjà défilée retrouvée par « Retour »** : la barre du haut doit avoir son verre tout de suite, pas au premier coup de molette (tâche 5).
2. **Tuile à moitié sortie de sa rangée** : son halo ne dépasse que depuis la partie visible (tâche 4).
3. **Affiche illisible ou absente** : pas de halo, aucune erreur (tâche 4).
4. **Passage rapide de la souris sur vingt affiches** : un seul halo, celui de la dernière, même si une image plus ancienne arrive après (tâche 4).
5. **Bouton focalisé au clavier et survolé, avec une icône teintée sur une fiche** : fond blanc, texte et icône noirs (tâche 3).

## Fichiers

| Fichier | Rôle |
|---|---|
| `lib/theme/glass_filter.dart` (nouveau) | le filtre du verre et celui du choix actif |
| `lib/widgets/shared/pill_face.dart` (nouveau) | la face d'une commande, selon son état |
| `lib/widgets/shared/poster_halo.dart` (nouveau) | la couche du halo et l'enregistrement d'une tuile |
| `lib/widgets/shared/halo_image.dart` (nouveau) | l'image floutée d'une affiche et son cache |
| `lib/widgets/shared/frosted_surface.dart` | nouveau panneau ; ancien verre gardé pour le lecteur |
| `lib/widgets/shared/glass_button.dart`, `glass_tabs.dart`, `lib/screens/shared/chips/filter_button.dart` | passent à `PillFace` |
| `lib/widgets/navigation_scaffold/components/` | barre du haut, barre latérale, bulle du profil |
| `lib/theme/app_theme.dart` | jetons, thème des boutons, `FocusRing` |

---

### Tâche 1 : essai jetable et mesure

Rien de cette tâche n'est enregistré, sauf la mesure. Elle décide si le plan continue tel quel.

- [ ] **Étape 1 : la sonde.** Dans `dashboard_screen.dart`, sous la variable d'environnement `KINOS_SCROLL_PROBE=1` : attendre 8 s après l'ouverture, faire 6 allers-retours de l'accueil (`animateTo` jusqu'à 2400 px, 1,5 s chacun), relever `FrameTiming` (`SchedulerBinding.addTimingsCallback`), puis écrire sur la sortie standard le nombre d'images et les p50, p90 et p99 de `buildDuration` et `rasterDuration`.
- [ ] **Étape 2 : mesure de départ.** Demander à l'utilisateur de fermer Kinos. Puis `flutter build linux --profile --no-pub` et trois lancements. Garder la médiane des trois.
- [ ] **Étape 3 : le verre d'essai.** Dans `FrostedSurface`, remplacer le flou par la composition de la tâche 2 ; dans `GlassTabs`, la pastille par un second `BackdropFilter` imbriqué (filtre `litFilter` de la tâche 2).
- [ ] **Étape 4 : regarder.** Capture sur un fond brun, un fond noir et des affiches claires. Attendu : la barre garde la teinte du fond, la pastille active l'éclaircit, aucun carré noir ni bord sale autour du verre imbriqué.
- [ ] **Étape 5 : mesurer de nouveau**, mêmes conditions.
- [ ] **Étape 6 : décider.** Continuer si le p90 de `rasterDuration` augmente de moins de 2 ms et reste sous la durée d'une image à l'écran de l'utilisateur. Sinon, s'arrêter et lui montrer les chiffres, avec le repli prévu par la conception (flou précalculé pour la barre).
- [ ] **Étape 7 : tout retirer** (`git restore lib`), puis noter les mesures dans `PROJET.md`, à la ligne « Direction artistique ». Commit : `docs: glass performance baseline`.

---

### Tâche 2 : le verre

**Fichiers :** créer `lib/theme/glass_filter.dart`, `test/theme/glass_filter_test.dart` ; modifier `lib/theme/app_theme.dart` (`AppGlass`), `lib/widgets/shared/frosted_surface.dart`, `lib/widgets/shared/anchored_popover.dart`, les trois fichiers du lecteur qui utilisent `FrostedSurface`, `video_player_controls.dart` ; tester `test/widgets/frosted_surface_test.dart`.

**Produit :**
- `ImageFilter glassFilter({double amount = 1})` : flou, saturation 1,2, puis plafond des clairs. À 0, l'image est inchangée ; le plafond glisse du blanc à `AppGlass.cap`.
- `ImageFilter litFilter()` : `glassFilter` (flou 14), puis luminosité × 1,12 et saturation 1,2. Pour le choix actif de la navigation.
- `FrostedSurface({child, borderRadius, depth, legacy = false})` ; `AnchoredPopover(legacyGlass: false)`.
- Jetons `AppGlass` : `blur = 26`, `cap = Color(0xFF5E5E5E)`, `litBlur = 14`, `litGain = 1.12`, `saturation = 1.2`, `panelVeil = Color(0x38141416)`, `litVeil = Color(0x14FFFFFF)`. Rayon des panneaux : `AppRadii.sheetBorder` passe à 30.

- [ ] **Étape 1 : tests de rendu qui échouent.** Un assistant `Future<Color> under(WidgetTester, Color background, Widget glass)` pose le verre (200 × 100) sur un fond uni, capture par `RenderRepaintBoundary.toImage` et rend le pixel central.

```dart
testWidgets('un fond blanc est plafonné : texte blanc à 4,5:1', (t) async {
  final bar = await under(t, Colors.white, bareGlass());
  final lit = await under(t, Colors.white, litOverGlass());
  expect(contrast(Colors.white, bar), greaterThanOrEqualTo(4.5));
  expect(contrast(Colors.white, lit), greaterThanOrEqualTo(4.5));
});
testWidgets('un fond brun garde sa teinte et sa clarté', (t) async {
  const brown = Color(0xFF442F1E);
  final bar = await under(t, brown, bareGlass());
  final lit = await under(t, brown, litOverGlass());
  expect(hueGap(bar, brown), lessThan(8));
  expect(hueGap(lit, brown), lessThan(8));
  expect((luma(bar) - luma(brown)).abs(), lessThan(.02));
  expect(luma(lit), greaterThan(luma(bar)));
});
testWidgets('amount 0 ne change rien', (t) async {
  expect(await under(t, Colors.white, bareGlass(amount: 0)), Colors.white);
});
```

- [ ] **Étape 2 :** `flutter test test/theme/glass_filter_test.dart` — échec attendu, fichier absent.
- [ ] **Étape 3 : écrire `glass_filter.dart`.** `ImageFilter.compose` ; plafond par `ColorFilter.mode(cap, BlendMode.darken)` ; saturation et luminosité par `ColorFilter.matrix`.
- [ ] **Étape 4 : relancer** — succès attendu. Si la teinte du choix actif dépasse 8°, réduire `litVeil`, jamais la mesure.
- [ ] **Étape 5 : tests de `FrostedSurface`.** Ajouter : aucun `MaterialLight` ni bordure dans un panneau neuf ; `legacy: true` garde l'ancien rendu ; `depth: false` n'a pas d'ombre. Le test « contraste élevé » existant reste vrai.
- [ ] **Étape 6 : réécrire `FrostedSurface`.** Neuf : découpe, `glassFilter()`, voile `panelVeil`, ombre `MaterialShadow`. Le paramètre `color` disparaît ; le compilateur donne les appels à corriger. L'ancien rendu devient une classe privée, choisie par `legacy`.
- [ ] **Étape 7 : le lecteur.** `legacy: true` dans `video_player_controls_extras.dart`, `video_player_options_sheet.dart`, `video_player_next_wrapper.dart` ; `legacyGlass: true` sur ses `AnchoredPopover`.
- [ ] **Étape 8 :** `flutter analyze` sans nouvelle erreur, et `flutter test test/theme test/widgets test/profiles` réussi. Les images de référence qui changent sont regardées une à une avant `--update-goldens`.
- [ ] **Étape 9 : commit** `feat(ui): one matte glass that keeps the colour beneath`.

---

### Tâche 3 : les commandes

**Fichiers :** créer `lib/widgets/shared/pill_face.dart`, `test/widgets/pill_face_test.dart` ; modifier `glass_button.dart`, `glass_tabs.dart`, `filter_button.dart`, `frosted_surface.dart` (`ActiveMaterial`), `app_theme.dart` (boutons pleins, à contour, à icône, segmentés ; `FocusRing`), `seerr_discover_screen.dart`.

**Consomme :** les jetons de la tâche 2.

**Produit :**
- `PillFace({required bool hovered, focused, pressed, selected = false, primary = false, idleFill = true, required Widget child})`.
- `Color PillFace.inkOf(BuildContext)` : la couleur du texte et des icônes. `GlassInk` la suit quand le focus est là.
- `FocusRing(onStates: void Function({required bool focused, required bool hovered})?)`.
- Jetons `AppPill` : `idle = Color(0x1CFFFFFF)`, `hoverTint = .30`, `selectedNeutral = Color(0x38FFFFFF)`, `selectedTint = .27`, `glowBlur = 18`, `focusGap = 3`, `focusGlow = 20`, `danger = Color(0xFFE05252)`.

| État (le premier vrai gagne) | Fond | Texte | Autour |
|---|---|---|---|
| focus | `AppColors.focus` | `AppColors.background` | anneau net à 3 px et halo blanc |
| principale | `heroLight`, sinon blanc | `AppColors.background` | halo court |
| choix actif | `heroLight` à 27 % sur `heroDeep` ; `selectedNeutral` hors d'une fiche | blanc | halo court |
| survol | `heroLight` à 30 %, sinon blanc à 30 % | blanc | halo court |
| repos | `idle`, ou rien si `idleFill: false` | blanc ; 78 % si `idleFill: false` | rien |

- [ ] **Étape 1 : tests qui échouent.**

```dart
testWidgets('focus et survol ensemble : le focus gagne', (t) async {
  await pump(t, hovered: true, focused: true);
  expect(fillOf(t), AppColors.focus);
  expect(inkOf(t), AppColors.background);
});
testWidgets('sur une fiche, l’icône teintée devient noire au focus', (t) async {
  await pump(t, focused: true, tinted: true, child: const GlassInk(child: Icon(Icons.favorite)));
  expect(iconColorOf(t), AppColors.background);
});
testWidgets('un choix non actif n’a aucune forme', (t) async {
  await pump(t, idleFill: false);
  expect(fillOf(t).a, 0);
});
testWidgets('aucun état n’a de contour ni de MaterialLight', (t) async {
  for (final state in allStates) {
    await pumpState(t, state);
    expect(borderOf(t), isNull);
    expect(materialLights(t), isEmpty);
  }
});
```

- [ ] **Étape 2 :** lancer le test — échec attendu.
- [ ] **Étape 3 : écrire `PillFace`.** Fondu de `AppDurations.hover`, nul si les animations sont réduites. Grossissement et enfoncement actuels gardés.
- [ ] **Étape 4 : la brancher.** `glassButtonBackground` et `glassPrimaryBackground` la rendent ; `foregroundColor` du thème devient noir au focus. Boutons segmentés : mêmes fonds, sans `side`. `ActiveMaterial` devient le fond « choix actif ».
- [ ] **Étape 5 : `FilterButton`.** Il lit ses états par `FocusRing.onStates`, avec `hoverOutline: false` et `idleFill: false` pour un choix d'un groupe. Un bouton d'action seul (« Filtres ») garde son fond au repos : nouveau paramètre `standalone = false`.
- [ ] **Étape 6 : `FocusRing`.** Le survol d'un élément sans `posterMotion` donne le voile `AppMaterial.hoverFill` au lieu d'un contour. L'anneau de focus ne change pas.
- [ ] **Étape 7 : Découvrir.** Retirer le `FrostedSurface` qui entoure « Tout, Films, Séries ».
- [ ] **Étape 8 :** ajouter un test : dans un groupe de trois `FilterButton`, un seul a un fond ; Tab puis Entrée en choisit un autre.
- [ ] **Étape 9 :** `flutter analyze`, `flutter test test/widgets test/theme test/settings test/seerr` ; relire les images changées.
- [ ] **Étape 10 : commit** `feat(ui): commands are one pill, no outline`.

---

### Tâche 4 : le halo

**Fichiers :** créer `lib/widgets/shared/halo_image.dart`, `lib/widgets/shared/poster_halo.dart`, `test/widgets/poster_halo_test.dart` ; modifier `app_theme.dart` (`FocusRing`, `AppSpacing.gridGap`, jetons), `lib/util/focus_provider.dart` (`FocusButton`), les tuiles et rangées listées à l'étape 6.

**Produit :**
- `Future<ui.Image?> haloImageOf(ImageProvider poster, double aspectRatio)` : `null` si l'image échoue. Cache des 64 dernières.
- `HaloLayer({required Widget child})` et `SliverHaloLayer({required Widget sliver})` : peignent le halo **avant** leur enfant.
- `PosterHalo({required ImageProvider? poster, required bool active, required Widget child})` : s'annonce à la couche la plus proche ; sans couche ou sans image, ne fait rien.
- `FocusRing(halo: ImageProvider?)` et `FocusButton(halo: ImageProvider?)`, transmis à `PosterHalo` quand `posterMotion` est vrai.
- Jetons `AppHalo` : `outset = 14`, `sigma = 24`, `reach = outset + 3 * sigma` (86), `saturation = 1.5`, `gain = 1.15`, `dominantShare = .38`, `opacity = .95`, `fadeIn = 220 ms`, `bakeWidth = 48`.
- `AppSpacing.gridGap` passe de 12 à 24.

**L'image du halo.** L'affiche est décodée à 48 px de large, posée dans une toile qui contient aussi `reach` de vide de chaque côté, à la même échelle. On y passe la saturation, le gain, la dominante à 38 %, puis le flou. Le bord de la toile est donc transparent : étirée, elle ne peut pas avoir d'arête. La dominante est la moyenne des pixels pondérée par leur saturation.

**La couche.** Un `RenderProxyBox` (et un `RenderProxySliver`) garde la tuile active. Au moment de peindre, il calcule son rectangle par `getTransformTo`, le coupe à la largeur de la rangée, puis étire l'image dessus. Il entoure la rangée **avec son titre**, à l'extérieur du défilement horizontal, et peint avant eux : le titre et les affiches restent devant, et aucun défilement ne coupe la lumière. Il se repeint quand la rangée défile. La marge `PosterLiftRoom` ne change donc pas.

- [ ] **Étape 1 : tests qui échouent.** L'affiche de test est une image rouge unie ; la rangée est un `HaloLayer` autour d'un défilement horizontal de tuiles de 154 × 231.

```dart
testWidgets('le halo dépasse la rangée et s’éteint sans marche', (t) async {
  for (final tile in [first, middle, last]) {
    await hover(t, tile);
    final column = await pixelsAbove(t, tile, AppHalo.reach + 10);
    expect(column.last, AppColors.background);
    expect(maxStep(column), lessThanOrEqualTo(6)); // sur 255, entre deux pixels
  }
});
testWidgets('une tuile à moitié sortie n’éclaire que depuis sa partie visible', ...);
testWidgets('l’image d’une tuile quittée, arrivée en retard, ne s’allume pas', ...);
testWidgets('affiche illisible : ni halo ni erreur', ...);
testWidgets('le halo passe derrière la tuile voisine et le titre', ...);
testWidgets('animations réduites : allumé sans fondu', ...);
test('le bord de l’image du halo est transparent', ...);
```

- [ ] **Étape 2 :** lancer — échec attendu.
- [ ] **Étape 3 : `halo_image.dart`.** `ResizeImage`, `PictureRecorder`, `Picture.toImage`. Une demande en cours est partagée. Une image sortie du cache est libérée seulement si la couche ne l'affiche plus.
- [ ] **Étape 4 : `poster_halo.dart`**, selon la description ci-dessus. La couche ignore une image dont la tuile n'est plus active.
- [ ] **Étape 5 : focus d'une affiche.** Dans `FocusRing` et `FocusButton`, au focus avec `posterMotion` : ombre blanche extérieure (`BlurStyle.outer`, flou 16, opacité .65). Au survol seul : ni contour ni ombre, `posterHoverBorder` disparaît.
- [ ] **Étape 6 : brancher.**
  - Couche autour de la rangée avec son titre : `poster_scroll_row.dart`, `continue_watching_section.dart`, `genre_browse_section.dart`, `seerr_poster_row.dart` (la rangée Seerr de l'accueil passe déjà par `poster_scroll_row.dart`) ; version sliver : `recommendation_tile.dart` (les deux grilles), `single_row_section.dart`, `library_views.dart`, `seerr_search_screen.dart`, `arr_library_grid.dart`.
  - Image donnée par : `recommendation_tile.dart` (`previewImage`), `single_row_section.dart`, `continue_watching_section.dart`, `seerr_poster_card.dart`, `seerr_discovery_section.dart`, `poster_image.dart`, `genre_browse_section.dart`, et `PosterHalo` directement dans `arr_library_grid.dart`.
  - Pas de halo : `history_section.dart` et `wrapped_export_panel.dart` (tickets et Wrapped inchangés).
- [ ] **Étape 7 :** ajouter à `poster_halo_test.dart` le test sans marche pour chaque sorte de rangée : défilante, grille, paysage, bibliothèque.
- [ ] **Étape 8 :** `flutter analyze`, `flutter test test/widgets test/arr test/seerr` ; vérifier qu'aucune grille ne perd de colonne à 1400 et 1900 px.
- [ ] **Étape 9 : commit** `feat(ui): the hovered poster casts its own colours`.

---

### Tâche 5 : la navigation

**Fichiers :** créer `lib/widgets/navigation_scaffold/components/scroll_glass.dart` ; modifier `catalog_navigation_bar.dart`, `glass_tabs.dart`, `side_navigation_bar.dart`, `profile_bubble.dart`, `scroll_pinned_back_button.dart`, `app_theme.dart` (`AppNavigation`, `AppTopNavigation`) ; tester `test/widgets/catalog_navigation_test.dart`, `side_navigation_style_test.dart`.

**Consomme :** `glassFilter(amount:)`, `litFilter()`, `PillFace`.

**Produit :**
- `ScrollGlass({required bool visible, required BorderRadius borderRadius, required Widget child})` : verre sans voile ni ombre, dont `amount` va de 0 à 1 en 240 ms. À 0, le `BackdropFilter` est désactivé. Jamais d'`Opacity` autour d'un `BackdropFilter` : Flutter n'y voit plus le fond.
- `LitPill({required BorderRadius borderRadius})` : `litFilter()` et `litVeil`.
- Jeton `AppNavigation.scrollThreshold = 50`, partagé avec `ScrollPinnedBackButton`.

- [ ] **Étape 1 : tests qui échouent.**

```dart
testWidgets('en haut de page, la barre n’a pas de verre', ...);          // BackdropFilter.enabled == false
testWidgets('après 50 px, un seul verre porte onglets et recherche', ...);
testWidgets('le défilement horizontal d’une rangée ne change rien', ...);
testWidgets('retour sur une page restée défilée : verre immédiat', ...);
testWidgets('recherche ouverte en haut de page : verre présent', ...);
testWidgets('barre latérale repliée sans fond, dépliée sur le verre', ...);
testWidgets('libellés lisibles sur un bandeau blanc, en haut de page', ...); // contraste ≥ 4,5
```

- [ ] **Étape 2 :** lancer — échec attendu.
- [ ] **Étape 3 : `ScrollGlass` et `LitPill`.**
- [ ] **Étape 4 : barre du haut.** `CatalogNavigationBar` devient un `ConsumerStatefulWidget`. Elle écoute `ScrollNotification` et `ScrollMetricsNotification` de la page (profondeur 0, axe vertical) et retient l'état par route et par portée du catalogue. Verre visible si la page est défilée ou la recherche ouverte.
- [ ] **Étape 5 : pastille active.** `GlassTabs(lit: true)` pour la barre du haut : `LitPill` qui glisse. Les autres onglets (saisons) gardent `PillFace`, sans `FrostedSurface` autour.
- [ ] **Étape 6 : barre latérale.** Le verre suit `expansion` : 0 repliée, 1 dépliée. Élément actif : `LitPill`. Ni ombre ni liseré.
- [ ] **Étape 7 : lisibilité au repos.** Sous la navigation, au-dessus de la page : un voile noir en haut (.75 → 0 sur 160 px) et un voile à gauche (.6 → 0 sur 120 px), qui disparaissent quand la page est défilée. Tous deux finissent à zéro, donc sans arête.
- [ ] **Étape 8 : bulle du profil et bouton retour** : `ScrollGlass`. Sur une fiche (`frostedAtRest`), le bouton retour garde son verre au repos.
- [ ] **Étape 9 :** `flutter analyze`, `flutter test test/widgets test/profiles` ; relire les images changées.
- [ ] **Étape 10 : commit** `feat(nav): quiet navigation, glass only once scrolled`.

---

### Tâche 6 : vérification et règles

- [ ] **Étape 1 : nettoyage.** Retirer de `AppMaterial` et de `glass_button.dart` ce que plus rien n'utilise (`PrimaryMount`, points de brillance hors de l'ancien verre). `MaterialLight` reste, privé à l'ancien verre du lecteur.
- [ ] **Étape 2 : toute la suite**, en trois groupes lancés ensemble : `test/widgets test/theme test/screens` ; `test/profiles test/settings test/seerr test/arr test/stats` ; le reste. Tout doit réussir.
- [ ] **Étape 3 : construire** la version du dock (`flutter build linux --release --no-pub`). Prévenir l'utilisateur avant de remplacer une version ouverte.
- [ ] **Étape 4 : à l'écran**, sur Linux : accueil, Films, Découvrir, bibliothèque, fiche, réglages, lecteur. Pour chacun : flèches seules, survol, défilement. Chercher une couleur coupée net, un contour oublié, un texte peu lisible sur image claire.
- [ ] **Étape 5 : mesurer** avec la sonde de la tâche 1 (remise puis retirée). Même seuil : moins de 2 ms de plus au p90.
- [ ] **Étape 6 : `CLAUDE.md`.** Réécrire les règles de matériau, des boutons de verre, de la barre du haut et de la barre latérale ; ajouter verre unique, halo et « aucune coupure de couleur ». Les règles des lots suivants ne bougent pas.
- [ ] **Étape 7 : commit** `docs: material rules for 1.0`, puis validation de l'utilisateur à l'écran avant le lot 2.
