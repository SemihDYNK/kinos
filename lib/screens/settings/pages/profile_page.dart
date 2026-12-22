import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/account_model.dart';
import 'package:kinos/onboarding/onboarding_gate.dart';
import 'package:kinos/profiles/profile_photo_dialog.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_linker.dart';
import 'package:kinos/providers/arguments_provider.dart';
import 'package:kinos/providers/incognito_mode_provider.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/screens/settings/quick_connect_window.dart';
import 'package:kinos/screens/settings/rows/setting_options.dart';
import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/screens/settings/rows/settings_body.dart';
import 'package:kinos/screens/settings/rows/settings_page.dart';
import 'package:kinos/screens/settings/widgets/password_reset_dialog.dart';
import 'package:kinos/screens/shared/add_to_panel.dart';
import 'package:kinos/screens/shared/authenticate_button_options.dart';
import 'package:kinos/screens/shared/user_icon.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/window_actions.dart';
import 'package:kinos/widgets/navigation_scaffold/components/profile_menu.dart';
import 'package:kinos/widgets/shared/glass_panel.dart';

@RoutePage()
class ProfileSettingsPage extends StatelessWidget {
  const ProfileSettingsPage({super.key});

  @override
  Widget build(BuildContext context) =>
      const SettingsBody(SettingsPage.profile);
}

const _lockDelays = [
  Duration(seconds: 30),
  Duration(minutes: 1),
  Duration(minutes: 5),
  Duration(minutes: 15),
  Duration(minutes: 30),
  Duration(hours: 1),
];

enum _Incognito {
  off('Non'),
  server('Sur ce serveur'),
  everywhere('Partout');

  const _Incognito(this.label);
  final String label;
}

List<SettingsSection> profileSections(BuildContext context, WidgetRef ref) {
  final l10n = context.localized;
  final user = ref.watch(userProvider);
  final quickConnect =
      user?.serverConfiguration?.quickConnectAvailable ?? false;
  final timeOut =
      ref.watch(clientSettingsProvider.select((value) => value.timeOut));
  final locks = ref.watch(availableLocksProvider).valueOrNull ??
      {if (user != null) user.authMethod};
  final incognito = ref.watch(incognitoModeProvider)
      ? _Incognito.everywhere
      : user?.incognitoMode ?? false
          ? _Incognito.server
          : _Incognito.off;

  void setIncognito(_Incognito value) {
    ref.read(incognitoModeProvider.notifier).state =
        value == _Incognito.everywhere;
    final onServer = ref.read(userProvider)?.incognitoMode ?? false;
    if (onServer != (value == _Incognito.server)) {
      ref.read(userProvider.notifier).toggleIncognitoMode();
    }
  }

  String lockDelay(Duration? delay) => delay == null
      ? l10n.never
      : delay <= Duration.zero
          ? l10n.immediately
          : shortDuration(delay);

  void setLock(AccountModel changed) =>
      ref.read(serverLinkerProvider).setLock(changed);

  return [
    SettingsSection('', wide: true, replacesTitle: true, [
      const SettingRow.block(
        label: 'Photo et nom du profil',
        words: 'avatar image renommer pseudo tickets',
        child: _ProfileHeader(),
      ),
    ]),
    SettingsSection('Confidentialité', [
      SettingRow.choice(
        label: 'Incognito',
        hint: "Rien de ce que vous regardez n'est gardé",
        words: 'privé historique ${l10n.incognitoModeGlobal} '
            '${l10n.incognitoModeDesc}',
        options: [
          for (final value in _Incognito.values)
            SettingOption(value.label, () => setIncognito(value),
                selected: value == incognito),
        ],
      ),
      if (user != null)
        SettingRow.choice(
          label: 'Verrou de Kinos',
          words: '${l10n.settingSecurityApplockTitle} code sécurité biométrie',
          options: [
            for (final method in locks)
              SettingOption(method.name(context),
                  () => applyLock(context, user, method, setLock),
                  selected: method == user.authMethod),
          ],
        ),
      if (user != null && user.authMethod.shouldLock)
        SettingRow.toggle(
          label: l10n.profileSettingsOpenAuthAtLaunch,
          words: 'verrou sécurité',
          on: user.askForAuthOnLaunch,
          onChanged: (value) =>
              setLock(user.copyWith(askForAuthOnLaunch: value)),
        ),
      SettingRow.choice(
        label: 'Verrouiller après',
        words: '${l10n.lockscreen} ${l10n.timeOut}',
        value: lockDelay(timeOut),
        options: [
          for (final delay in [
            null,
            ...{..._lockDelays, if (timeOut != null) timeOut}.toList()..sort(),
          ])
            SettingOption(
                lockDelay(delay),
                () =>
                    ref.read(clientSettingsProvider.notifier).setTimeOut(delay),
                selected: delay == timeOut),
        ],
      ),
    ]),
    SettingsSection('Compte', [
      SettingRow(
        label: l10n.password,
        words: 'changer sécurité',
        onTap: () => openPasswordResetDialog(context),
      ),
      if (quickConnect)
        SettingRow(
          label: l10n.settingsQuickConnectTitle,
          hint: 'Autoriser un autre appareil avec un code',
          onTap: () => openQuickConnectDialog(context),
        ),
      SettingRow(
        label: l10n.switchUser,
        onTap: () => switchProfile(context, ref),
      ),
      if (ref.watch(argumentsStateProvider.select((value) => value.htpcMode)))
        SettingRow(
          label: l10n.exitKinosTitle,
          onTap: () async {
            final desktop = AdaptiveLayout.of(context).isDesktop;
            final leave = await confirmInPanel(context,
                title: l10n.exitKinosTitle,
                body: l10n.exitKinosDesc,
                accept: l10n.close);
            if (!leave || !context.mounted) return;
            desktop ? await quitApplication(context) : SystemNavigator.pop();
          },
        ),
      SettingRow(
        label: l10n.logout,
        danger: true,
        onTap: () => _signOut(context, ref),
      ),
    ]),
    SettingsSection('Aide', [
      SettingRow(
        label: 'Revoir les premiers pas',
        hint: 'Apparence, lecture et services',
        words: 'tutoriel aide',
        onTap: () => replayOnboarding(context, ref),
      ),
    ]),
  ];
}

Future<void> _signOut(BuildContext context, WidgetRef ref) async {
  final router = context.router;
  final user = ref.read(profileUserProvider);
  final servers = ref.read(currentProfileProvider)?.servers.length ?? 1;
  final leave = await confirmInPanel(
    context,
    title: context.localized.logoutUserPopupTitle(user?.name ?? ''),
    body: servers > 1
        ? 'Kinos oublie ce profil et ses $servers serveurs sur cet appareil. '
            'Le journal reste et revient à la prochaine connexion.'
        : context.localized.logoutUserPopupContent(
            user?.name ?? '', user?.credentials.url ?? ''),
    accept: context.localized.logout,
    danger: true,
  );
  if (!leave) return;
  await ref.read(serverLinkerProvider).signOutProfile();
  router.replaceAll([LoginRoute()]);
}

/// La photo et le nom de la personne, dans une lueur douce.
class _ProfileHeader extends ConsumerWidget {
  const _ProfileHeader();

  Future<void> _rename(BuildContext context, WidgetRef ref) async {
    final profile = ref.read(currentProfileProvider);
    if (profile == null) return;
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
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(profileUserProvider);
    Widget button(String label, VoidCallback? onTap) => FocusRing(
          borderRadius: AppMaterial.pill,
          onActivate: onTap,
          child: ExcludeFocus(
              child: OutlinedButton(onPressed: onTap, child: Text(label))),
        );
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: AppSettings.rowPadding.left),
      child: Wrap(
        spacing: AppSpacing.lg,
        runSpacing: AppSpacing.md,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox.square(
            dimension: AppSettings.photoSize,
            child: UserIcon(
              user: user,
              size: const Size.square(AppSettings.photoSize),
              cornerRadius: AppSettings.photoSize / 2,
              labelStyle: AppTypography.display,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(user?.name ?? '', style: AppSettings.title),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    button('Changer la photo',
                        () => showProfilePhotoDialog(context)),
                    button(
                        'Renommer',
                        ref.watch(currentProfileProvider) == null
                            ? null
                            : () => _rename(context, ref)),
                  ]),
            ],
          ),
        ],
      ),
    );
  }
}
