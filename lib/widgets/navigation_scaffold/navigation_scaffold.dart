import 'package:flutter/foundation.dart';
import 'package:kinos/letterboxd/letterboxd_import_controller.dart'
    show letterboxdImportProvider;
import 'package:kinos/letterboxd/letterboxd_import_dialog.dart'
    show showLetterboxdImportDialog;
import 'package:kinos/plex/plex_access.dart';
import 'package:kinos/profiles/servers/server_selector.dart';
import 'package:kinos/profiles/servers/servers_screen.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart'
    show KinosSnack;
import 'package:flutter/material.dart' hide ConnectionState;

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/items/audio_model.dart';
import 'package:kinos/onboarding/onboarding_gate.dart';
import 'package:kinos/models/media_playback_model.dart';
import 'package:kinos/providers/video_player_provider.dart';
import 'package:kinos/providers/views_provider.dart';
import 'package:kinos/providers/window_title_provider.dart';
import 'package:kinos/routes/auto_router.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/screens/home_screen.dart';
import 'package:kinos/screens/shared/animated_fade_size.dart';
import 'package:kinos/screens/shared/startup_home.dart';
import 'package:kinos/screens/shared/nested_bottom_appbar.dart';
import 'package:kinos/screens/video_player/audio_player_full_screen.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/widgets/navigation_scaffold/components/destination_model.dart';
import 'package:kinos/widgets/navigation_scaffold/components/kinos_app_bar.dart';
import 'package:kinos/widgets/navigation_scaffold/components/floating_player_bar.dart';
import 'package:kinos/widgets/navigation_scaffold/components/navigation_body.dart';
import 'package:kinos/widgets/navigation_scaffold/components/navigation_drawer.dart';
import 'package:kinos/widgets/shared/animated_visibility.dart';
import 'package:kinos/widgets/shared/hide_on_scroll.dart';
import 'package:kinos/widgets/shared/status_banners.dart';
import 'package:kinos/widgets/split_area/split_area.dart';

class NavigationScaffold extends ConsumerStatefulWidget {
  final String? currentRouteName;
  final Widget? nestedChild;
  final List<DestinationModel> destinations;
  final GlobalKey<NavigatorState>? nestedNavigatorKey;
  const NavigationScaffold({
    this.currentRouteName,
    this.nestedChild,
    required this.destinations,
    this.nestedNavigatorKey,
    super.key,
  });

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _NavigationScaffoldState();
}

class _NavigationScaffoldState extends ConsumerState<NavigationScaffold> {
  final GlobalKey<ScaffoldState> _key = GlobalKey();

  int get currentIndex =>
      widget.destinations.indexWhere((element) => element.route?.routeName == widget.currentRouteName);
  String get currentLocation => widget.currentRouteName ?? "Nothing";

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((value) async {
      if (!mounted) return;
      ref.read(startupHomeProvider.future).ignore();
      context.router.addListener(() {
        _key.currentState?.closeDrawer();
      });
      // Give the destination's first builds a frame before starting the reveal.
      WidgetsBinding.instance.ensureVisualUpdate();
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) ref.read(startupPageReadyProvider.notifier).state = true;
    });
  }

  @override
  void didUpdateWidget(covariant NavigationScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.currentRouteName != oldWidget.currentRouteName && currentIndex != -1) {
      Future.microtask(() {
        if (mounted) {
          ref.read(windowTitleProvider.notifier).clearStack();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Un import Letterboxd poursuivi en arrière-plan prévient quand il a
    // fini, où qu'on soit dans l'app.
    ref.listen(letterboxdImportProvider, (previous, next) {
      if (previous?.busy == true && next.saved) {
        KinosSnack.show(
            'Import Letterboxd terminé · ${next.done} films reconnus sur '
            '${next.total}',
            context: context,
            actionLabel: 'Voir',
            onActionPressed: () => showLetterboxdImportDialog(context));
      }
    });
    // Un serveur Plex qui retire son accès le dit une fois, où qu'on soit.
    final serverId = ref.watch(openServerProvider)?.serverId;
    if (serverId != null) {
      ref.listen(plexAccessProvider(serverId), (previous, next) {
        if (previous != next) showPlexAccessNotice(context, ref);
      });
    }
    final views = ref.watch(viewsProvider.select((value) => value.views));
    final playerState = ref.watch(mediaPlaybackProvider.select((value) => value.state));
    final currentItem = ref.watch(playBackModel.select((value) => value?.item));
    final showPlayerBar = playerState == VideoPlayerState.minimized;
    final showAudioFullScreen = playerState == VideoPlayerState.fullScreen && currentItem is AudioModel;
    final showAudioSidePanel = showAudioFullScreen && AdaptiveLayout.layoutModeOf(context) == LayoutMode.dual;
    final showAudioOverlay = showAudioFullScreen && !showAudioSidePanel;

    final isDesktop = AdaptiveLayout.of(context).isDesktop || kIsWeb;

    final mediaQuery = MediaQuery.of(context);

    final paddingOf = mediaQuery.padding;
    final viewPaddingOf = mediaQuery.viewPadding;

    final bottomPadding = isDesktop ? 12.0 : paddingOf.bottom;
    final bottomViewPadding = isDesktop ? 12.0 : viewPaddingOf.bottom;
    final isHomeScreen = currentIndex != -1;

    final calculatedBottomViewPadding =
        showPlayerBar ? floatingPlayerHeight(context) + bottomViewPadding : bottomViewPadding;

    final currentTab =
        HomeTabs.values.elementAtOrNull(currentIndex.clamp(0, HomeTabs.values.length - 1)) ?? HomeTabs.dashboard;

    final fullScreenChildRoute = fullScreenRoutes.contains(context.router.current.name);

    Widget buildMainScaffold(BuildContext scaffoldContext) {
      return Scaffold(
        key: _key,
        appBar: fullScreenChildRoute ||
                (showAudioFullScreen && AdaptiveLayout.layoutModeOf(scaffoldContext) == LayoutMode.single)
            ? null
            : KinosAppBar(
                isDesktop: isDesktop,
                label: currentIndex == -1 ? "" : null,
              ),
        extendBodyBehindAppBar: true,
        resizeToAvoidBottomInset: false,
        extendBody: true,
        floatingActionButton:
            !showAudioFullScreen && AdaptiveLayout.layoutModeOf(scaffoldContext) == LayoutMode.single && isHomeScreen
                ? widget.destinations.elementAtOrNull(currentIndex)?.floatingActionButton?.normal
                : null,
        drawer: !showAudioFullScreen && homeRoutes.any((element) => element.name.contains(currentLocation))
            ? NestedNavigationDrawer(
                toggleExpanded: (value) => _key.currentState?.closeDrawer(),
                views: views,
                destinations: widget.destinations,
                currentLocation: currentLocation,
                currentIndex: currentIndex,
              )
            : null,
        bottomNavigationBar: AnimatedVisibility(
          visible:
              !showAudioFullScreen && (isHomeScreen && AdaptiveLayout.viewSizeOf(scaffoldContext) == ViewSize.phone),
          hiddenHeight: calculatedBottomViewPadding,
          duration: const Duration(milliseconds: 250),
          child: HideOnScroll(
            controller: AdaptiveLayout.scrollOf(scaffoldContext, currentTab),
            forceHide: !homeRoutes.any((element) => element.name.contains(currentLocation)),
            child: NestedBottomAppBar(
              child: SizedBox(
                height: 65,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: widget.destinations
                      .map(
                        (destination) => destination.toNavigationButton(
                          widget.currentRouteName == destination.route?.routeName,
                          false,
                          false,
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
          ),
        ),
        body: widget.nestedChild != null
            ? NavigationBody(
                child: widget.nestedChild!,
                parentContext: scaffoldContext,
                currentIndex: currentIndex,
                destinations: widget.destinations,
                currentLocation: currentLocation,
                drawerKey: _key,
              )
            : null,
      );
    }

    final Widget audioOverlay = showAudioFullScreen
        ? const AudioPlayerFullScreen(
            key: ValueKey("audio_full_screen"),
          )
        : const SizedBox.shrink();

    final scaffold = PopScope(
      canPop: !showAudioOverlay && currentIndex == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (showAudioOverlay) {
          return;
        }
        if (currentIndex != 0) {
          widget.destinations.first.action!();
        }
      },
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Positioned.fill(
            child: MediaQuery(
              data: mediaQuery.copyWith(
                padding: paddingOf.copyWith(
                  bottom: showPlayerBar ? floatingPlayerHeight(context) + 12 + bottomPadding : bottomPadding,
                ),
                viewPadding: viewPaddingOf.copyWith(
                  top: mediaQuery.viewPadding.top,
                  bottom: calculatedBottomViewPadding,
                ),
              ),
              child: SplitArea(
                axis: Axis.horizontal,
                areas: [
                  Area(
                    initialArea: 0.7,
                  ),
                  Area(
                    initialArea: 0.3,
                    minArea: 0.2,
                    maxArea: 0.5,
                    constraints: const BoxConstraints(minWidth: 200, maxWidth: 500),
                  ),
                ],
                children: [
                  buildMainScaffold(context),
                  if (showAudioSidePanel)
                    SizedBox(
                      width: double.infinity,
                      child: audioOverlay,
                    ),
                ],
              ),
            ),
          ),
          Material(
            color: Colors.transparent,
            child: AnimatedFadeSize(
              child: SizedBox(
                width: double.infinity,
                child: showPlayerBar ? const FloatingPlayerBar() : const SizedBox.shrink(),
              ),
            ),
          ),
          if (showAudioOverlay) audioOverlay,
          if (!AdaptiveLayout.of(context).isDesktop) const Align(alignment: Alignment.topCenter, child: StatusBanners())
        ],
      ),
    );
    // Le tutoriel de premier démarrage s'ouvre sur l'accueil.
    return OnboardingGate(
      onDashboard: widget.currentRouteName == DashboardRoute.name,
      child: scaffold,
    );
  }
}
