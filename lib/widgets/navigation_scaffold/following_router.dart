import 'package:auto_route/auto_route.dart';
import 'package:flutter/widgets.dart';

/// Le routeur des pages de l'accueil, dont l'habillage ([builder]) suit
/// toujours la page ouverte.
///
/// `auto_route` ne prévient pas un routeur imbriqué d'un retour : il compte
/// sur son abonnement au routeur racine, qu'il perd dès que l'arbre est
/// déplacé. La barre du haut se croyait alors encore sur la fiche quittée, et
/// restait cachée sur l'accueil.
class FollowingRouter extends StatefulWidget {
  const FollowingRouter({required this.builder, super.key});
  final Widget Function(BuildContext context, Widget child) builder;

  @override
  State<FollowingRouter> createState() => _FollowingRouterState();
}

class _FollowingRouterState extends State<FollowingRouter> {
  final _router = GlobalKey<AutoRouterState>();

  /// La page pour laquelle l'habillage a été construit.
  LocalKey? _built;

  void _follow() {
    // Après l'image en cours : le plus souvent, tout est déjà à jour.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final current = _router.currentState?.controller?.current.key;
      if (mounted && current != null && current != _built) setState(() {});
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) => AutoRouter(
      key: _router,
      navigatorObservers: () => [_Follower(_follow)],
      builder: (context, child) {
        _built = context.router.current.key;
        return widget.builder(context, child);
      });
}

class _Follower extends NavigatorObserver {
  _Follower(this.onChange);
  final VoidCallback onChange;

  @override
  void didPop(Route route, Route? previousRoute) => onChange();
  @override
  void didRemove(Route route, Route? previousRoute) => onChange();
}
