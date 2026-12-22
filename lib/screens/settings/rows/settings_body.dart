import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/screens/settings/rows/settings_page.dart';
import 'package:kinos/screens/settings/rows/settings_target.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';

/// Vrai quand la liste des pages tient à côté de la page.
bool settingsSplit(BuildContext context) =>
    MediaQuery.sizeOf(context).width -
        AdaptiveLayout.of(context).sideBarWidth >=
    AppManagementLayout.settingsSplitWidth;

/// Une page de réglages : son titre, puis ses sections sur deux
/// colonnes si la place le permet. Tout est construit d'avance : les flèches
/// et la recherche atteignent chaque ligne.
class SettingsBody extends ConsumerWidget {
  const SettingsBody(this.page, {super.key});
  final SettingsPage page;

  /// Coupe la liste là où les deux colonnes sont les plus proches ; l'ordre
  /// de lecture ne change pas.
  static int _split(List<SettingsSection> sections) {
    double weight(SettingsSection section) =>
        1.3 +
        section.rows.fold(
            0,
            (sum, row) =>
                sum +
                (row.isBlock ? 4.5 : ((row.hint ?? '').isEmpty ? 1 : 1.25)));
    final total = sections.fold(0.0, (sum, s) => sum + weight(s));
    var best = sections.length;
    var tallest = double.infinity;
    var left = 0.0;
    for (var i = 0; i < sections.length; i++) {
      left += weight(sections[i]);
      final height = left > total - left ? left : total - left;
      if (height < tallest) {
        tallest = height;
        best = i + 1;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = page.sections(context, ref);
    final lead = all.where((s) => s.wide).toList();
    final sections = all.where((s) => !s.wide).toList();
    final wide = settingsSplit(context);
    final column = [for (final s in sections) _Section(s)];
    final cut = _split(sections);

    final Widget body;
    if (!wide) {
      body = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, children: column);
    } else if (cut >= column.length) {
      body = Align(
        alignment: AlignmentDirectional.topStart,
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(maxWidth: AppSettings.columnMaxWidth),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch, children: column),
        ),
      );
    } else {
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: column.sublist(0, cut))),
          const SizedBox(width: AppSettings.columnGap),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: column.sublist(cut))),
        ],
      );
    }

    return SettingsPageScope(
      page: page,
      child: SettingsScroll(
        title: lead.any((s) => s.replacesTitle) ? null : page.title,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [for (final section in lead) _Section(section), body],
        ),
      ),
    );
  }
}

/// Le défilement d'une page : ses marges, son titre, et le haut qui s'éteint
/// sous la barre.
class SettingsScroll extends StatefulWidget {
  const SettingsScroll({required this.child, this.title, super.key});
  final String? title;
  final Widget child;

  @override
  State<SettingsScroll> createState() => _SettingsScrollState();
}

class _SettingsScrollState extends State<SettingsScroll> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wide = settingsSplit(context);
    final bar = MediaQuery.paddingOf(context).top +
        AdaptiveLayout.of(context).topBarHeight;
    // En fenêtre étroite, le bouton des pages est posé sous la barre.
    final top = bar + (wide ? 0 : AppSettings.searchHeight + AppSpacing.md);
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [AppColors.focus.withValues(alpha: 0), AppColors.focus],
        stops: [
          ((top - AppSettings.fadeAbove) / rect.height).clamp(0, 1),
          (top / rect.height).clamp(0, 1),
        ],
      ).createShader(rect),
      child: SingleChildScrollView(
        controller: _scroll,
        padding: EdgeInsets.fromLTRB(
            wide ? AppSpacing.xl : 0,
            top + AppSpacing.lg,
            wide ? AppSettings.columnGap : AppSpacing.lg,
            AppSpacing.xxl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (wide && widget.title != null)
              Padding(
                padding: EdgeInsets.only(
                    left: AppSettings.rowPadding.left, bottom: AppSpacing.lg),
                child: Text(widget.title!, style: AppSettings.title),
              ),
            widget.child,
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.section);
  final SettingsSection section;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: AppSettings.sectionGap),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (section.title.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(
                    left: AppSettings.rowPadding.left,
                    right: AppSettings.rowPadding.right,
                    bottom: AppSpacing.xxs),
                child: Text(section.title, style: AppSettings.section),
              ),
            ...section.rows,
            if (section.note != null)
              Padding(
                padding: EdgeInsets.fromLTRB(AppSettings.rowPadding.left,
                    AppSpacing.xs, AppSettings.rowPadding.right, 0),
                child: Text(section.note!,
                    style:
                        AppSettings.hint.copyWith(color: AppSettings.softer)),
              ),
          ],
        ),
      );
}
