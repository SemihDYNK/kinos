import 'package:kinos/widgets/shared/kinos_window.dart';
import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/arr/models/arr_credentials.dart';
import 'package:kinos/arr/models/arr_service.dart';
import 'package:kinos/arr/models/qbittorrent_credentials.dart';
import 'package:kinos/arr/providers/arr_providers.dart';
import 'package:kinos/arr/providers/qbittorrent_providers.dart';
import 'package:kinos/arr/services/arr_api_client.dart';
import 'package:kinos/arr/services/qbittorrent_api_client.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/theme/app_theme.dart';

/// La connexion à un service (adresse, clé, test), partagée par la page des
/// réglages et le tutoriel de premier démarrage.
class ArrServiceSettingsCard extends ConsumerStatefulWidget {
  final ArrService service;

  const ArrServiceSettingsCard({required this.service, super.key});

  @override
  ConsumerState<ArrServiceSettingsCard> createState() =>
      _ArrServiceSettingsCardState();
}

class _ArrServiceSettingsCardState
    extends ConsumerState<ArrServiceSettingsCard> {
  final _urlController = TextEditingController();
  final _apiKeyController = TextEditingController();
  bool _seeded = false;
  bool _testing = false;
  ArrConnectionResult? _testResult;
  bool _saving = false;

  @override
  void dispose() {
    _urlController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  void _seed(ArrCredentials credentials) {
    if (_seeded) return;
    _seeded = true;
    _urlController.text = credentials.baseUrl;
    _apiKeyController.text = credentials.apiKey;
  }

  ArrApiClient _buildClient() => switch (widget.service) {
        ArrService.radarr => RadarrApiClient(
            baseUrl: _urlController.text.trim(),
            apiKey: _apiKeyController.text.trim(),
          ),
        ArrService.sonarr => SonarrApiClient(
            baseUrl: _urlController.text.trim(),
            apiKey: _apiKeyController.text.trim(),
          ),
      };

  Future<void> _testConnection() async {
    setState(() {
      _testing = true;
      _testResult = null;
    });
    final client = _buildClient();
    try {
      final result = await client.testConnection();
      if (!mounted) return;
      setState(() {
        _testResult = result;
        _testing = false;
      });
    } finally {
      client.close();
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final credentials = ArrCredentials(
      baseUrl: _urlController.text.trim(),
      apiKey: _apiKeyController.text.trim(),
    );
    await ref
        .read(arrCredentialsProvider(widget.service).notifier)
        .save(credentials);
    if (!mounted) return;
    setState(() => _saving = false);
    KinosSnack.show('${widget.service.label} enregistré', context: context);
  }

  @override
  Widget build(BuildContext context) {
    // Ne préremplit les champs qu'une fois, à la première lecture réussie
    // du coffre sécurisé (`_seed` est idempotent) — sans quoi chaque
    // reconstruction écraserait ce que l'utilisateur est en train de
    // taper.
    ref.watch(arrCredentialsProvider(widget.service)).whenData(_seed);

    final inWindow = KinosWindow.holds(context);
    return Container(
      padding: inWindow ? EdgeInsets.zero : const EdgeInsets.all(AppSpacing.lg),
      decoration: inWindow
          ? null
          : BoxDecoration(
              color: AppColors.surface,
              borderRadius: AppRadii.cardBorder,
              border: Border.all(color: AppColors.border),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!inWindow) ...[
            Text(widget.service.label,
                style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: AppSpacing.md),
          ],
          _ArrField(
            label: 'URL',
            hint: 'https://radarr.example.com',
            controller: _urlController,
            keyboardType: TextInputType.url,
          ),
          const SizedBox(height: AppSpacing.sm),
          _ArrField(
            label: 'Clé API',
            hint: '',
            controller: _apiKeyController,
            obscure: true,
          ),
          const SizedBox(height: AppSpacing.md),
          // Les deux boutons passent à la ligne dans une carte étroite.
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              FocusRing(
                borderRadius: AppMaterial.pill,
                onActivate: _testing ? null : _testConnection,
                child: ExcludeFocus(
                  child: OutlinedButton(
                    onPressed: _testing ? null : _testConnection,
                    child: _testing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Tester la connexion'),
                  ),
                ),
              ),
              FocusRing(
                borderRadius: AppMaterial.pill,
                onActivate: _saving ? null : _save,
                child: ExcludeFocus(
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    child: const Text('Enregistrer'),
                  ),
                ),
              ),
            ],
          ),
          if (_testResult != null) ...[
            const SizedBox(height: AppSpacing.sm),
            _ArrTestResultLabel(result: _testResult!, service: widget.service),
          ],
        ],
      ),
    );
  }
}

/// La connexion à qBittorrent, dans sa fenêtre.
class QBittorrentSettingsCard extends ConsumerStatefulWidget {
  const QBittorrentSettingsCard({super.key});

  @override
  ConsumerState<QBittorrentSettingsCard> createState() =>
      QBittorrentSettingsCardState();
}

class QBittorrentSettingsCardState
    extends ConsumerState<QBittorrentSettingsCard> {
  final _urlController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _seeded = false;
  bool _testing = false;
  bool? _testResult;
  bool _saving = false;

  @override
  void dispose() {
    _urlController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _seed(QBittorrentCredentials credentials) {
    if (_seeded) return;
    _seeded = true;
    _urlController.text = credentials.baseUrl;
    _usernameController.text = credentials.username;
    _passwordController.text = credentials.password;
  }

  Future<void> _testConnection() async {
    setState(() {
      _testing = true;
      _testResult = null;
    });
    final client = QBittorrentApiClient(
      baseUrl: _urlController.text.trim(),
      username: _usernameController.text.trim(),
      password: _passwordController.text,
    );
    try {
      final result = await client.testConnection();
      if (!mounted) return;
      setState(() {
        _testResult = result;
        _testing = false;
      });
    } finally {
      client.close();
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final credentials = QBittorrentCredentials(
      baseUrl: _urlController.text.trim(),
      username: _usernameController.text.trim(),
      password: _passwordController.text,
    );
    await ref.read(qbittorrentCredentialsProvider.notifier).save(credentials);
    if (!mounted) return;
    setState(() => _saving = false);
    KinosSnack.show('qBittorrent enregistré', context: context);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(qbittorrentCredentialsProvider).whenData(_seed);

    final inWindow = KinosWindow.holds(context);
    return Container(
      padding: inWindow ? EdgeInsets.zero : const EdgeInsets.all(AppSpacing.lg),
      decoration: inWindow
          ? null
          : BoxDecoration(
              color: AppColors.surface,
              borderRadius: AppRadii.cardBorder,
              border: Border.all(color: AppColors.border),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!inWindow) ...[
            Text('qBittorrent',
                style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: AppSpacing.md),
          ],
          _ArrField(
            label: 'URL',
            hint: 'http://localhost:8080',
            controller: _urlController,
            keyboardType: TextInputType.url,
          ),
          const SizedBox(height: AppSpacing.sm),
          _ArrField(
            label: "Nom d'utilisateur",
            hint: '',
            controller: _usernameController,
          ),
          const SizedBox(height: AppSpacing.sm),
          _ArrField(
            label: 'Mot de passe',
            hint: '',
            controller: _passwordController,
            obscure: true,
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              FocusRing(
                borderRadius: AppMaterial.pill,
                onActivate: _testing ? null : _testConnection,
                child: ExcludeFocus(
                  child: OutlinedButton(
                    onPressed: _testing ? null : _testConnection,
                    child: _testing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Tester la connexion'),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              FocusRing(
                borderRadius: AppMaterial.pill,
                onActivate: _saving ? null : _save,
                child: ExcludeFocus(
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    child: const Text('Enregistrer'),
                  ),
                ),
              ),
            ],
          ),
          if (_testResult != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              _testResult!
                  ? 'Connecté à qBittorrent'
                  : "Échec — vérifiez l'URL et les identifiants.",
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: _testResult! ? AppColors.success : AppColors.error,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ArrField extends StatelessWidget {
  final String label;
  final String hint;
  final TextEditingController controller;
  final TextInputType? keyboardType;
  final bool obscure;

  const _ArrField({
    required this.label,
    required this.hint,
    required this.controller,
    this.keyboardType,
    this.obscure = false,
  });

  @override
  Widget build(BuildContext context) {
    if (KinosWindow.holds(context)) {
      return WindowField(
        label: label,
        builder: (decoration) => TextField(
          controller: controller,
          keyboardType: keyboardType,
          obscureText: obscure,
          decoration: decoration.copyWith(hintText: hint.isEmpty ? null : hint),
        ),
      );
    }
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscure,
      style: Theme.of(context)
          .textTheme
          .bodyMedium
          ?.copyWith(color: AppColors.textPrimary),
      cursorColor: AppColors.textPrimary,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint.isEmpty ? null : hint,
        labelStyle: const TextStyle(color: AppColors.textSecondary),
        hintStyle: const TextStyle(color: AppColors.textDisabled),
        filled: true,
        fillColor: AppColors.surfaceHigh,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.sm,
        ),
        border: const OutlineInputBorder(
          borderRadius: AppRadii.controlBorder,
          borderSide: BorderSide(color: AppColors.border),
        ),
        enabledBorder: const OutlineInputBorder(
          borderRadius: AppRadii.controlBorder,
          borderSide: BorderSide(color: AppColors.border),
        ),
        focusedBorder: const OutlineInputBorder(
          borderRadius: AppRadii.controlBorder,
          borderSide: BorderSide(color: AppColors.focus),
        ),
      ),
    );
  }
}

class _ArrTestResultLabel extends StatelessWidget {
  final ArrConnectionResult result;
  final ArrService service;

  const _ArrTestResultLabel({required this.result, required this.service});

  String _errorMessage(ArrConnectionFailed failure) {
    final base = switch (failure.error) {
      ArrApiError.unreachable => 'Serveur injoignable.',
      ArrApiError.unauthorized => 'Clé API invalide.',
      ArrApiError.notFound => "Route introuvable — vérifiez l'URL.",
      ArrApiError.serverError => 'Le serveur a répondu une erreur.',
      ArrApiError.invalidResponse => 'Réponse inattendue.',
    };
    return failure.detail == null ? base : '$base ${failure.detail}';
  }

  @override
  Widget build(BuildContext context) {
    final (message, color) = switch (result) {
      ArrConnectionOk(:final version) => (
          'Connecté — ${service.label} v$version',
          AppColors.success
        ),
      ArrConnectionFailed failure => (_errorMessage(failure), AppColors.error),
    };
    return Text(
      message,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color),
    );
  }
}
