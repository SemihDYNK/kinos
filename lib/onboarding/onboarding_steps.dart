/// Les étapes du tutoriel de premier démarrage, dans l'ordre.
enum OnboardingStep {
  welcome,
  appearance,
  playback,
  seerr,
  letterboxd,
  anilist,
  arr,
  done;

  /// Un service à brancher : coché seulement s'il est configuré.
  bool get isService => switch (this) {
        seerr || letterboxd || anilist || arr => true,
        welcome || appearance || playback || done => false,
      };
}

/// Les étapes d'un profil : Sonarr et Radarr seulement pour un
/// administrateur Jellyfin.
List<OnboardingStep> onboardingSteps({required bool isAdmin}) => [
      for (final step in OnboardingStep.values)
        if (isAdmin || step != OnboardingStep.arr) step,
    ];

/// La coche d'une étape dans la liste.
bool onboardingChecked(OnboardingStep step,
        {required Set<OnboardingStep> visited,
        required Set<OnboardingStep> configured}) =>
    step.isService ? configured.contains(step) : visited.contains(step);
