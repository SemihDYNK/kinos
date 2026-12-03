import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/information_model.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/providers/items/information_provider.dart';
import 'package:kinos/screens/shared/adaptive_dialog.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/clipboard_helper.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/glass_button.dart' show glassIconButtonStyle;
import 'package:kinos/widgets/shared/kinos_window.dart';

Future<void> showInfoScreen(BuildContext context, ItemBaseModel item) async {
  return showDialogAdaptive(
    context: context,
    builder: (context) => ItemInfoScreen(
      item: item,
    ),
  );
}

class ItemInfoScreen extends ConsumerStatefulWidget {
  final ItemBaseModel item;
  const ItemInfoScreen({required this.item, super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => ItemInfoScreenState();
}

class ItemInfoScreenState extends ConsumerState<ItemInfoScreen> {
  AutoDisposeStateNotifierProvider<InformationNotifier, InformationProviderModel> get provider =>
      informationProvider(widget.item.id);

  @override
  void initState() {
    super.initState();
    Future.microtask(
        () => ref.read(provider.notifier).getItemInformation(widget.item));
  }

  @override
  Widget build(BuildContext context) {
    final info = ref.watch(provider);
    final model = info.model;
    final groups = [
      ('Vidéo', model?.videoStreams ?? const <Map<String, dynamic>>[]),
      ('Audio', model?.audioStreams ?? const <Map<String, dynamic>>[]),
      ('Sous-titres', model?.subStreams ?? const <Map<String, dynamic>>[]),
    ].where((group) => group.$2.isNotEmpty).toList();

    return KinosWindow(
      kind: 'Informations du fichier',
      title: widget.item.name,
      width: AppWindow.wideWidth,
      hints: const [KeyHint('Échap', 'fermer')],
      actions: [
        OutlinedButton(
          onPressed: model == null
              ? null
              : () => context.copyToClipboard(model.toString()),
          child: const Text('Copier tout'),
        ),
        OutlinedButton(
          onPressed: () =>
              ref.read(provider.notifier).getItemInformation(widget.item),
          child: Text(context.localized.refresh),
        ),
        FilledButton(
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.localized.close),
        ),
      ],
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (info.loading) const LinearProgressIndicator(),
            if (model != null) ...[
              _lines(model.baseInformation),
              const SizedBox(height: AppSpacing.md),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= AppWindow.width
                      ? groups.length.clamp(1, 3)
                      : 1;
                  final width = (constraints.maxWidth -
                          AppSpacing.lg * (columns - 1)) /
                      columns;
                  return Wrap(
                    spacing: AppSpacing.lg,
                    runSpacing: AppSpacing.lg,
                    children: [
                      for (final (label, streams) in groups)
                        SizedBox(width: width, child: _group(label, streams)),
                    ],
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _group(String label, List<Map<String, dynamic>> streams) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(),
          const SizedBox(height: AppSpacing.sm),
          Text(label, style: AppTypography.sectionTitle),
          for (final stream in streams) ...[
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                style: glassIconButtonStyle,
                tooltip: 'Copier cette piste',
                onPressed: () => context
                    .copyToClipboard(InformationModel.mapToString(stream)),
                icon: const Icon(Icons.copy_all_rounded),
              ),
            ),
            _lines(stream),
          ],
        ],
      );

  Widget _lines(Map<String, dynamic> map) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final entry in map.entries)
            if (entry.value != null)
              Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(entry.key, style: AppTypography.meta),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: SelectableText(
                        entry.value.toString(),
                        textAlign: TextAlign.end,
                        style: AppTypography.cardTitle,
                      ),
                    ),
                  ],
                ),
              ),
        ],
      );
}
