import 'package:flutter/material.dart';

import 'package:kinos/screens/settings/rows/settings_body.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';

/// Une page d'administration : son titre, ses groupes, et au pied ses boutons
/// s'il y a quelque chose à enregistrer.
class SettingsScaffold extends StatelessWidget {
  final String label;
  final ScrollController? scrollController;
  final double itemSpacing;
  final List<Widget> items;
  final List<Widget> bottomActions;
  const SettingsScaffold({
    required this.label,
    this.scrollController,
    this.itemSpacing = 0.0,
    required this.items,
    this.bottomActions = const [],
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final wide = settingsSplit(context);
    final bar = padding.top + AdaptiveLayout.of(context).topBarHeight;
    // En fenêtre étroite, le bouton des pages est posé sous la barre.
    final top = bar + (wide ? 0 : AppSettings.searchHeight + AppSpacing.md);
    final side = EdgeInsets.only(
        left: wide ? AppSpacing.xl : 0, right: AppSpacing.lg + padding.right);
    return Material(
      type: MaterialType.transparency,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) => LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AppColors.focus.withValues(alpha: 0),
                  AppColors.focus,
                  AppColors.focus,
                  // Au-dessus des boutons, la page s'éteint aussi.
                  AppColors.focus
                      .withValues(alpha: bottomActions.isEmpty ? 1 : 0),
                ],
                stops: [
                  ((top - AppSettings.fadeAbove) / rect.height)
                      .clamp(0, 1)
                      .toDouble(),
                  (top / rect.height).clamp(0, 1).toDouble(),
                  (1 - AppSettings.fadeAbove / rect.height)
                      .clamp(0, 1)
                      .toDouble(),
                  1,
                ],
              ).createShader(rect),
              child: CustomScrollView(
                controller: scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: side.copyWith(
                        top: top + AppSpacing.lg, bottom: AppSpacing.sm),
                    sliver: SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md),
                        child: Text(label, style: AppSettings.title),
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: side,
                    sliver: SliverList.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, __) =>
                          SizedBox(height: itemSpacing / 2),
                      itemBuilder: (context, index) => Align(
                        alignment: AlignmentDirectional.topStart,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                              maxWidth: AppSettings.columnMaxWidth),
                          child: SizedBox(
                              width: double.infinity, child: items[index]),
                        ),
                      ),
                    ),
                  ),
                  const SliverToBoxAdapter(
                      child: SizedBox(height: AppSpacing.xxl)),
                ],
              ),
            ),
          ),
          if (bottomActions.isNotEmpty)
            Padding(
              padding: side.copyWith(
                  top: AppSpacing.sm, bottom: AppSpacing.md + padding.bottom),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                      maxWidth: AppSettings.columnMaxWidth),
                  child: Row(
                    spacing: AppSpacing.xs,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: bottomActions,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
