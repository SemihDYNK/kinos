import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/onboarding/onboarding_dialog.dart';
import 'package:kinos/onboarding/onboarding_store.dart';
import 'package:kinos/providers/arguments_provider.dart';
import 'package:kinos/providers/connectivity_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/login/lock_screen.dart';
import 'package:kinos/screens/shared/startup_home.dart';

/// Le tutoriel s'ouvre de lui-même sur l'accueil, et là seulement : intro et
/// ouverture finies, en ligne, déverrouillé, dans la fenêtre principale.
bool shouldShowOnboarding(
        {required bool loggedIn,
        required bool seen,
        required bool pageReady,
        required StartupCurtainPhase curtain,
        required bool offline,
        required bool locked,
        required bool newWindow,
        required bool onDashboard}) =>
    loggedIn &&
    !seen &&
    pageReady &&
    curtain == StartupCurtainPhase.none &&
    !offline &&
    !locked &&
    !newWindow &&
    onDashboard;

/// Rien ne recouvre [context] : ni fenêtre ni page poussée au-dessus, quel
/// que soit le navigateur.
bool _onTop(BuildContext context) {
  BuildContext? current = context;
  while (current != null) {
    final route = ModalRoute.of(current);
    if (route == null) return true;
    if (!route.isCurrent) return false;
    current = route.navigator?.context;
  }
  return true;
}

/// « Revoir le tutoriel » : mené au bout ou quitté, il compte comme vu,
/// pour que l'accueil ne le rouvre pas ensuite.
Future<void> replayOnboarding(BuildContext context, WidgetRef ref,
    {Future<bool> Function(BuildContext context) open =
        showOnboardingDialog}) async {
  final user = ref.read(userProvider);
  final server = user?.credentials.serverId;
  final id = user?.id;
  final store = OnboardingStore(ref.read(sharedPreferencesProvider));
  if (await open(context) && server != null && id != null) {
    await store.markSeen(server, id);
  }
}

/// Guette le moment d'ouvrir le tutoriel, une fois par profil.
class OnboardingGate extends ConsumerStatefulWidget {
  const OnboardingGate(
      {required this.child,
      required this.onDashboard,
      this.open = showOnboardingDialog,
      super.key});

  final Widget child;
  final bool onDashboard;

  /// Ouvre la fenêtre ; remplacé dans les tests.
  final Future<bool> Function(BuildContext context) open;

  @override
  ConsumerState<OnboardingGate> createState() => _OnboardingGateState();
}

class _OnboardingGateState extends ConsumerState<OnboardingGate> {
  /// Les profils pour qui la fenêtre est ouverte ou s'est déjà ouverte
  /// jusqu'au bout pendant ce lancement.
  final _opened = <String>{};

  /// Le profil à qui ouvrir le tutoriel maintenant, ou null.
  ({String server, String user})? _due() {
    final profile = ref.watch(userProvider
        .select((u) => (server: u?.credentials.serverId, user: u?.id)));
    final pageReady = ref.watch(startupPageReadyProvider);
    final curtain = ref.watch(startupCurtainPhaseProvider);
    final server = profile.server;
    final user = profile.user;
    if (server == null || user == null || !pageReady) return null;
    final bool seen;
    try {
      seen = OnboardingStore(ref.watch(sharedPreferencesProvider))
          .seen(server, user);
    } on UnimplementedError {
      // Sans préférences (tests, démarrage incomplet) : rien à ouvrir.
      return null;
    }
    if (seen || _opened.contains(OnboardingStore.key(server, user))) {
      return null;
    }
    final show = shouldShowOnboarding(
      loggedIn: true,
      seen: false,
      pageReady: pageReady,
      curtain: curtain,
      offline: ref.watch(offlineStateProvider),
      locked: ref.watch(lockScreenActiveProvider),
      newWindow: ref.watch(argumentsStateProvider).newWindow,
      onDashboard: widget.onDashboard && _onTop(context),
    );
    return show ? (server: server, user: user) : null;
  }

  Future<void> _open(({String server, String user}) profile) async {
    final key = OnboardingStore.key(profile.server, profile.user);
    if (!_opened.add(key)) return;
    final store = OnboardingStore(ref.read(sharedPreferencesProvider));
    final seen = await widget.open(context);
    if (seen) {
      await store.markSeen(profile.server, profile.user);
    } else {
      // Fermé par un changement de profil : à reproposer à son retour.
      _opened.remove(key);
    }
  }

  @override
  Widget build(BuildContext context) {
    final due = _due();
    if (due != null) {
      // Après l'image, et seulement si rien n'est venu par-dessus.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _onTop(context)) _open(due);
      });
    }
    return widget.child;
  }
}
