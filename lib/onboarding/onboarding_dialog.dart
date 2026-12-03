import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/onboarding/onboarding_status.dart';
import 'package:kinos/onboarding/onboarding_steps.dart';
import 'package:kinos/onboarding/onboarding_strings.dart';
import 'package:kinos/onboarding/steps/anilist_step.dart';
import 'package:kinos/onboarding/steps/appearance_step.dart';
import 'package:kinos/onboarding/steps/arr_step.dart';
import 'package:kinos/onboarding/steps/done_step.dart';
import 'package:kinos/onboarding/steps/letterboxd_step.dart';
import 'package:kinos/onboarding/steps/onboarding_page.dart';
import 'package:kinos/onboarding/steps/playback_step.dart';
import 'package:kinos/onboarding/steps/seerr_step.dart';
import 'package:kinos/onboarding/steps/welcome_step.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';

/// Ouvre le tutoriel. `true` s'il est terminé ou quitté (à marquer vu),
/// `false` s'il a été fermé par un changement de profil.
Future<bool> showOnboardingDialog(BuildContext context) => showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const OnboardingDialog(),
    ).then((seen) => seen ?? false);

class OnboardingDialog extends ConsumerStatefulWidget {
  const OnboardingDialog({super.key});

  @override
  ConsumerState<OnboardingDialog> createState() => _OnboardingDialogState();
}

class _OnboardingDialogState extends ConsumerState<OnboardingDialog> {
  OnboardingStep _step = OnboardingStep.welcome;
  final _visited = <OnboardingStep>{};
  bool _asking = false;
  final _primary = FocusNode(debugLabel: 'onboarding-primary');

  @override
  void dispose() {
    _primary.dispose();
    super.dispose();
  }

  void _go(OnboardingStep step) {
    setState(() => _step = step);
    // « Passer » disparaît aux deux bouts : le focus revient sur le bouton
    // principal au lieu de se perdre.
    if (step == OnboardingStep.welcome || step == OnboardingStep.done) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _primary.requestFocus();
      });
    }
  }

  Future<void> _askQuit() async {
    if (_asking) return;
    _asking = true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => GlassAlertDialog(
        title: const Text(OnboardingStrings.quitTitle),
        content: const Text(OnboardingStrings.quitBody),
        actions: [
          OnboardingButton(
              label: OnboardingStrings.quitStay,
              autofocus: true,
              onPressed: () => Navigator.of(context).pop(false)),
          OnboardingButton(
              label: OnboardingStrings.quitLeave,
              primary: true,
              onPressed: () => Navigator.of(context).pop(true)),
        ],
      ),
    );
    _asking = false;
    if (leave == true && mounted) Navigator.of(context).pop(true);
  }

  /// Autre profil : la fenêtre se ferme (confirmation comprise), sans être
  /// comptée comme vue.
  void _closeForOtherProfile() {
    final route = ModalRoute.of(context);
    if (route == null) return;
    final navigator = Navigator.of(context);
    navigator.popUntil((other) => other == route);
    navigator.pop(false);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(userProvider.select((u) => (u?.id, u?.credentials.serverId)),
        (previous, next) {
      if (previous != next && mounted) _closeForOtherProfile();
    });
    final steps = onboardingSteps(
        isAdmin: ref.watch(
            userProvider.select((u) => u?.policy?.isAdministrator ?? false)));
    final index = steps.indexOf(_step).clamp(0, steps.length - 1);
    final step = steps[index];
    final first = index == 0;
    final last = index == steps.length - 1;
    final configured = ref.watch(onboardingConfiguredProvider);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _askQuit();
      },
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): _askQuit},
        child: GlassDialog(
          constraints: const BoxConstraints(
              maxWidth: AppOnboardingLayout.width,
              maxHeight: AppOnboardingLayout.height),
          child: SizedBox(
            width: AppOnboardingLayout.width,
            height: AppOnboardingLayout.height,
            child: FocusTraversalGroup(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Rail(
                    steps: steps,
                    current: step,
                    checked: {
                      for (final s in steps)
                        if (onboardingChecked(s,
                            visited: _visited, configured: configured))
                          s,
                    },
                    onGo: _go,
                    onQuit: _askQuit,
                  ),
                  const VerticalDivider(width: 1, color: AppMaterial.edge),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: AnimatedSwitcher(
                            duration: AppMotion.enabled(context)
                                ? AppDurations.fadeSizeSwap
                                : Duration.zero,
                            switchInCurve: AppMotion.swapIn,
                            switchOutCurve: AppMotion.swapOut,
                            // Chaque étape part du haut, sur toute la place.
                            layoutBuilder: (current, previous) => Stack(
                              fit: StackFit.expand,
                              children: [
                                ...previous,
                                if (current != null) current,
                              ],
                            ),
                            child: SingleChildScrollView(
                              key: ValueKey(step),
                              padding: const EdgeInsets.all(AppSpacing.xl),
                              child: SizedBox(
                                width: double.infinity,
                                child: _body(step, steps),
                              ),
                            ),
                          ),
                        ),
                        const Divider(height: 1, color: AppMaterial.edge),
                        Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              // Une clé chacun : sans elle, « Passer »
                              // reprenait le focus de « Commencer ».
                              OnboardingButton(
                                  key: const ValueKey('onboarding-back'),
                                  label: OnboardingStrings.back,
                                  onPressed: first
                                      ? null
                                      : () => _go(steps[index - 1])),
                              const SizedBox(width: AppSpacing.xs),
                              if (!first && !last) ...[
                                OnboardingButton(
                                    key: const ValueKey('onboarding-skip'),
                                    label: OnboardingStrings.skip,
                                    onPressed: () => _go(steps[index + 1])),
                                const SizedBox(width: AppSpacing.xs),
                              ],
                              OnboardingButton(
                                key: const ValueKey('onboarding-primary'),
                                focusNode: _primary,
                                label: first
                                    ? OnboardingStrings.start
                                    : last
                                        ? OnboardingStrings.finish
                                        : OnboardingStrings.next,
                                primary: true,
                                autofocus: true,
                                onPressed: () {
                                  if (last) {
                                    Navigator.of(context).pop(true);
                                    return;
                                  }
                                  _visited.add(step);
                                  _go(steps[index + 1]);
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(OnboardingStep step, List<OnboardingStep> steps) =>
      switch (step) {
        OnboardingStep.welcome => WelcomeStep(steps: steps),
        OnboardingStep.done => DoneStep(steps: steps, onGo: _go),
        OnboardingStep.appearance => const AppearanceStep(),
        OnboardingStep.playback => const PlaybackStep(),
        OnboardingStep.seerr => const SeerrStep(),
        OnboardingStep.letterboxd => const LetterboxdStep(),
        OnboardingStep.anilist => const AnilistStep(),
        OnboardingStep.arr => const ArrStep(),
      };
}

/// La liste des étapes, cliquable, et « Quitter » en dessous.
class _Rail extends StatelessWidget {
  const _Rail(
      {required this.steps,
      required this.current,
      required this.checked,
      required this.onGo,
      required this.onQuit});

  final List<OnboardingStep> steps;
  final OnboardingStep current;
  final Set<OnboardingStep> checked;
  final ValueChanged<OnboardingStep> onGo;
  final VoidCallback onQuit;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SizedBox(
      width: AppOnboardingLayout.railWidth,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Text(OnboardingStrings.rail,
                  style: text.labelLarge?.copyWith(color: onboardingSecondary)),
            ),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final step in steps)
                      _RailStep(
                          key: ValueKey('onboarding-rail-${step.name}'),
                          label: OnboardingStrings.step(step),
                          active: step == current,
                          checked: checked.contains(step),
                          onTap: () => onGo(step)),
                  ],
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: FocusRing(
                borderRadius: AppMaterial.pill,
                onActivate: onQuit,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm, vertical: AppSpacing.xxs),
                  child: Text(OnboardingStrings.quit,
                      style:
                          text.bodySmall?.copyWith(color: onboardingSecondary)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RailStep extends StatelessWidget {
  const _RailStep(
      {required this.label,
      required this.active,
      required this.checked,
      required this.onTap,
      super.key});

  final String label;
  final bool active;
  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
      child: Row(children: [
        Container(
          width: AppOnboardingLayout.markSize,
          height: AppOnboardingLayout.markSize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: checked ? AppColors.success : null,
            border: checked
                ? null
                : Border.all(
                    color:
                        active ? AppColors.textPrimary : AppColors.borderStrong,
                    width: AppOnboardingLayout.markStroke),
          ),
          child: checked
              ? const Icon(Icons.check,
                  size: AppOnboardingLayout.markIconSize,
                  color: AppColors.background)
              : null,
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(label,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: active ? AppColors.textPrimary : onboardingSecondary)),
        ),
      ]),
    );
    return FocusRing(
      borderRadius: AppMaterial.pill,
      onActivate: onTap,
      child: Semantics(
        selected: active,
        button: true,
        child: active ? ActiveMaterial(child: row) : row,
      ),
    );
  }
}
