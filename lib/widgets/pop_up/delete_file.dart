import 'package:flutter/material.dart';

import 'package:chopper/chopper.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/api_result.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/glass_panel.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';

/// Ce qui est effacé, pour qui, et ce qui reste.
String deleteConsequence(KinosItemType type) => switch (type) {
      KinosItemType.boxset =>
        'La collection disparaît du serveur, pour tous les comptes. Ses titres restent.',
      KinosItemType.playlist =>
        'La liste disparaît du serveur. Ses titres restent.',
      KinosItemType.series =>
        'Toute la série et ses fichiers sont effacés du serveur, pour tous les comptes. Vos séances et vos notes restent dans le journal.',
      KinosItemType.season =>
        'Toute la saison et ses fichiers sont effacés du serveur, pour tous les comptes. Vos séances et vos notes restent dans le journal.',
      _ =>
        'Le fichier est effacé du serveur, pour tous les comptes. Vos séances et vos notes restent dans le journal.',
    };

Future<ApiResult<dynamic>?> showDeleteDialog(
    BuildContext context, ItemBaseModel item, WidgetRef ref) async {
  Response<dynamic>? response;
  await showGlassPanel<void>(
    context,
    builder: (_) => _DeletePage(
      item: item,
      onDelete: () async =>
          response = await ref.read(jellyApiProvider).deleteItem(item.id),
    ),
  );
  return response?.apiResult;
}

class _DeletePage extends StatefulWidget {
  const _DeletePage({required this.item, required this.onDelete});
  final ItemBaseModel item;
  final Future<void> Function() onDelete;

  @override
  State<_DeletePage> createState() => _DeletePageState();
}

class _DeletePageState extends State<_DeletePage> {
  bool _busy = false;

  Future<void> _delete() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onDelete();
    } finally {
      if (mounted) {
        GlassPanel.finish(context);
        Navigator.of(context).pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return PanelPage(
      title: context.localized.deleteItem(item.name),
      subtitle: item.type.label(context.localized),
      image: KinosWindow.imageOf(item),
      body: deleteConsequence(item.type),
      actions: [
        OutlinedButton(
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.localized.cancel),
        ),
        OutlinedButton(
          style: PanelPage.dangerStyle,
          onPressed: _busy ? null : _delete,
          child: Text(_busy ? 'Suppression…' : context.localized.delete),
        ),
      ],
    );
  }
}
