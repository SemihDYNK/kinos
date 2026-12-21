/// Une requête Jellyfin, telle que Kinos l'écrit.
class PlexCall {
  PlexCall(this.method, this.ids, this._parameters, this.body);

  final String method;

  /// Les morceaux `{…}` du chemin, dans l'ordre.
  final List<String> ids;
  final Map<String, List<String>> _parameters;
  final Object? body;

  Iterable<String> get names => _parameters.keys;
  List<String> all(String name) => _parameters[name.toLowerCase()] ?? const [];
  String? one(String name) => all(name).firstOrNull;
  int? number(String name) => int.tryParse(one(name) ?? '');
  bool? flag(String name) => switch (one(name)?.toLowerCase()) {
        'true' => true,
        'false' => false,
        _ => null,
      };
}

/// Une demande que le traducteur connaît. [known] : les paramètres qu'il
/// comprend ; tout autre fait échouer la demande, sans rien envoyer.
class PlexRoute {
  const PlexRoute(this.method, this.path, this.answer, {this.known = const {}});

  final String method;

  /// En minuscules, `*` pour un identifiant.
  final String path;
  final Future<Object?> Function(PlexCall call) answer;
  final Set<String> known;

  List<String>? match(String method, List<String> segments) {
    final expected = path.split('/');
    if (method != this.method || expected.length != segments.length) {
      return null;
    }
    final ids = <String>[];
    for (final (index, part) in expected.indexed) {
      if (part == '*') {
        ids.add(segments[index]);
      } else if (part != segments[index].toLowerCase()) {
        return null;
      }
    }
    return ids;
  }
}
