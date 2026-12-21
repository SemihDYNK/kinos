import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:kinos/widgets/shared/glass_tabs.dart';

import 'wrapped_audio.dart' show wrappedActOf;
import 'wrapped_export.dart';
import 'wrapped_slides.dart';

/// Les actes des stories, pour les choix « Acte I » à « Acte IV ».
const _storyActs = {
  'story-2-le-temps': 0,
  'story-4-mes-realisateurs': 1,
  'story-5-mes-acteurs': 1,
  'story-7-mes-series': 2,
  'story-3-film-de-l-annee': 3,
  'story-6-ame-soeur': 3,
  'story-8-mon-profil': 3,
};

enum _Preset { recap, stories, act1, act2, act3, act4, all, custom }

/// La fenêtre d'export : elle s'ouvre au dernier clic du récap, ou avec E.
/// Le format en gélule, des choix prédéfinis, les vraies pages en
/// vignettes à cocher, l'aperçu en grand, puis les PNG dans le dossier
/// d'images. Tout se règle au clavier ; Échap ramène au récap.
class WrappedExportPanel extends ConsumerStatefulWidget {
  const WrappedExportPanel(
      {required this.inputs,
      required this.slides,
      required this.onClose,
      super.key});
  final WrappedInputs inputs;
  final List<WrappedSlide> slides;
  final VoidCallback onClose;

  @override
  ConsumerState<WrappedExportPanel> createState() => _WrappedExportPanelState();
}

class _WrappedExportPanelState extends ConsumerState<WrappedExportPanel>
    with SingleTickerProviderStateMixin {
  /// L'entrée de la fenêtre : elle se pose (léger agrandissement, fondu),
  /// puis ses vignettes arrivent en cascade.
  late final _enter =
      AnimationController(vsync: this, duration: AppWrapped.exportEnter);

  late final List<WrappedPage> _stories = wrappedStoryPages(widget.inputs);
  late final List<WrappedPage> _screens = wrappedExportPages(
      widget.inputs, widget.slides,
      stories: false, screens: true);

  /// La sélection, dans les deux formats (par nom de fichier).
  final _chosen = <String>{};
  bool _storyFormat = true;
  _Preset _preset = _Preset.stories;
  bool _name = false;
  (int, int)? _progress;
  Directory? _done;
  String? _error;

  /// La vignette qui a le focus (A l'agrandit).
  WrappedPage? _focused;

  @override
  void initState() {
    super.initState();
    _apply(_Preset.stories);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (AppMotion.enabled(context)) {
        _enter.forward();
      } else {
        _enter.value = 1;
      }
    });
  }

  @override
  void dispose() {
    _enter.dispose();
    _storyScroll.dispose();
    _screenScroll.dispose();
    for (final node in _thumbNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  String _slideId(WrappedPage page) => widget.slides[_screens.indexOf(page)].id;

  void _apply(_Preset preset) {
    _chosen.clear();
    final act = switch (preset) {
      _Preset.act1 => 0,
      _Preset.act2 => 1,
      _Preset.act3 => 2,
      _Preset.act4 => 3,
      _ => null,
    };
    for (final page in _stories) {
      if (preset == _Preset.stories ||
          preset == _Preset.all ||
          (preset == _Preset.recap && page.file == _stories.first.file) ||
          (act != null && _storyActs[page.file] == act)) {
        _chosen.add(page.file);
      }
    }
    for (final page in _screens) {
      if (preset == _Preset.all ||
          (act != null && wrappedActOf(_slideId(page)) == act)) {
        _chosen.add(page.file);
      }
    }
    _preset = preset;
    // Un acte sans story s'affiche du côté des diapos.
    if (act != null && !_stories.any((p) => _chosen.contains(p.file))) {
      _storyFormat = false;
    }
  }

  void _toggle(WrappedPage page) => setState(() {
        _chosen.contains(page.file)
            ? _chosen.remove(page.file)
            : _chosen.add(page.file);
        _preset = _Preset.custom;
      });

  List<WrappedPage> get _selected => [
        for (final p in [..._stories, ..._screens])
          if (_chosen.contains(p.file)) p
      ];

  Future<void> _export() async {
    final named =
        widget.inputs.withName(_name ? ref.read(profileUserProvider)?.name : null);
    // Le nom s'imprime sur les stories : elles sont refaites avec lui.
    final stories = {for (final p in wrappedStoryPages(named)) p.file: p};
    final pages = [
      for (final p in _selected) p.story ? stories[p.file] ?? p : p
    ];
    if (pages.isEmpty) return;
    setState(() {
      _progress = (0, pages.length);
      _done = null;
      _error = null;
    });
    try {
      final dir = await wrappedExportDirectory(widget.inputs.data.year);
      if (!mounted) return;
      await exportWrapped(context, dir: dir, pages: pages, warm: [
        for (final a in widget.inputs.art.values)
          if (a.poster case final poster?) poster.imageProvider,
      ], onProgress: (done, total) {
        if (mounted) setState(() => _progress = (done, total));
      });
      if (mounted) setState(() => _done = dir);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  /// Les vignettes, pour agrandir l'aperçu depuis la sienne.
  final _thumbKeys = <String, GlobalKey>{};

  /// Le focus de chaque vignette, et le défilement des deux formats : les
  /// flèches et les boutons parcourent les vignettes.
  final _thumbNodes = <String, FocusNode>{};
  final _storyScroll = ScrollController();
  final _screenScroll = ScrollController();

  ScrollController get _scroll => _storyFormat ? _storyScroll : _screenScroll;

  /// Fait défiler d'une page vers l'avant ([forward]) ou l'arrière.
  void _page(bool forward) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final target =
        (position.pixels + (forward ? 1 : -1) * position.viewportDimension * .8)
            .clamp(position.minScrollExtent, position.maxScrollExtent);
    if (AppMotion.enabled(context)) {
      _scroll.animateTo(target,
          duration: AppDurations.hover * 2, curve: Curves.easeOutCubic);
    } else {
      _scroll.jumpTo(target);
    }
  }

  /// Passe le focus à la vignette [step] places plus loin, en la faisant
  /// défiler à l'écran si besoin.
  void _step(int step) {
    final pages = _storyFormat ? _stories : _screens;
    if (pages.isEmpty) return;
    final at = _focused == null ? -1 : pages.indexOf(_focused!);
    final next = (at + step).clamp(0, pages.length - 1);
    void reveal([bool retry = true]) {
      final node = _thumbNodes[pages[next].file];
      final context = node?.context;
      if (node == null || context == null) {
        // Pas encore construite : on fait défiler, puis on réessaie.
        if (!retry) return;
        _page(step > 0);
        WidgetsBinding.instance.addPostFrameCallback((_) => reveal(false));
        return;
      }
      node.requestFocus();
      Scrollable.ensureVisible(context,
          alignment: .5,
          duration: AppMotion.enabled(this.context)
              ? AppDurations.hover * 2
              : Duration.zero);
    }

    reveal();
  }

  Future<void> _preview(WrappedPage page) async {
    final motion = AppMotion.enabled(context);
    final box =
        _thumbKeys[page.file]?.currentContext?.findRenderObject() as RenderBox?;
    final origin = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    // Une fenêtre flottante, pas une page : le Wrapped reste affiché
    // derrière, juste assombri.
    final toggle = await Navigator.of(context).push<bool>(RawDialogRoute(
      barrierDismissible: true,
      barrierLabel: 'Fermer l\'aperçu',
      barrierColor:
          AppColors.scrim.withValues(alpha: AppWrapped.exportPreviewVeil),
      transitionDuration: motion ? AppWrapped.exportPreview : Duration.zero,
      transitionBuilder: (context, animation, secondary, child) => child,
      pageBuilder: (context, animation, _) =>
          _Preview(page: page, animation: animation, origin: origin),
    ));
    if (toggle == true) _toggle(page);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final busy = _progress != null;
    final count = _chosen.length;
    final storyCount = _stories.where((p) => _chosen.contains(p.file)).length;
    final screenCount = _screens.where((p) => _chosen.contains(p.file)).length;
    final pages = _storyFormat ? _stories : _screens;
    Widget preset(String label, _Preset value) => Padding(
          padding: const EdgeInsets.only(right: AppSpacing.xs),
          child: ChoiceChip(
            label: Text(label),
            selected: _preset == value,
            onSelected: busy ? null : (_) => setState(() => _apply(value)),
          ),
        );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyA): () {
          if (_focused case final page?) _preview(page);
        },
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _step(1),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _step(-1),
        const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
            _step(_storyFormat ? 1 : 5),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
            _step(_storyFormat ? -1 : -5),
      },
      child: ColoredBox(
        color: AppColors.scrim.withValues(alpha: .6),
        child: Center(
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: AppWrapped.exportPanelWidth),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: AnimatedBuilder(
                animation: _enter,
                child: FrostedSurface(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: FocusTraversalGroup(
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Expanded(
                                child: Text('Exporter votre Wrapped',
                                    style: AppTypography.heroEditorial.copyWith(
                                        fontSize: AppWrapped.exportTitle)),
                              ),
                              TextButton(
                                  onPressed: widget.onClose,
                                  child:
                                      const Text('Revenir au récap (Échap)')),
                            ]),
                            const SizedBox(height: AppSpacing.md),
                            GlassTabs(
                              activeIndex: _storyFormat ? 0 : 1,
                              children: [
                                GlassTab(
                                    label:
                                        'Stories 9:16 · $storyCount/${_stories.length}',
                                    active: _storyFormat,
                                    onTap: () =>
                                        setState(() => _storyFormat = true)),
                                GlassTab(
                                    label:
                                        'Diapos 16:9 · $screenCount/${_screens.length}',
                                    active: !_storyFormat,
                                    onTap: () =>
                                        setState(() => _storyFormat = false)),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Wrap(runSpacing: AppSpacing.xs, children: [
                              preset('Le récap seul', _Preset.recap),
                              preset('Les ${_stories.length} stories',
                                  _Preset.stories),
                              preset('Acte I', _Preset.act1),
                              preset('Acte II', _Preset.act2),
                              preset('Acte III', _Preset.act3),
                              preset('Acte IV', _Preset.act4),
                              preset('Tout', _Preset.all),
                              if (_preset == _Preset.custom)
                                const Chip(label: Text('Personnalisé')),
                            ]),
                            const SizedBox(height: AppSpacing.md),
                            SizedBox(
                              height: AppWrapped.exportThumbsHeight,
                              child: Row(children: [
                                _ScrollButton(
                                    icon: _storyFormat
                                        ? Icons.chevron_left_rounded
                                        : Icons.keyboard_arrow_up_rounded,
                                    tooltip: 'Précédentes',
                                    onPressed: () => _page(false)),
                                const SizedBox(width: AppSpacing.xs),
                                Expanded(
                                  // Les stories se parcourent aux boutons ;
                                  // seule la grille des diapos garde sa
                                  // barre.
                                  child: ScrollConfiguration(
                                    behavior: ScrollConfiguration.of(context)
                                        .copyWith(scrollbars: false),
                                    child: Scrollbar(
                                      controller: _scroll,
                                      thumbVisibility: !_storyFormat,
                                      notificationPredicate: (n) =>
                                          !_storyFormat && n.depth == 0,
                                      child: _storyFormat
                                          ? ListView.separated(
                                              controller: _storyScroll,
                                              scrollDirection: Axis.horizontal,
                                              padding: const EdgeInsets.all(
                                                  AppSpacing.xs),
                                              itemCount: pages.length,
                                              separatorBuilder: (_, __) =>
                                                  const SizedBox(
                                                      width: AppSpacing.md),
                                              itemBuilder: (context, i) =>
                                                  _cascade(i,
                                                      _thumb(pages[i], i == 0)),
                                            )
                                          : GridView.builder(
                                              controller: _screenScroll,
                                              padding:
                                                  const EdgeInsets.fromLTRB(
                                                      AppSpacing.xs,
                                                      AppSpacing.xs,
                                                      AppSpacing.md,
                                                      AppSpacing.xs),
                                              gridDelegate:
                                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                                      crossAxisCount: 5,
                                                      mainAxisSpacing:
                                                          AppSpacing.md,
                                                      crossAxisSpacing:
                                                          AppSpacing.md,
                                                      childAspectRatio:
                                                          16 / 11),
                                              itemCount: pages.length,
                                              itemBuilder: (context, i) =>
                                                  _cascade(i,
                                                      _thumb(pages[i], i == 0)),
                                            ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                _ScrollButton(
                                    icon: _storyFormat
                                        ? Icons.chevron_right_rounded
                                        : Icons.keyboard_arrow_down_rounded,
                                    tooltip: 'Suivantes',
                                    onPressed: () => _page(true)),
                              ]),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                                _storyFormat
                                    ? 'Entrée ou clic : cocher · A : agrandir · ← → : parcourir'
                                    : 'Entrée ou clic : cocher · A : agrandir · ← → ↑ ↓ : parcourir',
                                style: AppTypography.meta
                                    .copyWith(color: AppColors.textSecondary)),
                            const Divider(height: AppSpacing.xl),
                            Row(children: [
                              Switch(
                                  value: _name,
                                  onChanged: busy
                                      ? null
                                      : (v) => setState(() => _name = v)),
                              const SizedBox(width: AppSpacing.xs),
                              Text('Afficher mon nom', style: text.bodyMedium),
                              const Spacer(),
                              if (_progress case (final done, final total))
                                Text(
                                    'Image ${done + 1 > total ? total : done + 1} sur $total…',
                                    style: text.bodyMedium)
                              else if (_done case final dir?)
                                Flexible(
                                  child: Text('Enregistré dans ${dir.path}',
                                      overflow: TextOverflow.ellipsis,
                                      style: text.bodyMedium?.copyWith(
                                          color: AppColors.textSecondary)),
                                )
                              else if (_error case final error?)
                                Flexible(
                                  child: Text('L\'export a échoué : $error',
                                      overflow: TextOverflow.ellipsis,
                                      style: text.bodyMedium),
                                ),
                              const SizedBox(width: AppSpacing.md),
                              if (_done case final dir?) ...[
                                OutlinedButton(
                                    onPressed: () => openWrappedDirectory(dir),
                                    child: const Text('Ouvrir le dossier')),
                                const SizedBox(width: AppSpacing.xs),
                              ],
                              FilledButton(
                                  onPressed:
                                      busy || count == 0 ? null : _export,
                                  child: Text(count == 0
                                      ? 'Rien à exporter'
                                      : 'Exporter ($count ${count > 1 ? 'images' : 'image'})')),
                            ]),
                            if (_progress case (final done, final total))
                              Padding(
                                padding:
                                    const EdgeInsets.only(top: AppSpacing.xs),
                                child: LinearProgressIndicator(
                                    value: total == 0 ? null : done / total),
                              ),
                          ]),
                    ),
                  ),
                ),
                builder: (context, child) {
                  final t = AppMotion.enterCurve
                      .transform((_enter.value / .5).clamp(0.0, 1.0));
                  return Opacity(
                    opacity: t,
                    child: Transform.scale(
                        scale: AppMotion.menuInScale +
                            (1 - AppMotion.menuInScale) * t,
                        child: child),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Une vignette qui entre après la fenêtre, un peu après la
  /// précédente.
  Widget _cascade(int index, Widget child) => AnimatedBuilder(
        animation: _enter,
        child: child,
        builder: (context, child) {
          final start = (.35 + index * .05).clamp(0.0, .8);
          final t = AppWrappedCanvas.riseCurve.transform(
              ((_enter.value - start) / (1 - start)).clamp(0.0, 1.0));
          return Opacity(
            opacity: t,
            child: Transform.translate(
                offset: Offset(0, AppWrappedCanvas.riseDistance * (1 - t)),
                child: child),
          );
        },
      );

  Widget _thumb(WrappedPage page, bool first) {
    final on = _chosen.contains(page.file);
    final size = WrappedFormat.of(page).size;
    final label =
        page.story ? _storyLabel(page.file) : _slideLabel(_slideId(page));
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) {
        if (focused) _focused = page;
      },
      child: Semantics(
        checked: on,
        label: label,
        child: FocusRing(
          autofocus: first,
          focusNode: _thumbNodes.putIfAbsent(page.file, FocusNode.new),
          // Au survol ou au focus, la vignette se soulève comme une
          // affiche.
          posterMotion: true,
          borderRadius: AppRadii.controlBorder,
          onActivate: () => _toggle(page),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AspectRatio(
                  aspectRatio: size.aspectRatio,
                  child: AnimatedOpacity(
                    opacity: on ? 1 : .38,
                    duration: AppMotion.enabled(context)
                        ? AppDurations.hover
                        : Duration.zero,
                    child: Stack(fit: StackFit.expand, children: [
                      KeyedSubtree(
                        key: _thumbKeys.putIfAbsent(page.file, GlobalKey.new),
                        child: ClipRRect(
                          borderRadius: AppRadii.controlBorder,
                          child: FittedBox(
                            child: SizedBox.fromSize(
                                size: size,
                                child:
                                    IgnorePointer(child: wrappedStill(page))),
                          ),
                        ),
                      ),
                      Positioned(
                        top: AppSpacing.xs,
                        right: AppSpacing.xs,
                        child: _Tick(on: on),
                      ),
                      Positioned(
                        right: AppSpacing.xs,
                        bottom: AppSpacing.xs,
                        child: IconButton.filledTonal(
                          tooltip: 'Agrandir (A)',
                          iconSize: AppSpacing.md,
                          onPressed: () => _preview(page),
                          icon: const Icon(Icons.open_in_full_rounded),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.meta.copyWith(
                      color: on
                          ? AppColors.textPrimary
                          : AppColors.textSecondary)),
            ],
          ),
        ),
      ),
    );
  }
}

String _storyLabel(String file) => switch (file) {
      'story-1-recap' => 'Récap',
      'story-2-le-temps' => 'Le temps',
      'story-3-film-de-l-annee' => 'Film de l\'année',
      'story-4-mes-realisateurs' => 'Mes réalisateurs',
      'story-5-mes-acteurs' => 'Mes acteurs',
      'story-6-ame-soeur' => 'Âme sœur',
      'story-7-mes-series' => 'Mes séries',
      'story-8-mon-profil' => 'Mon profil',
      _ => file,
    };

String _slideLabel(String id) => switch (id) {
      'opening' => 'Ouverture',
      'act1' => 'Acte I',
      'time' => 'Le temps',
      'ratings' => 'Les notes',
      'when' => 'Vos heures',
      'rhythm' => 'Le rythme',
      'versus' => 'Face à l\'an dernier',
      'act2' => 'Acte II',
      'genre' => 'Les genres',
      'directors' => 'Vos réalisateurs',
      'actors' => 'Vos acteurs',
      'friends' => 'Vos amis',
      'public-loves' || 'you-love' => 'À contre-courant',
      'agreement' => 'Vous et le public',
      'voyage' => 'Le voyage',
      'world' => 'Le tour du monde',
      'elsewhere' => 'Hors de chez vous',
      'records' => 'Records',
      'act3' => 'Acte III',
      'series' => 'Vos séries',
      'marathon' => 'Marathon',
      'pace' => 'Saison express',
      'threads' => 'Le fil',
      'anime' => 'Anime',
      'channel' => 'La chaîne',
      'series-of-year' => 'Série de l\'année',
      'act4' => 'Acte IV',
      'profile' => 'Profil',
      'soulmate' => 'Âme sœur',
      'next-year' => 'L\'an prochain',
      'film-of-year' => 'Film de l\'année',
      'ever' => 'Depuis toujours',
      'recap' => 'Récap',
      _ => id,
    };

/// La pastille cochée d'une vignette.
class _Tick extends StatelessWidget {
  const _Tick({required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration:
            AppMotion.enabled(context) ? AppDurations.hover : Duration.zero,
        width: AppSpacing.lg,
        height: AppSpacing.lg,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: on
              ? AppColors.textPrimary
              : AppColors.scrim.withValues(alpha: .5),
          border: on
              ? null
              : Border.all(
                  color: AppColors.textPrimary.withValues(alpha: .6), width: 2),
        ),
        child: on
            ? const Icon(Icons.check_rounded,
                size: AppSpacing.md, color: AppColors.background)
            : null,
      );
}

/// Une page en grand : Entrée la coche ou la décoche, Échap, A ou un clic
/// referme.
class _Preview extends StatelessWidget {
  const _Preview({required this.page, required this.animation, this.origin});
  final WrappedPage page;
  final Animation<double> animation;

  /// La vignette d'où l'aperçu s'agrandit.
  final Rect? origin;

  @override
  Widget build(BuildContext context) {
    final size = WrappedFormat.of(page).size;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter): () =>
            Navigator.of(context).pop(true),
        const SingleActivator(LogicalKeyboardKey.keyA): () =>
            Navigator.of(context).pop(false),
      },
      child: Focus(
        autofocus: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(context).pop(false),
          child: LayoutBuilder(builder: (context, box) {
            // L'aperçu tient dans une part de l'écran, sans le remplir.
            final room = Size(box.maxWidth * AppWrapped.exportPreviewHeight,
                box.maxHeight * AppWrapped.exportPreviewHeight);
            final scale =
                (room.width / size.width) < (room.height / size.height)
                    ? room.width / size.width
                    : room.height / size.height;
            final target = Rect.fromCenter(
                center: box.biggest.center(Offset.zero),
                width: size.width * scale,
                height: size.height * scale);
            final start = origin ??
                Rect.fromCenter(
                    center: target.center,
                    width: target.width * .9,
                    height: target.height * .9);
            return AnimatedBuilder(
              animation: animation,
              builder: (context, child) {
                final t = AppWrappedCanvas.riseCurve.transform(animation.value);
                return Stack(children: [
                  Positioned.fromRect(
                    rect: Rect.lerp(start, target, t)!,
                    child:
                        Opacity(opacity: origin == null ? t : 1, child: child),
                  ),
                ]);
              },
              child: ClipRRect(
                borderRadius: AppRadii.controlBorder,
                child: FittedBox(
                  child:
                      SizedBox.fromSize(size: size, child: wrappedStill(page)),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

/// Un bouton rond pour faire défiler les vignettes.
class _ScrollButton extends StatelessWidget {
  const _ScrollButton(
      {required this.icon, required this.tooltip, required this.onPressed});
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
      tooltip: tooltip, onPressed: onPressed, icon: Icon(icon));
}
