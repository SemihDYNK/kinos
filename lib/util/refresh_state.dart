import 'package:flutter/material.dart';

class RefreshState extends InheritedWidget {
  final GlobalKey<RefreshIndicatorState> refreshKey;
  final bool refreshAble;

  /// Remplace l'actualisation complète après une action (vu, favori, fin de
  /// lecture) : la page n'y relit que ce qui a pu changer.
  final Future<void> Function()? onAction;

  const RefreshState({
    super.key,
    required this.refreshKey,
    this.refreshAble = true,
    this.onAction,
    required super.child,
  });

  Future<void> refresh() async {
    if (!refreshAble) return;
    if (onAction case final onAction?) return await onAction();
    return await refreshKey.currentState?.show();
  }

  static RefreshState? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<RefreshState>();
  }

  static RefreshState of(BuildContext context) {
    final RefreshState? result = maybeOf(context);
    return result!;
  }

  @override
  bool updateShouldNotify(RefreshState oldWidget) {
    return refreshKey != oldWidget.refreshKey;
  }
}

extension RefreshContextExtension on BuildContext {
  Future<void> refreshData() async {
    //Small delay to fix server not updating response based on successful query
    await Future.delayed(const Duration(milliseconds: 250));
    if (mounted) {
      await RefreshState.maybeOf(this)?.refresh();
    }
  }
}
