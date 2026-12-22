import 'package:kinos/widgets/shared/page_motion.dart';
import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/screens/login/lock_screen.dart';
import 'package:kinos/widgets/navigation_scaffold/components/navigation_body.dart';

const settingsPageRoute = "settings";
const controlPanelPageRoute = "control-panel";

const fullScreenRoutes = {
  PhotoViewerRoute.name,
};

const topBarNoBlurRoutes = {
  SettingsRoute.name,
  ControlPanelRoute.name,
  DetailsRoute.name,
};

@AutoRouterConfig(replaceInRouteName: 'Screen|Page,Route')
class AutoRouter extends RootStackRouter {
  AutoRouter({
    required this.ref,
  });

  final WidgetRef ref;

  @override
  List<AutoRouteGuard> get guards => [...super.guards, AuthGuard(ref: ref)];

  @override
  RouteType get defaultRouteType => const RouteType.adaptive();

  @override
  List<AutoRoute> get routes => [
        ..._defaultRoutes,
        ...otherRoutes,
      ];

  final List<AutoRoute> otherRoutes = [
    _homeRoute.copyWith(
      children: [
        ...homeRoutes,
        ...detailsRoutes,
        AutoRoute(
          page: SettingsRoute.page,
          path: settingsPageRoute,
          children: _settingsChildren,
        ),
        AutoRoute(
          page: ControlPanelRoute.page,
          path: controlPanelPageRoute,
          children: _controlPanelRoutes,
        ),
        AutoRoute(page: ArrHomeRoute.page, path: 'arr'),
        AutoRoute(page: ArrSearchRoute.page, path: 'arr/search'),
        AutoRoute(page: ArrDetailRoute.page, path: 'arr/detail'),
      ],
    ),
    AutoRoute(page: LockRoute.page, path: '/locked'),
    // Le Wrapped, en plein écran : sans barre latérale ni capsule.
    CustomRoute(
        page: YearWrappedRoute.page,
        path: '/wrapped/:year',
        customRouteBuilder: mediaPageRoute),
  ];
}

final AutoRoute _homeRoute = AutoRoute(page: HomeRoute.page, path: '/');
final List<AutoRoute> homeRoutes = [
  AutoRoute(
    page: DashboardRoute.page,
    initial: true,
    path: 'dashboard',
  ),
  AutoRoute(
    page: SeerrRoute.page,
    path: 'seerr',
  ),
  AutoRoute(
    page: UpcomingRoute.page,
    path: 'upcoming',
  ),
  AutoRoute(
    page: StatsRoute.page,
    path: 'stats',
  ),
  AutoRoute(
    page: FavouritesRoute.page,
    path: 'favourites',
  ),
  AutoRoute(
    page: SyncedRoute.page,
    path: 'synced',
  ),
  AutoRoute(
    page: LibraryRoute.page,
    path: 'libraries',
  ),
];

final List<AutoRoute> detailsRoutes = [
  CustomRoute(
      page: DetailsRoute.page,
      path: 'details',
      customRouteBuilder: mediaPageRoute),
  AutoRoute(page: PhotoViewerRoute.page, path: "album"),
  AutoRoute(
    page: LibrarySearchRoute.page,
    path: 'library',
    usesPathAsKey: true,
  ),
  AutoRoute(page: LiveTvRoute.page, path: 'live-tv'),
  CustomRoute(
      page: GenrePageRoute.page,
      path: 'genre',
      customRouteBuilder: mediaPageRoute),
  CustomRoute(
      page: CollectionRoute.page,
      path: 'collection',
      customRouteBuilder: catalogPageRoute),
  CustomRoute(
      page: LetterboxdWatchlistRoute.page,
      path: 'letterboxd-watchlist',
      customRouteBuilder: catalogPageRoute),
  CustomRoute(
      page: SeerrSearchRoute.page,
      path: 'seerr-search',
      customRouteBuilder: catalogPageRoute),
  CustomRoute(
      page: SeerrDetailsRoute.page,
      path: 'seerr/:mediaType/:tmdbId',
      customRouteBuilder: mediaPageRoute),
  CustomRoute(
      page: EntityRoute.page,
      path: 'entity/:kind/:id',
      customRouteBuilder: mediaPageRoute),
  CustomRoute(
      page: ArrTitleDetailsRoute.page,
      path: 'arr/title',
      customRouteBuilder: mediaPageRoute),
];

final List<AutoRoute> _defaultRoutes = [
  AutoRoute(page: SplashRoute.page, path: '/splash'),
  AutoRoute(page: LoginRoute.page, path: '/login', maintainState: false),
];

final List<AutoRoute> _settingsChildren = [
  AutoRoute(
      page: AppearanceSettingsRoute.page,
      path: 'appearance',
      maintainState: false),
  AutoRoute(
      page: ProfileSettingsRoute.page,
      path: 'security',
      maintainState: false),
  AutoRoute(page: ServersRoute.page, path: 'servers', maintainState: false),
  AutoRoute(
      page: ServicesSettingsRoute.page,
      path: 'services',
      maintainState: false),
  AutoRoute(
      page: HomeSettingsRoute.page,
      path: 'home',
      maintainState: false),
  AutoRoute(
      page: PlayerSettingsRoute.page,
      path: 'player',
      maintainState: false),
  AutoRoute(
      page: LanguagesSettingsRoute.page,
      path: 'languages',
      maintainState: false),
  AutoRoute(
      page: ShortcutsSettingsRoute.page,
      path: 'shortcuts',
      maintainState: false),
  AutoRoute(
      page: DownloadsSettingsRoute.page,
      path: 'downloads',
      maintainState: false),
  AutoRoute(
      page: AdvancedSettingsRoute.page,
      path: 'advanced',
      maintainState: false),
  AutoRoute(
      page: AboutSettingsRoute.page,
      path: 'about',
      maintainState: false),
];

final List<AutoRoute> _controlPanelRoutes = [
  AutoRoute(page: ControlPanelSelectionRoute.page, path: 'list'),
  AutoRoute(
      page: ControlDashboardRoute.page,
      path: 'dashboard',
      maintainState: false),
  AutoRoute(
      page: ControlActiveTasksRoute.page,
      path: 'active-tasks',
      maintainState: false),
  AutoRoute(
      page: ControlServerRoute.page,
      path: 'server-settings',
      maintainState: false),
  AutoRoute(
      page: ControlUsersRoute.page,
      path: 'user-management',
      maintainState: false),
  AutoRoute(
      page: ControlUserEditRoute.page, path: 'edit-user', maintainState: false),
  AutoRoute(
      page: ControlLibrariesRoute.page,
      path: 'library-management',
      maintainState: false),
  AutoRoute(
      page: ControlLiveTvRoute.page, path: 'live-tv', maintainState: false),
];

class LockScreenGuard extends AutoRouteGuard {
  final WidgetRef ref;

  const LockScreenGuard({required this.ref});

  @override
  Future<void> onNavigation(
      NavigationResolver resolver, StackRouter router) async {
    if (ref.read(lockScreenActiveProvider) &&
        resolver.routeName != const LockRoute().routeName) {
      router.replace(const LockRoute());
      return;
    } else {
      return resolver.next(true);
    }
  }
}

class AuthGuard extends AutoRouteGuard {
  final WidgetRef ref;

  const AuthGuard({required this.ref});

  @override
  Future<void> onNavigation(
      NavigationResolver resolver, StackRouter router) async {
    if (resolver.route == router.current.route) {
      return;
    }

    if (ref.read(userProvider) != null ||
        resolver.routeName == LoginRoute().routeName ||
        resolver.routeName == SplashRoute().routeName) {
      // We assume the last main focus is no longer active after navigating
      lastMainFocus = null;
      return resolver.next(true);
    }

    resolver.redirectUntil<bool>(SplashRoute(loggedIn: (value) {
      if (value) {
        resolver.next(true);
      } else {
        router.replace(LoginRoute());
      }
    }));

    // We assume the last main focus is no longer active after navigating
    lastMainFocus = null;
    return;
  }
}
