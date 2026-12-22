import 'package:kinos/letterboxd/friends/letterboxd_friends_dialog.dart';
import 'package:kinos/letterboxd/letterboxd_import_controller.dart' show letterboxdImportProvider;
import 'package:kinos/upcoming/upcoming_providers.dart';
import 'package:kinos/upcoming/upcoming_strings.dart';
import 'package:kinos/letterboxd/letterboxd_import_dialog.dart';
import 'package:kinos/anilist/anilist_account_dialog.dart';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.enums.swagger.dart' as enums;
import 'package:kinos/providers/connectivity_provider.dart';
import 'package:kinos/providers/cultures_provider.dart';
import 'package:kinos/providers/home_preferences_provider.dart';
import 'package:kinos/onboarding/onboarding_gate.dart';
import 'package:kinos/onboarding/onboarding_strings.dart';
import 'package:kinos/providers/seerr_user_provider.dart';
import 'package:kinos/profiles/profile_photo_dialog.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_linker.dart';
import 'package:kinos/profiles/servers/servers_screen.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';
import 'package:kinos/providers/update_notifications_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/settings/settings_list_tile.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/screens/settings/settings_scaffold.dart';
import 'package:kinos/screens/settings/widgets/home_preferences_editors.dart';
import 'package:kinos/screens/settings/widgets/password_reset_dialog.dart';
import 'package:kinos/screens/settings/widgets/seerr_settings_tile.dart';
import 'package:kinos/screens/settings/widgets/tmdb_key_dialog.dart';
import 'package:kinos/services/tmdb_key_store.dart';
import 'package:kinos/screens/settings/widgets/settings_label_divider.dart';
import 'package:kinos/screens/settings/widgets/settings_list_group.dart';
import 'package:kinos/screens/settings/widgets/settings_message_box.dart';
import 'package:kinos/screens/settings/widgets/settings_owner_header.dart';
import 'package:kinos/screens/shared/add_to_panel.dart';
import 'package:kinos/screens/shared/authenticate_button_options.dart';
import 'package:kinos/screens/shared/input_fields.dart';
import 'package:kinos/seerr/seerr_models.dart';
import 'package:kinos/services/battery_optimization.dart';
import 'package:kinos/services/notification_service.dart';
import 'package:kinos/util/jellyfin_extension.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/simple_duration_picker.dart';
import 'package:kinos/widgets/shared/glass_panel.dart';
import 'package:kinos/widgets/shared/item_actions.dart';

@RoutePage()
class ProfileSettingsPage extends ConsumerStatefulWidget {
  const ProfileSettingsPage({super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _UserSettingsPageState();
}

class _UserSettingsPageState extends ConsumerState<ProfileSettingsPage> with WidgetsBindingObserver {
  bool? enabledBatteryOptimization;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      checkBatteryOptimization();
      ref.read(homePreferencesProvider.notifier).load();
    });
  }

  Future<bool> checkBatteryOptimization() async {
    if (!kIsWeb && Platform.isAndroid) {
      final optimizing = !(await BatteryOptimization.isIgnoringBatteryOptimizations());
      setState(() {
        enabledBatteryOptimization = optimizing;
      });
      return optimizing;
    }
    return true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      checkBatteryOptimization();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(userProvider);
    final profile = ref.watch(currentProfileProvider);
    final servers = profile?.servers.length ?? 1;
    final serverName = user?.credentials.serverName ?? '';
    final seerrUser = ref.watch(seerrUserProvider);
    final cultures = ref.watch(culturesProvider);
    final clientSettings = ref.watch(clientSettingsProvider);
    final lastUpdateAt = ref.watch(notificationsProvider).updatedAt;

    final allowedSubModes = {
      enums.SubtitlePlaybackMode.$default,
      enums.SubtitlePlaybackMode.smart,
      enums.SubtitlePlaybackMode.onlyforced,
      enums.SubtitlePlaybackMode.always,
      enums.SubtitlePlaybackMode.none,
    };
    return SettingsScaffold(
      label: context.localized.settingsProfileTitle,
      items: [
        const SettingsOwnerHeader(
          title: kinosProfileTitle,
          hint: 'Ce qui parle de vous : journal, notes, goûts et services liés.',
        ),
        ...settingsListGroup(
          context,
          null,
          [
            SettingsListTile(
              label: const Text('Photo de profil'),
              subLabel: const Text('Celle de votre compte, montrée partout dans Kinos'),
              onTap: () => showProfilePhotoDialog(context),
            ),
            SettingsListTile(
              label: const Text('Nom du profil'),
              subLabel: Text(ref.watch(profileUserProvider)?.name ?? ''),
              onTap: profile == null
                  ? null
                  : () async {
                      final name = await showGlassPanel<String>(
                        context,
                        centered: true,
                        builder: (_) => NamePage(
                          title: 'Nom du profil',
                          accept: 'Enregistrer',
                          initial: ref.read(profileUserProvider)?.name ?? '',
                          emptyHint: profile.name,
                        ),
                      );
                      if (name == null) return;
                      // Le nom du compte lui-même : rien à retenir.
                      await ref
                          .read(profileNamesProvider.notifier)
                          .rename(profile.id, name == profile.name ? '' : name);
                    },
            ),
            SettingsListTile(
              label: const Text(serversTitle),
              subLabel: Text(servers > 1
                  ? '$servers serveurs reliés à votre profil'
                  : 'Reliez le serveur d\'un ami à votre profil'),
              onTap: () => context.router.push(const ServersRoute()),
            ),
            SettingsListTile(
              label: Text(context.localized.settingSecurityApplockTitle),
              subLabel: Text(user?.authMethod.name(context) ?? ""),
              onTap: () => showAuthOptionsDialogue(
                context,
                user!,
                (newUser) => ref.read(serverLinkerProvider).setLock(newUser),
              ),
            ),
            SettingsListTileCheckbox(
              label: Text(context.localized.profileSettingsOpenAuthAtLaunch),
              value: user?.askForAuthOnLaunch ?? false,
              onChanged: user?.authMethod.shouldLock == true
                  ? (val) async {
                      if (user == null || val == null) return;
                      ref.read(serverLinkerProvider).setLock(user.copyWith(askForAuthOnLaunch: val));
                    }
                  : null,
            ),
          ],
        ),
        ...settingsListGroup(
          context,
          const SettingsLabelDivider(label: 'Services liés'),
          [
            SettingsListTile(
              label: Text(context.localized.anilistTitle),
              subLabel: Text(context.localized.anilistAccount),
              onTap: () => showAnilistAccountDialog(context),
            ),
            SettingsListTile(
              label: Text(context.localized.letterboxdTitle),
              // Un import en cours (même fenêtre fermée) montre sa progression.
              subLabel: Text(switch (ref.watch(letterboxdImportProvider)) {
                final s when s.busy && s.total > 0 =>
                  'Import en cours · ${s.done} / ${s.total} films',
                final s when s.busy => 'Import en cours…',
                _ => context.localized.letterboxdHint,
              }),
              onTap: () => showLetterboxdImportDialog(context),
            ),
            SettingsListTile(
              label: const Text('Amis Letterboxd'),
              subLabel: const Text('Notes des comptes que vous suivez, sur les fiches des films'),
              onTap: () => showLetterboxdFriendsDialog(context),
            ),
            SettingsListTile(
              label: const Text('Affiches TMDB'),
              subLabel: Text(ref.watch(tmdbApiKeyProvider).valueOrNull != null
                  ? 'Clé enregistrée : toutes les affiches au partage d\'une séance'
                  : 'Facultatif : toutes les affiches d\'un film hors bibliothèque'),
              onTap: () => showTmdbKeyDialog(context),
            ),
          ],
        ),
        if (user?.seerrCredentials?.isConfigured ?? false)
          ...settingsListGroup(
            context,
            const SettingsLabelDivider(label: 'Prochainement'),
            [
              SettingsListTileCheckbox(
                label: const Text(UpcomingStrings.settingsTitle),
                subLabel: const Text(UpcomingStrings.settingsDesc),
                value: ref.watch(upcomingProvider.select((s) => s.enabled)),
                onChanged: (value) => ref
                    .read(upcomingProvider.notifier)
                    .setEnabled(value ?? !ref.read(upcomingProvider).enabled),
              ),
              if (ref.watch(upcomingProvider.select((s) => s.enabled)))
                SettingsListTileEnum(
                  label: const Text(UpcomingStrings.regionTitle),
                  current: UpcomingStrings.regionName(
                      ref.watch(upcomingProvider.select((s) => s.settings?.region)) ?? 'FR'),
                  itemBuilder: (context) => [
                    for (final MapEntry(key: code, value: name) in UpcomingStrings.regions.entries)
                      ItemActionButton(
                        label: Text(name),
                        action: () => ref.read(upcomingProvider.notifier).setRegion(code),
                      ),
                  ],
                ),
            ],
          ),
        ...settingsListGroup(
          context,
          null,
          [
            SettingsListTile(
              label: const Text(OnboardingStrings.replay),
              subLabel: const Text(OnboardingStrings.replayHint),
              onTap: () => replayOnboarding(context, ref),
            ),
          ],
        ),
        SettingsOwnerHeader(
          title: serverName.isEmpty ? 'Compte Jellyfin' : 'Compte sur $serverName',
          hint: 'Ce qui dépend du serveur, avec le compte ${user?.name ?? ''}.',
        ),
        ...settingsListGroup(
          context,
          null,
          [
            SettingsListTile(
              label: Text(context.localized.password),
              onTap: () => openPasswordResetDialog(context),
            ),
            SettingsListTile(
              label: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                spacing: 8,
                children: [
                  if (user?.credentials.localUrl?.isNotEmpty == true)
                    Container(
                      width: AppManagementLayout.statusDotSize,
                      height: AppManagementLayout.statusDotSize,
                      decoration: BoxDecoration(
                        color: ref.watch(localConnectionAvailableProvider) ? AppColors.success : AppColors.error,
                        shape: BoxShape.circle,
                      ),
                    ),
                  Text(context.localized.settingsLocalUrlTitle),
                ],
              ),
              subLabel: Text(user?.credentials.localUrl ?? context.localized.none),
              onTap: () {
                openSimpleTextInput(
                  context,
                  user?.credentials.localUrl,
                  (value) => ref.read(userProvider.notifier).setLocalURL(value),
                  context.localized.settingsLocalUrlSetTitle,
                  context.localized.settingsLocalUrlSetDesc,
                );
              },
            ),
            SettingsListTileCheckbox(
              label: const Text(accountIncognitoLabel),
              value: user?.incognitoMode ?? false,
              subLabel: Text(context.localized.incognitoModeDesc),
              onChanged: (value) => ref.read(userProvider.notifier).toggleIncognitoMode(),
            ),
          ],
        ),
        ...settingsListGroup(
          context,
          const SettingsLabelDivider(label: "Seerr"),
          [
            // Avec plusieurs serveurs, il est sur leur page.
            if (servers < 2) const SeerrSettingsTile(),
            if (seerrUser?.canManageRequests ?? false)
              SettingsListTileCheckbox(
                label: Text(context.localized.seerrRequestNotifications),
                value: user?.seerrRequestsEnabled ?? false,
                onChanged: (val) async {
                  final current = ref.read(userProvider);
                  if (current == null || val == null) return;

                  ref.read(userProvider.notifier).userState = current.copyWith(seerrRequestsEnabled: val);

                  if (val) {
                    await NotificationService.requestPermission();
                    await ref.read(updateNotificationsProvider).registerBackgroundTask();
                  } else {
                    await ref.read(updateNotificationsProvider).conditionallyUnregisterBackgroundTask();
                  }
                },
              ),
          ],
        ),
        ...settingsListGroup(
          context,
          SettingsLabelDivider(label: context.localized.subtitles),
          [
            Builder(builder: (context) {
              final anyLanguageLabel = context.localized.anyLanguage;
              final subtitleLanguagePreference =
                  user?.userConfiguration?.subtitleLanguagePreference?.trim().toLowerCase();
              final hasSubtitleLanguagePreference = subtitleLanguagePreference?.isNotEmpty == true;

              final currentCulture = cultures.firstWhereOrNull(
                (e) => e.matchesLanguageCode(subtitleLanguagePreference),
              );

              return SettingsListTileEnum(
                label: Text(context.localized.settingsProfileSubtitleLanguage),
                current: !hasSubtitleLanguagePreference
                    ? anyLanguageLabel
                    : currentCulture?.displayName ?? context.localized.unknown,
                itemBuilder: (context) => [
                  ItemActionButton(
                    selected: !hasSubtitleLanguagePreference,
                    label: Text(anyLanguageLabel),
                    action: () {
                      ref.read(userProvider.notifier).updateSubtitleLanguagePreference(null);
                    },
                  ),
                  ...cultures.map(
                    (e) => ItemActionButton(
                      selected: e.matchesLanguageCode(subtitleLanguagePreference),
                      label: Text(e.displayName ?? e.name ?? context.localized.unknown),
                      action: () {
                        ref.read(userProvider.notifier).updateSubtitleLanguagePreference(
                            e.threeLetterISOLanguageName?.toLowerCase() ?? e.twoLetterISOLanguageName?.toLowerCase());
                      },
                    ),
                  ),
                ],
              );
            }),
            SettingsListTileEnum(
              label: Text(context.localized.settingsProfileSubtitleMode),
              current: user?.userConfiguration?.subtitleMode?.label(context) ?? context.localized.none,
              itemBuilder: (context) => allowedSubModes
                  .map(
                    (mode) => ItemActionButton(
                      selected: user?.userConfiguration?.subtitleMode == mode,
                      label: Text(mode.label(context)),
                      action: () {
                        ref.read(userProvider.notifier).updateSubtitleMode(mode);
                      },
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
        ...settingsListGroup(
          context,
          SettingsLabelDivider(label: context.localized.audio(2)),
          [
            Builder(builder: (context) {
              final anyLanguageLabel = context.localized.anyLanguage;
              final preference = user?.userConfiguration?.audioLanguagePreference?.trim().toLowerCase();
              final culture = cultures.firstWhereOrNull((e) => e.matchesLanguageCode(preference));
              return SettingsListTileEnum(
                label: const Text('Préférence de piste audio'),
                current: preference?.isEmpty ?? true ? anyLanguageLabel : culture?.displayName ?? context.localized.unknown,
                itemBuilder: (context) => [
                  ItemActionButton(selected: preference?.isEmpty ?? true, label: Text(anyLanguageLabel), action: () => ref.read(userProvider.notifier).updateAudioLanguagePreference(null)),
                  ...cultures.map((e) => ItemActionButton(
                    selected: e.matchesLanguageCode(preference),
                    label: Text(e.displayName ?? e.name ?? context.localized.unknown),
                    action: () => ref.read(userProvider.notifier).updateAudioLanguagePreference(e.threeLetterISOLanguageName?.toLowerCase() ?? e.twoLetterISOLanguageName?.toLowerCase()),
                  )),
                ],
              );
            }),
          ],
        ),
        if (ref.watch(supportsNotificationsProvider)) ...[
            ...settingsListGroup(
            context,
            SettingsLabelDivider(label: context.localized.notifications),
            [
              Column(
                children: [
                  SettingsListTileEnum(
                    label: Text(context.localized.updateCheckInterval),
                    subLabel: Text(context.localized.updateCheckIntervalDesc),
                    current: timePickerString(context, clientSettings.updateNotificationsInterval),
                    itemBuilder: (context) {
                      final durations = const [
                        Duration(minutes: 15),
                        Duration(minutes: 30),
                        Duration(hours: 1),
                        Duration(hours: 3),
                        Duration(hours: 6),
                        Duration(hours: 12),
                        Duration(days: 1),
                      ];
                      return durations.map((duration) {
                        return ItemActionButton(
                          label: Text(timePickerString(context, duration)),
                          action: () =>
                              ref.read(clientSettingsProvider.notifier).setUpdateNotificationsInterval(duration),
                        );
                      }).toList();
                    },
                  ),
                  if (lastUpdateAt != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          context.localized.lastUpdateAt(lastUpdateAt, lastUpdateAt),
                          style: AppTypography.meta,
                        ),
                      ),
                    ),
                  SettingsMessageBox(
                    context.localized.notificationsIntervalClientReminder,
                    messageType: MessageType.info,
                  ),
                  if (enabledBatteryOptimization == true)
                    SettingsMessageBox(
                      context.localized.batteryOptimizationDesc,
                      messageType: MessageType.warning,
                      onTap: () async {
                        await BatteryOptimization.openBatteryOptimizationSettings();
                        if (!mounted) return;
                        await checkBatteryOptimization();
                      },
                    ),
                  if (!kIsWeb && Platform.isIOS)
                    SettingsMessageBox(
                      context.localized.notificationTimerIOSWarning,
                      messageType: MessageType.info,
                    ),
                ],
              ),
              SettingsListTileCheckbox(
                label: Text(context.localized.showNewItemNotificationTitle),
                value: user?.updateNotificationsEnabled ?? false,
                onChanged: (val) async {
                  final current = ref.read(userProvider);
                  if (current == null || val == null) return;

                  ref.read(userProvider.notifier).userState = current.copyWith(updateNotificationsEnabled: val);

                  if (val) {
                    await NotificationService.requestPermission();
                    await ref.read(updateNotificationsProvider).registerBackgroundTask();
                  } else {
                    await ref.read(updateNotificationsProvider).conditionallyUnregisterBackgroundTask();
                  }
                },
              ),
              SettingsListTileCheckbox(
                label: Text(context.localized.includeHiddenItems),
                subLabel: Text(context.localized.includeHiddenItemsDesc),
                value: user?.includeHiddenViews ?? false,
                onChanged: user?.updateNotificationsEnabled ?? false
                    ? (val) async {
                        final current = ref.read(userProvider);
                        if (current == null || val == null) return;
                        ref.read(userProvider.notifier).userState = current.copyWith(
                          includeHiddenViews: val,
                        );
                        await ref.read(updateNotificationsProvider).registerBackgroundTask();
                      }
                    : null,
              ),
              if (kDebugMode) ...[
                SettingsListTile(
                  label: const Text('Show notification (debug)'),
                  onTap: () async => await ref.read(updateNotificationsProvider).executeBackgroundTask(),
                ),
                SettingsListTile(
                  label: const Text('Cancel all tasks (debug)'),
                  onTap: () async => await ref.read(updateNotificationsProvider).cancelAllTasks(),
                ),
              ],
            ],
          ),
        ],
        const LibraryOrderEditor(),
      ],
    );
  }
}
