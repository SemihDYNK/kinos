import 'dart:async';
import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/providers/arguments_provider.dart';
import 'package:kinos/providers/dashboard/hero_items_provider.dart';
import 'package:kinos/providers/dashboard_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/providers/theme/palette_service_provider.dart';
import 'package:kinos/providers/views_provider.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/screens/shared/classic/startup_curtain.dart'
    as classic;
import 'package:kinos/screens/shared/startup_aurora.dart';
import 'package:kinos/screens/shared/startup_curtain.dart';
import 'package:kinos/screens/shared/startup_frame_log.dart';
import 'package:kinos/screens/shared/startup_home.dart';
import 'package:kinos/screens/shared/startup_video.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/screens/shared/route_wrapper.dart';
import 'package:kinos/services/local_network_permission.dart';
import 'package:kinos/services/startup_session.dart';
import 'package:kinos/services/startup_sounds.dart';
import 'package:kinos/services/update_intro_sounds.dart';
import 'package:kinos/providers/theme/app_theme_provider.dart';
import 'package:kinos/update_intro/update_intro.dart';
import 'package:kinos/update_intro/update_intro_films.dart';
import 'package:kinos/update_intro/update_intro_session.dart';
import 'package:kinos/update_intro/update_intro_shaders.dart';
import 'package:kinos/util/application_info.dart';

@RoutePage()
class SplashScreen extends ConsumerStatefulWidget {
  final Function(bool loggedIn)? loggedIn;
  const SplashScreen({this.loggedIn, super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  final _logoReady = Completer<void>();

  /// L'animation choisie pour ce lancement (réglage, ou premier lancement
  /// depuis le démarrage de la machine) ; le lancement est noté.
  late final StartupIntro _choice = () {
    final preferences = ref.read(sharedPreferencesProvider);
    // Avant que ce lancement ne soit noté.
    _update = ref.read(argumentsStateProvider).newWindow != true &&
        updateIntroDue(preferences,
            version: ref.read(applicationInfoProvider).version,
            hasAccount: hasSavedAccounts(preferences));
    final choice = resolveStartupIntro(preferences);
    // L'intro de la 1.0 suit toujours Galaxie, quel que soit le réglage.
    if (_update) return StartupIntro.video;
    // Sans compte, aucun film à montrer : Galaxie.
    return choice == StartupIntro.films && !hasSavedAccounts(preferences)
        ? StartupIntro.video
        : choice;
  }();

  /// L'intro de la mise à jour 1.0, une seule fois (cf. [UpdateIntro]).
  bool _update = false;

  /// Le style « 1.0 » : il se joue pendant que l'accueil se prépare, dans un
  /// calque qui survit à cet écran. Faux si le profil est verrouillé.
  late bool _films = _choice == StartupIntro.films &&
      ref.read(argumentsStateProvider).newWindow != true;

  /// Son calque est posé, et l'accueil est la page du dessous.
  final _homeShown = ValueNotifier(false);

  /// Passée d'un clic pendant Galaxie : l'accueil s'ouvre directement.
  bool _skipped = false;

  /// Intro du projecteur (gros plan, clap, aurore, faisceau), sauf pour une
  /// fenêtre secondaire ou avec l'ancienne animation. (Au lancement, la
  /// garde d'authentification ouvre cet écran avec [SplashScreen.loggedIn] :
  /// c'est le chemin normal.)
  late final bool _intro = ref.read(argumentsStateProvider).newWindow != true &&
      _choice != StartupIntro.legacy;

  /// Le mot « KINOS » après le clap : la version complète.
  late final bool _word = _intro && _choice != StartupIntro.short;

  /// L'intro vidéo à l'essai (cf. [StartupVideo]) : en préparation tant
  /// que [_videoReady] n'est pas vrai ; `null` une fois prête si elle ne
  /// peut pas jouer (l'intro calculée la remplace).
  late final bool _wantsVideo = _choice == StartupIntro.video;

  /// Le style aurore : l'intro de la v0.18.2, le K qui se construit dans
  /// la lumière (cf. `lib/screens/shared/classic/`).
  late final bool _classic = _intro &&
      !_wantsVideo &&
      startupIntroStyle(ref.read(sharedPreferencesProvider)) ==
          StartupIntroStyle.aurora;
  StartupVideo? _video;
  bool _videoReady = false;
  Timer? _tintWait;

  /// Le calque de l'ouverture a pris la vidéo : cet écran ne l'affiche
  /// plus. Une texture vidéo peinte deux fois dans la même image fait
  /// tomber Kinos sous Linux (elle est libérée après chaque affichage).
  bool _handedOff = false;

  @override
  void dispose() {
    _tintWait?.cancel();
    super.dispose();
  }

  /// Sons de l'intro, prêts (ou `null` : réglage coupé, animations
  /// réduites, lecture audio indisponible). Ils survivent à cet écran : le
  /// projecteur joue pendant l'ouverture, sur l'accueil.
  StartupSounds? _sounds;

  /// Ceux de l'intro de la 1.0, après Galaxie.
  UpdateIntroSounds? _updateSounds;
  bool _revealed = false;

  void _prepareSounds() {
    if (!_intro ||
        !startupSoundEnabled(ref.read(sharedPreferencesProvider)) ||
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context)) {
      return;
    }
    if (_films) {
      unawaited(_prepareFilmSounds());
      return;
    }
    unawaited(StartupSounds.prepare().then((sounds) {
      // Prêts après coup : le clap déjà passé ne joue pas en retard.
      _sounds = sounds;
      // La nappe monte dès le noir de l'intro.
      sounds?.start();
    }).then((_) async {
      if (!_update || _revealed) return;
      await _prepareFilmSounds();
    }));
  }

  Future<void> _prepareFilmSounds() async {
    final sounds = _updateSounds = await UpdateIntroSounds.prepare();
    // Tout a été passé pendant qu'ils se préparaient.
    if (_revealed) unawaited(sounds?.dispose());
  }

  @override
  void initState() {
    super.initState();
    // Le fond liquide du clap : prêt bien avant lui (repli sur l'aurore).
    if (_intro && !_classic) unawaited(StartupAurora.loadLiquid());
    if (_update || _films) unawaited(UpdateIntroShaders.load());
    if (_wantsVideo) {
      // Le lecteur est partagé par les écrans de démarrage du lancement :
      // celui-ci ne le libère pas en disparaissant (l'ouverture le libère
      // quand plus rien ne l'affiche).
      unawaited(StartupVideo.prepare().then((video) {
        if (!mounted) return;
        setState(() {
          _video = video;
          _videoReady = true;
        });
        if (video == null) return;
        // La boucle tourne tant que la dominante du film manque : l'intro
        // part aux couleurs du film, ou au plus tard après
        // [AppDurations.startupVideoTintWait].
        if (ref.read(startupTintProvider) != null) {
          video.startIntro();
        }
        ref.listenManual(startupTintProvider, (_, tint) {
          if (tint != null) video.startIntro();
        });
        _tintWait =
            Timer(AppDurations.startupVideoTintWait, video.startIntro);
      }));
    }
    // Relevé des images lentes, jusqu'à la fin de la révélation.
    if (ref.read(argumentsStateProvider).newWindow != true) {
      StartupFrameLog.start();
    }
    WidgetsBinding.instance.addPostFrameCallback((value) async {
      if (!_films) _prepareSounds();
      final AccountModel? lastUsedAccount =
          await ref.read(sharedUtilityProvider).getActiveAccount();
      if (!mounted) return;
      ref.read(userProvider.notifier).updateUser(lastUsedAccount);
      // Le journal est lu pendant Galaxie. Un profil verrouillé ne montre
      // pas ses films.
      if (_choice == StartupIntro.video &&
          _update &&
          lastUsedAccount?.authMethod == Authentication.autoLogin) {
        ref.read(updateIntroFilmsProvider(false));
      }
      if (_films) {
        if (lastUsedAccount?.authMethod == Authentication.autoLogin) {
          _markLogoReady();
          _cover(true);
        } else {
          // Verrouillé : ses films ne se montrent pas, l'intro sans eux.
          setState(() => _films = false);
        }
        _prepareSounds();
      }

      if (context.mounted) {
        if (lastUsedAccount == null ||
            ref.read(argumentsStateProvider).newWindow == true) {
          callBackOrNavigate(false);
        } else {
          !await ensureLocalNetworkPermissions(
            [
              lastUsedAccount.credentials.url,
              lastUsedAccount.credentials.localUrl
            ],
            context,
          );

          switch (lastUsedAccount.authMethod) {
            case Authentication.autoLogin:
              callBackOrNavigate(true);
              break;
            case Authentication.biometrics:
            case Authentication.none:
            case Authentication.passcode:
              callBackOrNavigate(false);
              break;
          }
        }
      }
    });
  }

  Future<void> callBackOrNavigate(bool loggedIn) async {
    if (loggedIn) {
      try {
        await _prepareHome().timeout(AppDurations.startupLoadTimeout);
      } catch (_) {
        // An unavailable server must not trap the user behind the splash.
      }
    }
    // Home preparation and the signature assembly run concurrently.
    await _logoReady.future
        .timeout(AppDurations.startupLoadTimeout, onTimeout: () {});
    if (!mounted) {
      // Remplacé entre-temps : l'intro ne doit pas attendre pour rien.
      _homeShown.value = true;
      return;
    }
    if (!_films) _cover(loggedIn);
    if (widget.loggedIn == null) {
      if (loggedIn) {
        context.router.replace(const DashboardRoute());
      } else {
        context.router.replace(LoginRoute());
      }
    } else {
      widget.loggedIn?.call(loggedIn);
      context.router.maybePop(loggedIn);
    }
    // Une image plus tard : l'accueil dit lui-même quand il est peint.
    _homeShown.value = true;
  }

  /// Pose l'ouverture par-dessus tout : elle reste pendant que l'accueil
  /// prend la place de cet écran.
  void _cover(bool loggedIn) {
    ref.read(startupPageReadyProvider.notifier).state = false;
    ref.read(startupCurtainPhaseProvider.notifier).state =
        StartupCurtainPhase.covering;
    final overlay = Overlay.of(context, rootOverlay: true);
    late final OverlayEntry curtain;
    final update = _update && !_skipped;
    // Notée dès maintenant, même passée : elle ne revient jamais.
    if (_update) {
      unawaited(markUpdateIntroPlayed(ref.read(sharedPreferencesProvider)));
    }
    final films = _films
        ? ref.read(updateIntroFilmsProvider(true).future)
        : update && loggedIn
            ? ref.read(updateIntroFilmsProvider(false).future)
            : Future.value(UpdateIntroFilms.none);
    curtain = OverlayEntry(
      builder: (_) => Positioned.fill(
        child: Consumer(builder: (context, overlayRef, _) {
          final tint = overlayRef.watch(startupTintProvider);
          final ready =
              !loggedIn || overlayRef.watch(startupPageReadyProvider);
          // L'ouverture est silencieuse.
          void opening() => overlayRef
              .read(startupCurtainPhaseProvider.notifier)
              .state = StartupCurtainPhase.opening;
          void revealed() {
            // Les derniers sons finissent leur fondu avant d'être libérés.
            _sounds?.release();
            _revealed = true;
            _updateSounds?.release();
            _video?.release();
            StartupFrameLog.stop();
            if (update || _films) {
              overlayRef.invalidate(updateIntroFilmsProvider);
            }
            overlayRef.read(startupCurtainPhaseProvider.notifier).state =
                StartupCurtainPhase.none;
            curtain.remove();
            curtain.dispose();
          }

          if (_classic) {
            return classic.StartupCurtain(
                intro: _intro,
                word: _word,
                tint: tint,
                ready: ready,
                onOpening: opening,
                onRevealed: revealed);
          }
          if (_films) {
            final banner = overlayRef.watch(heroPaletteProvider);
            return ValueListenableBuilder(
              valueListenable: _homeShown,
              builder: (context, shown, _) => UpdateIntro(
                brief: true,
                ready: shown && ready,
                tint: banner.isFallback ? tint : banner.tint,
                films: films,
                cues: () => _updateSounds,
                onOpening: opening,
                onDone: revealed,
              ),
            );
          }
          if (update) {
            // L'accueil est déjà là, dessous : la teinte même de son bandeau.
            final banner = overlayRef.watch(heroPaletteProvider);
            return UpdateIntro(
              tint: banner.isFallback ? tint : banner.tint,
              films: films,
              cues: () => _updateSounds,
              onOpening: opening,
              onDone: revealed,
              onCurtainGone: () => _video?.release(),
              curtain: (_, gone) => StartupCurtain(
                  intro: _intro,
                  word: _word,
                  tint: tint,
                  ready: ready,
                  video: _video,
                  onRevealed: gone),
            );
          }
          return StartupCurtain(
              intro: _intro,
              word: _word,
              tint: tint,
              ready: ready,
              onOpening: opening,
              video: _video,
              onRevealed: revealed);
        }),
      ),
    );
    if (_video != null) setState(() => _handedOff = true);
    overlay.insert(curtain);
  }

  Future<void> _prepareHome() async {
    Future<void> precache(Iterable<ImageData?> artwork) => Future.wait<void>([
          for (final image in artwork)
            if (image != null &&
                image.path.isNotEmpty &&
                image.key.endsWith('_logo_null') != true)
              precacheImage(image.imageProvider, context, onError: (_, __) {}),
        ]).then<void>((_) {});

    // Le rideau s'ouvre sur le bandeau : son image est la seule attendue
    // jusqu'au bout. Elle part dès que les films du carrousel sont connus,
    // sans attendre le reste de l'accueil : tirée au hasard à chaque
    // lancement, elle n'est presque jamais en cache et le serveur doit
    // souvent la redimensionner.
    Future<void> heroArtwork() async {
      final hero = (await ref.read(heroItemsProvider.future)).firstOrNull;
      if (hero == null || !mounted) return;
      final backdrop = hero.getPosters?.backDrop?.firstOrNull ??
          hero.getPosters?.primary ??
          hero.getPosters?.thumb;
      // La dominante du film, pour le dégradé du clap (sans retenir le
      // rideau : elle arrive quand elle arrive). Le service la garde en
      // cache, le bandeau la retrouvera aussitôt.
      if (_intro && backdrop != null && backdrop.path.isNotEmpty) {
        unawaited(ref
            .read(paletteServiceProvider)
            .forItem(itemId: hero.id, image: backdrop.imageProvider)
            .then((palette) {
          if (mounted && !palette.isFallback) {
            ref.read(startupTintProvider.notifier).state = palette.tint;
          }
        }, onError: (_) {}));
      }
      await precache([backdrop, hero.tvPosterLogo]);
    }

    // Les vignettes en dessous ont un court délai, puis arrivent en fondu
    // (leur chargement continue) : sans cache, elles retenaient le rideau
    // plusieurs secondes.
    Future<void> posters() async {
      await ref.read(startupHomeProvider.future);
      if (!mounted) return;
      await precache([
        ...ref.read(dashboardProvider).resumeVideo,
        ...ref.read(dashboardProvider).nextUp,
        ...ref
            .read(viewsProvider)
            .dashboardViews
            .expand((view) => view.recentlyAdded),
      ].take(8).map((item) => item.tvPosterSmall))
          .timeout(AppDurations.startupArtworkBudget, onTimeout: () {});
    }

    await Future.wait<void>([heroArtwork(), posters()]);
  }

  void _markLogoReady() {
    if (!_logoReady.isCompleted) _logoReady.complete();
  }

  @override
  Widget build(BuildContext context) {
    // L'intro vidéo se prépare (une seconde au plus, d'habitude bien
    // moins) : le noir, d'où elle part.
    if ((_wantsVideo && !_videoReady) || _handedOff || _films) {
      return const ColoredBox(color: AppColors.background);
    }
    return RouteWrapper(
      child: Scaffold(
        body: SizedBox.expand(
            child: _classic
                ? classic.StartupCurtain(
                    intro: _intro,
                    word: _word,
                    tint: ref.watch(startupTintProvider),
                    onClap: () => _sounds?.clap(),
                    onLogoReady: _markLogoReady)
                : StartupCurtain(
                    intro: _intro,
                    word: _word,
                    video: _video,
                    tint: ref.watch(startupTintProvider),
                    onClap: () => _sounds?.clap(),
                    onSkipped: () => _skipped = true,
                    onLogoReady: _markLogoReady)),
      ),
    );
  }
}
