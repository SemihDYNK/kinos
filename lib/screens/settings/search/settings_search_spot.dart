import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/screens/settings/settings_scaffold.dart';
import 'package:kinos/theme/app_theme.dart';

/// Le réglage choisi dans la recherche : sa page et son libellé.
class SettingsSearchTarget {
  const SettingsSearchTarget({required this.page, required this.label});
  final String page;
  final String label;
}

/// Le réglage à montrer ; remis à vide une fois signalé.
final settingsSearchTargetProvider =
    StateProvider<SettingsSearchTarget?>((ref) => null);

/// Le texte d'un libellé de réglage, même entouré d'une pastille.
String settingsLabelText(Widget? label) => switch (label) {
      Text(:final data) => data ?? '',
      Flex(:final children) =>
        children.map(settingsLabelText).where((t) => t.isNotEmpty).join(' '),
      Flexible(:final child) => settingsLabelText(child),
      _ => '',
    };

/// Une ligne de réglage que la recherche sait retrouver : elle vient dans la
/// vue, prend le focus et s'éclaire un instant.
/// Hors d'une page de réglages (tutoriel, fenêtres), rien ne change.
class SettingsSearchSpot extends StatelessWidget {
  const SettingsSearchSpot(
      {required this.label, required this.child, super.key});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final page = context.findAncestorWidgetOfExactType<SettingsScaffold>();
    return page == null || label.isEmpty
        ? child
        : _Spot(page: page.label, label: label, child: child);
  }
}

class _Spot extends ConsumerStatefulWidget {
  const _Spot({required this.page, required this.label, required this.child});
  final String page;
  final String label;
  final Widget child;

  @override
  ConsumerState<_Spot> createState() => _SpotState();
}

class _SpotState extends ConsumerState<_Spot> {
  final _node = FocusNode(canRequestFocus: false, skipTraversal: true);
  SettingsSearchTarget? _shown;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _node.dispose();
    super.dispose();
  }

  bool _matches(SettingsSearchTarget? target) =>
      target != null &&
      target.label == widget.label &&
      target.page == widget.page;

  void _show(SettingsSearchTarget target) {
    _shown = target;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _node.traversalDescendants.firstOrNull?.requestFocus();
      Scrollable.ensureVisible(context,
          alignment: .3,
          duration: AppMotion.enabled(context)
              ? AppDurations.pillSlide
              : Duration.zero,
          curve: AppMotion.easeOut);
      _timer?.cancel();
      _timer = Timer(AppDurations.settingsSpot, () {
        if (!mounted) return;
        final current = ref.read(settingsSearchTargetProvider.notifier);
        if (identical(current.state, target)) current.state = null;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final target = ref.watch(settingsSearchTargetProvider);
    final lit = _matches(target);
    if (lit && !identical(_shown, target)) _show(target!);
    return Focus(
      focusNode: _node,
      child: AnimatedContainer(
        duration:
            AppMotion.enabled(context) ? AppDurations.selection : Duration.zero,
        curve: AppMotion.easeOut,
        decoration: BoxDecoration(
          color: lit
              ? AppColors.surfaceHigh
              : AppColors.surfaceHigh.withValues(alpha: 0),
          borderRadius: AppRadii.controlBorder,
        ),
        child: widget.child,
      ),
    );
  }
}
