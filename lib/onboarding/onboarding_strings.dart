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

  static const appearanceLead =
      "La couleur tirée des affiches et l'animation d'ouverture.";
  static const tintLabel = "Teinte de l'accueil et des fiches";
  static const introLabel = 'Intro de démarrage';
  static const introPreview = "Aperçu de l'intro";
  static const introMode = 'Quand la jouer';
  static const introSound = "Son de l'intro";
  static const language = "Langue de l'application";
  static const spoilers = 'Épisodes sans spoil';
  static const spoilersHint =
      'Floute les vignettes des épisodes pas encore vus';

  static const playbackLead =
      'Ce que Kinos choisit tout seul quand vous lancez un film ou un épisode.';
  static const audioLanguage = 'Piste audio préférée';
  static const subtitleLanguage = 'Langue des sous-titres';
  static const subtitleMode = 'Mode des sous-titres';
  static const autoNext = 'Épisode suivant automatique';
  static const remoteQuality = 'Qualité hors de chez vous';
  static const remoteQualityHint = 'Limite le débit quand vous êtes à distance';
  static const unavailable = 'Indisponible';

  static const seerrLead =
      "Demandez l'ajout d'un titre qui n'est pas dans la bibliothèque et "
      'suivez la demande.';

  static const letterboxdHistory = 'Facultatif';
  static const letterboxdImport = 'Importer votre historique';
  static const letterboxdImportHint =
      "L'archive ZIP exportée depuis Letterboxd";
  static const letterboxdImportButton = 'Importer…';

  static const arrLead =
      "Recherche interactive, file d'attente et calendrier. Réservé aux "
      'administrateurs.';

  static const replay = 'Revoir le tutoriel';
  static const replayHint = 'Les premiers pas : apparence, lecture et services';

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
