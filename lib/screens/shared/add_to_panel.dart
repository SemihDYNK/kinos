import 'package:flutter/material.dart';

import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/theme/app_icons.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/glass_panel.dart';

/// Une collection ou une liste où ranger des titres. [value] : ils y sont ;
/// null tant qu'on ne le sait pas.
typedef AddToEntry = ({
  String name,
  int? count,
  bool? value,
  VoidCallback onTap
});

/// « Ajouter à… », une page du panneau : une ligne par collection, cochée quand
/// le titre y est, et une première ligne qui en crée une dans la page suivante.
class AddToPanel extends StatelessWidget {
  const AddToPanel({
    required this.title,
    required this.subtitle,
    required this.image,
    required this.newLabel,
    required this.entries,
    required this.loading,
    required this.onCreate,
    super.key,
  });

  final String title;
  final String subtitle;
  final ImageData? image;
  final String newLabel;
  final List<AddToEntry> entries;
  final bool loading;
  final ValueChanged<String> onCreate;

  Future<void> _create(BuildContext context) async {
    final name = await showGlassPanel<String>(context,
        returns: true,
        builder: (_) => NamePage(title: newLabel, accept: 'Créer'));
    if (name != null) onCreate(name);
  }

  @override
  Widget build(BuildContext context) => PanelPage(
        title: title,
        subtitle: subtitle,
        image: image,
        actions: [
          FilledButton(
            onPressed: () {
              GlassPanel.finish(context);
              Navigator.of(context).pop();
            },
            child: const Text('Terminé'),
          ),
        ],
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: AppPanel.listHeight),
          child: ListView(
            shrinkWrap: true,
            children: [
              _Line(
                label: '$newLabel…',
                leading: Icons.add_rounded,
                autofocus: true,
                onTap: () => _create(context),
              ),
              for (final entry in entries)
                Semantics(
                  checked: entry.value ?? false,
                  child: _Line(
                    label: entry.name,
                    detail: switch (entry.count) {
                      null || 0 => null,
                      1 => '1 titre',
                      final n => '$n titres',
                    },
                    checked: entry.value ?? false,
                    onTap: entry.onTap,
                  ),
                ),
              if (loading && entries.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(AppSpacing.md),
                  child: Center(child: CircularProgressIndicator()),
                ),
            ],
          ),
        ),
      );
}

class _Line extends StatelessWidget {
  const _Line(
      {required this.label,
      required this.onTap,
      this.detail,
      this.leading,
      this.checked = false,
      this.autofocus = false});
  final String label;
  final String? detail;
  final IconData? leading;
  final bool checked;
  final bool autofocus;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PanelRow(
        child: Builder(builder: (context) {
          final ink = PanelRow.focusedOf(context)
              ? AppColors.background
              : AppColors.textPrimary;
          return InkWell(
            autofocus: autofocus,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md, vertical: AppSpacing.sm),
              child: Row(children: [
                if (leading != null) ...[
                  Icon(leading, size: AppSpacing.lg, color: ink),
                  const SizedBox(width: AppSpacing.xs),
                ],
                Expanded(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body.copyWith(color: ink)),
                ),
                if (detail != null) ...[
                  const SizedBox(width: AppSpacing.sm),
                  Text(detail!,
                      style: AppTypography.meta
                          .copyWith(color: ink.withValues(alpha: .75))),
                ],
                const SizedBox(width: AppSpacing.sm),
                SizedBox.square(
                  dimension: AppSpacing.lg,
                  child: checked
                      ? Icon(AppIcons.watched, size: AppSpacing.lg, color: ink)
                      : null,
                ),
              ]),
            ),
          );
        }),
      );
}

/// Une page du panneau qui demande un nom, et le rend. [emptyHint] : laissé
/// vide, le nom redevient celui-là.
class NamePage extends StatefulWidget {
  const NamePage(
      {required this.title,
      required this.accept,
      this.initial = '',
      this.emptyHint,
      super.key});
  final String title;
  final String accept;
  final String initial;
  final String? emptyHint;

  @override
  State<NamePage> createState() => _NamePageState();
}

class _NamePageState extends State<NamePage> {
  late final _name = TextEditingController(text: widget.initial)
    ..selection =
        TextSelection(baseOffset: 0, extentOffset: widget.initial.length);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool _valid(String name) =>
      name.trim().isNotEmpty || widget.emptyHint != null;

  void _done() {
    final name = _name.text.trim();
    if (_valid(name)) Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) => PanelPage(
        title: widget.title,
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.localized.cancel),
          ),
          ValueListenableBuilder(
            valueListenable: _name,
            builder: (_, value, __) => FilledButton(
              onPressed: _valid(value.text) ? _done : null,
              child: Text(widget.accept),
            ),
          ),
        ],
        child: TextField(
          controller: _name,
          autofocus: true,
          onSubmitted: (_) => _done(),
          decoration:
              InputDecoration(labelText: 'Nom', hintText: widget.emptyHint),
        ),
      );
}
