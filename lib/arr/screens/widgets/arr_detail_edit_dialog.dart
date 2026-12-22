import 'package:flutter/material.dart';

import 'package:kinos/arr/models/arr_media_detail.dart';
import 'package:kinos/screens/seerr/widgets/seerr_config_selector.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/item_actions.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';

/// Résultat de [showArrDetailEditDialog] — `null` si annulé.
typedef ArrDetailEditResult = ({
  bool monitored,
  int qualityProfileId,
  String rootFolderPath,
});

/// Modifier profil de qualité / dossier racine / surveillance — les trois
/// champs cités par la fiche détail (cf. CLAUDE.md § Arr, cette fiche).
/// Une ligne par réglage, sa liste s'ouvre dessous, comme pour une demande.
Future<ArrDetailEditResult?> showArrDetailEditDialog(
  BuildContext context, {
  required ArrDetailEntry entry,
  required List<ArrQualityProfile> qualityProfiles,
  required List<ArrRootFolder> rootFolders,
}) {
  return showKinosWindow<ArrDetailEditResult>(
    context,
    builder: (context) => _ArrDetailEditDialog(
      entry: entry,
      qualityProfiles: qualityProfiles,
      rootFolders: rootFolders,
    ),
  );
}

class _ArrDetailEditDialog extends StatefulWidget {
  final ArrDetailEntry entry;
  final List<ArrQualityProfile> qualityProfiles;
  final List<ArrRootFolder> rootFolders;

  const _ArrDetailEditDialog({
    required this.entry,
    required this.qualityProfiles,
    required this.rootFolders,
  });

  @override
  State<_ArrDetailEditDialog> createState() => _ArrDetailEditDialogState();
}

class _ArrDetailEditDialogState extends State<_ArrDetailEditDialog> {
  late bool _monitored = widget.entry.monitored;
  late int _qualityProfileId = widget.entry.qualityProfileId;
  late String _rootFolderPath = widget.entry.rootFolderPath ?? '';

  String _profileLabel(int id) => widget.qualityProfiles
      .firstWhere((p) => p.id == id,
          orElse: () => const ArrQualityProfile(id: 0, name: 'Inconnu'))
      .name;

  @override
  Widget build(BuildContext context) {
    return KinosWindow(
      title: widget.entry.title,
      kind: 'Modifier',
      width: AppPanel.width,
      scrolls: true,
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop((
            monitored: _monitored,
            qualityProfileId: _qualityProfileId,
            rootFolderPath: _rootFolderPath,
          )),
          child: const Text('Enregistrer'),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.xs,
        children: [
          if (widget.qualityProfiles.isNotEmpty)
            SeerrOptionRow(
              label: 'Qualité',
              value: _profileLabel(_qualityProfileId),
              itemBuilder: (_) => [
                for (final profile in widget.qualityProfiles)
                  ItemActionButton(
                    label: Text(profile.name),
                    selected: profile.id == _qualityProfileId,
                    action: () =>
                        setState(() => _qualityProfileId = profile.id),
                  ),
              ],
            ),
          if (widget.rootFolders.isNotEmpty)
            SeerrOptionRow(
              label: 'Dossier',
              value: _rootFolderPath.isEmpty ? '—' : _rootFolderPath,
              itemBuilder: (_) => [
                for (final folder in widget.rootFolders)
                  ItemActionButton(
                    label: Text(folder.path),
                    selected: folder.path == _rootFolderPath,
                    action: () => setState(() => _rootFolderPath = folder.path),
                  ),
              ],
            ),
          KinosCheckRow(
            label: 'Surveillé',
            value: _monitored,
            onTap: () => setState(() => _monitored = !_monitored),
          ),
        ],
      ),
    );
  }
}
