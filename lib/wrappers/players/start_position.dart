/// Le départ demandé à mpv. S'il l'ignore, le titre part de zéro un instant,
/// avant d'être ramené au bon endroit : cette position-là n'est pas la vraie,
/// et l'envoyer au serveur effacerait la reprise.
class StartPosition {
  /// mpv part de l'image clé la plus proche, pas à la seconde près.
  static const margin = Duration(seconds: 5);

  Duration? _wanted;

  /// Là où le titre doit arriver. Null une fois atteint, ou sans départ demandé.
  Duration? get wanted => _wanted;

  void expect(Duration? position) => _wanted = position;

  /// [position] est une vraie position du titre.
  bool accepts(Duration position) {
    if (missed(position) != null) return false;
    _wanted = null;
    return true;
  }

  /// Où ramener le titre, si [position] en est loin.
  Duration? missed(Duration position) {
    final wanted = _wanted;
    return wanted != null && (position - wanted).abs() > margin ? wanted : null;
  }
}
