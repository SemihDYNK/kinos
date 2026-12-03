import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/anilist/anilist_runtime.dart';
import 'package:kinos/arr/models/arr_service.dart';
import 'package:kinos/arr/providers/arr_providers.dart';
import 'package:kinos/letterboxd/friends/letterboxd_friends_providers.dart';
import 'package:kinos/onboarding/onboarding_steps.dart';
import 'package:kinos/providers/user_provider.dart';

/// Les services déjà configurés pour le profil actif. En cours de lecture
/// ou en échec, un service compte comme absent.
final onboardingConfiguredProvider =
    Provider.autoDispose<Set<OnboardingStep>>((ref) => {
          if (ref.watch(userProvider
              .select((u) => u?.seerrCredentials?.isConfigured ?? false)))
            OnboardingStep.seerr,
          if (ref.watch(letterboxdFriendsAccountProvider).valueOrNull != null)
            OnboardingStep.letterboxd,
          if (ref.watch(anilistConnectionProvider).valueOrNull != null)
            OnboardingStep.anilist,
          // Un seul des deux suffit.
          if ([
            for (final service in ArrService.values)
              ref
                      .watch(arrCredentialsProvider(service))
                      .valueOrNull
                      ?.isConfigured ??
                  false
          ].any((configured) => configured))
            OnboardingStep.arr,
        });
