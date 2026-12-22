import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/plex/plex_access.dart';
import 'package:kinos/plex/plex_account.dart' show isPlexServer;
import 'package:kinos/profiles/servers/add_server_window.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/opening_server_view.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_linker.dart';
import 'package:kinos/profiles/servers/server_selector.dart';
import 'package:kinos/profiles/servers/servers_screen.dart';
import 'package:kinos/providers/connectivity_provider.dart';
import 'package:kinos/providers/seerr_user_provider.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';
import 'package:kinos/providers/update_notifications_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/screens/settings/rows/setting_options.dart';
import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/screens/settings/rows/settings_body.dart';
import 'package:kinos/screens/settings/rows/settings_page.dart';
import 'package:kinos/screens/settings/widgets/seerr_connection_dialog.dart';
import 'package:kinos/screens/shared/input_fields.dart';
import 'package:kinos/seerr/seerr_models.dart';
import 'package:kinos/services/battery_optimization.dart';
import 'package:kinos/services/notification_service.dart';
import 'package:kinos/stats/other_servers_backfill.dart';
import 'package:kinos/util/localization_helper.dart';

/// Les serveurs du profil : les ouvrir, les nommer, en ajouter.
@RoutePage()
class ServersSettingsPage extends ConsumerStatefulWidget {
  const ServersSettingsPage({super.key});

  @override
  ConsumerState<ServersSettingsPage> createState() =>
      _ServersSettingsPageState();
}

class _ServersSettingsPageState extends ConsumerState<ServersSettingsPage>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  /// Au retour des réglages d'Android, la restriction a pu être levée.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(_batteryRestrictedProvider);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      const SettingsBody(SettingsPage.servers);
}

/// Android met Kinos en veille : les nouveautés peuvent ne pas arriver.
final _batteryRestrictedProvider = FutureProvider.autoDispose<bool>(
    (ref) async =>
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        !await BatteryOptimization.isIgnoringBatteryOptimizations());

const _intervals = [
  Duration(minutes: 15),
  Duration(minutes: 30),
  Duration(hours: 1),
  Duration(hours: 3),
  Duration(hours: 6),
  Duration(hours: 12),
  Duration(days: 1),
];

List<SettingsSection> serversSections(BuildContext context, WidgetRef ref) {
  final l10n = context.localized;
  final profile = ref.watch(currentProfileProvider);
  final servers = profile?.servers ?? const <ProfileServer>[];
  final open = ref.watch(openServerProvider);
  final user = ref.watch(userProvider);
  final accounts = ref.watch(profileAccountsProvider);
  final dates = ref.watch(serverReadDatesProvider).valueOrNull ?? const {};
  final several = servers.length > 1;
  final localUrl = user?.credentials.localUrl ?? '';
  final (seerrLinked, seerrStatus) = _seerr(context, ref);

  String detail(ProfileServer server) {
    final account = accounts.valueOrNull?.where(server.matches).firstOrNull;
    if (accounts.hasValue && (account?.credentials.token ?? '').isEmpty) {
      return "N'est plus connecté sur cet appareil : retirez-le, puis "
          'ajoutez-le de nouveau';
    }
    final access = ref.watch(plexAccessProvider(server.serverId));
    return [
      if (access != PlexAccess.ok) access.message,
      isPlexServer(server.serverId) ? 'Plex' : 'Jellyfin',
      if (account != null) 'compte ${account.name}',
      if (server != open)
        readSince(dates[profile!.serverKey(server.serverId)], DateTime.now())
            .toLowerCase(),
      if (several && (account?.seerrCredentials?.isConfigured ?? false))
        'Seerr connecté',
    ].join(', ');
  }

  SettingRow server(ProfileServer server) {
    final isOpen = server == open;
    final reconnect =
        ref.watch(plexAccessProvider(server.serverId)) == PlexAccess.reconnect;
    if (!several) {
      return SettingRow(
        key: ValueKey('${server.serverId}:${server.userId}'),
        label: server.label,
        hint: detail(server),
        words: 'serveur jellyfin plex',
        value: isOpen ? 'Ouvert' : null,
        dot: isOpen,
        onTap: reconnect ? () => reconnectServer(context, ref, server) : null,
      );
    }
    return SettingRow.choice(
      key: ValueKey('${server.serverId}:${server.userId}'),
      label: server.label,
      hint: detail(server),
      words: 'serveur jellyfin plex',
      value: isOpen ? 'Ouvert' : '',
      dot: isOpen,
      options: [
        if (reconnect)
          SettingOption(
              'Reconnecter', () => reconnectServer(context, ref, server)),
        if (!isOpen)
          SettingOption(
              'Ouvrir ce serveur', () => openServer(context, ref, server)),
        SettingOption(
            'Renommer',
            () => openSimpleTextInput(
                  context,
                  server.label,
                  (value) =>
                      ref.read(serverLinkerProvider).rename(server, value),
                  'Nom du serveur',
                  'Vide, il reprend le nom donné par le serveur.',
                  keyboardType: TextInputType.text,
                  placeHolder: server.label,
                )),
        SettingOption(
            'Retirer', () => showRemoveServer(context, server, isOpen: isOpen)),
      ],
    );
  }

  return [
    SettingsSection(
      'Vos serveurs',
      note: 'Vos films viennent du serveur ouvert. Votre journal, vos notes '
          'et vos statistiques réunissent tous vos serveurs.',
      [
        for (final entry in servers) server(entry),
        SettingRow(
          label: 'Ajouter un serveur',
          words: 'jellyfin plex relier ami',
          onTap: () => showAddServerWindow(context),
        ),
      ],
    ),
    SettingsSection(open?.label ?? 'Serveur ouvert', [
      SettingRow(
        label: 'Adresse à la maison',
        hint: 'Utilisée sur votre réseau, plus rapide',
        words: '${l10n.settingsLocalUrlTitle} locale réseau',
        value: localUrl.isEmpty ? l10n.none : localUrl,
        dot: localUrl.isEmpty
            ? null
            : ref.watch(localConnectionAvailableProvider),
        onTap: () => openSimpleTextInput(
          context,
          user?.credentials.localUrl,
          (value) => ref.read(userProvider.notifier).setLocalURL(value),
          l10n.settingsLocalUrlSetTitle,
          l10n.settingsLocalUrlSetDesc,
        ),
      ),
      SettingRow(
        label: l10n.seerr,
        hint: 'Demander des films et des séries',
        words: 'demandes overseerr jellyseerr',
        value: seerrStatus,
        dot: seerrLinked,
        onTap: () => showSeerrConnectionDialog(context),
      ),
      if (user?.policy?.isAdministrator ?? false)
        SettingRow(
          label: 'Administrer ce serveur',
          hint: 'Utilisateurs, bibliothèques, activité',
          words: l10n.controlPanel,
          onTap: () => const ControlPanelSelectionRoute().navigate(context),
        ),
    ]),
    ..._notifications(context, ref),
  ];
}

/// La connexion à Seerr du serveur ouvert : reliée ou non, et son état.
(bool, String) _seerr(BuildContext context, WidgetRef ref) {
  final l10n = context.localized;
  final credentials =
      ref.watch(userProvider.select((user) => user?.seerrCredentials));
  if (credentials == null || credentials.serverUrl.isEmpty) {
    return (false, l10n.seerrNotConfigured);
  }
  if (credentials.sessionCookie.isEmpty && credentials.apiKey.isEmpty) {
    return (false, l10n.none);
  }
  final user = ref.watch(seerrUserProvider);
  if (user == null) return (false, l10n.seerrLoadingUser);
  return (
    true,
    user.displayName ?? user.username ?? user.email ?? l10n.seerrUnknownUser
  );
}

List<SettingsSection> _notifications(BuildContext context, WidgetRef ref) {
  final l10n = context.localized;
  final user = ref.watch(userProvider);
  final supported = ref.watch(supportsNotificationsProvider);
  final managesSeerr = ref.watch(seerrUserProvider)?.canManageRequests ?? false;
  final updates = ref.read(updateNotificationsProvider);

  /// Une notification allumée demande la permission et la tâche de fond.
  Future<void> change(bool on, void Function() save) async {
    save();
    if (on) {
      await NotificationService.requestPermission();
      await updates.registerBackgroundTask();
    } else {
      await updates.conditionallyUnregisterBackgroundTask();
    }
  }

  final requests = SettingRow.toggle(
    label: 'Nouvelles demandes Seerr',
    words: '${l10n.seerrRequestNotifications} notifications',
    on: user?.seerrRequestsEnabled ?? false,
    onChanged: (value) => change(value, () {
      final current = ref.read(userProvider);
      if (current == null) return;
      ref.read(userProvider.notifier).userState =
          current.copyWith(seerrRequestsEnabled: value);
    }),
  );
  if (!supported) {
    return [
      if (managesSeerr) SettingsSection(l10n.notifications, [requests])
    ];
  }

  final last = ref.watch(notificationsProvider).updatedAt;
  final interval = ref.watch(clientSettingsProvider
      .select((value) => value.updateNotificationsInterval));
  return [
    SettingsSection(
      l10n.notifications,
      note: [
        l10n.notificationsIntervalClientReminder,
        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS)
          l10n.notificationTimerIOSWarning,
        if (last != null) l10n.lastUpdateAt(last, last),
      ].join('\n'),
      [
        SettingRow.choice(
          label: 'Chercher des nouveautés',
          words: '${l10n.updateCheckInterval} ${l10n.updateCheckIntervalDesc}',
          value: everyDuration(interval),
          options: valueOptions(
              {..._intervals, interval},
              interval,
              everyDuration,
              ref
                  .read(clientSettingsProvider.notifier)
                  .setUpdateNotificationsInterval),
        ),
        SettingRow.toggle(
          label: 'Nouveaux titres sur le serveur',
          words: '${l10n.showNewItemNotificationTitle} notifications',
          on: user?.updateNotificationsEnabled ?? false,
          onChanged: (value) => change(value, () {
            final current = ref.read(userProvider);
            if (current == null) return;
            ref.read(userProvider.notifier).userState =
                current.copyWith(updateNotificationsEnabled: value);
          }),
        ),
        if (user?.updateNotificationsEnabled ?? false)
          SettingRow.toggle(
            label: l10n.includeHiddenItems,
            hint: l10n.includeHiddenItemsDesc,
            words: 'notifications',
            on: user?.includeHiddenViews ?? false,
            onChanged: (value) async {
              final current = ref.read(userProvider);
              if (current == null) return;
              ref.read(userProvider.notifier).userState =
                  current.copyWith(includeHiddenViews: value);
              await updates.registerBackgroundTask();
            },
          ),
        if (managesSeerr) requests,
        if (ref.watch(_batteryRestrictedProvider).valueOrNull ?? false)
          SettingRow(
            label: 'Laisser Kinos actif en arrière-plan',
            hint: l10n.batteryOptimizationDesc,
            onTap: () async {
              await BatteryOptimization.openBatteryOptimizationSettings();
              ref.invalidate(_batteryRestrictedProvider);
            },
          ),
        if (kDebugMode) ...[
          SettingRow(
              label: 'Show notification (debug)',
              onTap: updates.executeBackgroundTask),
          SettingRow(
              label: 'Cancel all tasks (debug)', onTap: updates.cancelAllTasks),
        ],
      ],
    ),
  ];
}
