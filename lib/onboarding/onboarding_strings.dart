import 'package:kinos/onboarding/onboarding_steps.dart';

/// Les textes du tutoriel, réunis pour la traduction.
abstract final class OnboardingStrings {
  static const rail = 'Premiers pas';
  static const quit = 'Quitter le tutoriel';
  static const back = 'Retour';
  static const skip = 'Passer';
  static const start = 'Commencer';
  static const next = 'Suivant';
  static const finish = 'Terminer';

  static const quitTitle = 'Quitter le tutoriel ?';
  static const quitBody = 'Ce que vous avez réglé est conservé. Vous pourrez '
      'le relancer depuis les réglages.';
  static const quitStay = 'Continuer';
  static const quitLeave = 'Quitter';

  static const welcomeMark = 'Kinos';
  static const welcomeTitle = 'Réglons Kinos à votre goût';
  static const welcomeLead =
      "Quelques minutes pour l'apparence, la lecture et vos services. Chaque "
      'étape peut être passée, et tout reste réglable dans les paramètres.';

  static const doneTitle = "C'est prêt";
  static const doneLead =
      'Voici ce qui est actif. Le tutoriel peut être relancé depuis les '
      'réglages.';
  static const doneTint = 'Teinte';
  static const doneIntro = 'Intro';
  static const tintDull = 'Bridée';
  static const tintVivid = 'Vive';
  static const active = 'Actif';
  static const configure = 'Configurer';

  static String step(OnboardingStep step) => switch (step) {
        OnboardingStep.welcome => 'Bienvenue',
        OnboardingStep.appearance => 'Apparence',
        OnboardingStep.playback => 'Lecture',
        OnboardingStep.seerr => 'Seerr',
        OnboardingStep.letterboxd => 'Letterboxd',
        OnboardingStep.anilist => 'AniList',
        OnboardingStep.arr => 'Sonarr et Radarr',
        OnboardingStep.done => 'Terminé',
      };
}
