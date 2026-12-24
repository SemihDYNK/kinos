import 'dart:async';
import 'dart:developer';

/// Rouvre un flux qui ne donne rien (disque endormi, conversion lente),
/// toutes les [every] et pendant [limit] au plus. Arrêté dès que le titre
/// est prêt, remplacé ou quitté.
class LoadRetry {
  LoadRetry({
    this.every = const Duration(seconds: 5),
    this.limit = const Duration(minutes: 1),
  });

  final Duration every;
  final Duration limit;

  Timer? _next;
  Timer? _deadline;
  int _run = 0;

  /// [reopen] reçoit de quoi savoir, après chaque attente, si l'essai compte
  /// encore.
  void start(Future<void> Function(bool Function() wanted) reopen) {
    cancel();
    final run = _run;
    bool wanted() => run == _run;
    void schedule() {
      _next = Timer(every, () async {
        await reopen(wanted);
        if (wanted()) schedule();
      });
    }

    schedule();
    _deadline = Timer(limit, () {
      log('Max retry duration reached, stopping retries.');
      cancel();
    });
  }

  void cancel() {
    _run++;
    _next?.cancel();
    _next = null;
    _deadline?.cancel();
    _deadline = null;
  }
}
