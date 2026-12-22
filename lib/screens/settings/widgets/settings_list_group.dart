import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';

/// Un groupe de lignes sous son titre : ni boîte, ni filets.
List<Widget> settingsListGroup(
    BuildContext context, Widget? label, List<Widget> children) {
  if (children.isEmpty) return const [];
  return [
    if (label != null) SettingsListGroupTitle(label: label),
    Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    const SizedBox(height: AppSpacing.lg),
  ];
}

class SettingsListGroupTitle extends StatelessWidget {
  final Widget? label;
  const SettingsListGroupTitle({
    required this.label,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.xs),
      child: label,
    );
  }
}

class SettingsListChild extends StatelessWidget {
  final Widget child;
  final bool isFirst;
  final bool isLast;
  const SettingsListChild(
      {required this.child,
      this.isFirst = false,
      this.isLast = false,
      super.key});

  @override
  Widget build(BuildContext context) {
    return child;
  }
}
