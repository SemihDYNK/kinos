import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/providers/edit_item_provider.dart';
import 'package:kinos/providers/server_capabilities_provider.dart';
import 'package:kinos/screens/metadata/edit_screens/edit_fields.dart';
import 'package:kinos/screens/metadata/edit_screens/edit_image_content.dart';
import 'package:kinos/screens/shared/adaptive_dialog.dart';
import 'package:kinos/screens/shared/animated_fade_size.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/refresh_state.dart';
import 'package:kinos/widgets/shared/glass_button.dart' show glassIconButtonStyle;
import 'package:kinos/widgets/shared/kinos_window.dart';

enum MetaEditOptions {
  general,
  primary,
  logo,
  thumb,
  backdrops,
  advanced;

  const MetaEditOptions();

  String label(BuildContext context) => switch (this) {
        MetaEditOptions.general => context.localized.general,
        MetaEditOptions.primary => context.localized.primary,
        MetaEditOptions.logo => context.localized.logo(1),
        MetaEditOptions.thumb => 'Vignette',
        MetaEditOptions.backdrops => context.localized.backdrop(1),
        MetaEditOptions.advanced => context.localized.advanced
      };
}

Future<ItemBaseModel?> showEditItemPopup(
  BuildContext context,
  String itemId, {
  Set<MetaEditOptions> options = const {
    MetaEditOptions.general,
    MetaEditOptions.primary,
    MetaEditOptions.logo,
    MetaEditOptions.thumb,
    MetaEditOptions.backdrops,
    MetaEditOptions.advanced,
  },
}) async {
  ItemBaseModel? updatedItem;
  var shouldRefresh = false;
  await showDialogAdaptive(
    context: context,
    builder: (context) {
      return EditDialogSwitcher(
        id: itemId,
        itemUpdated: (newItem) => updatedItem = newItem,
        refreshOnClose: (refresh) => shouldRefresh = refresh,
        options: options,
      );
    },
  );
  if (shouldRefresh == true) {
    context.refreshData();
  }
  return updatedItem;
}

class EditDialogSwitcher extends ConsumerStatefulWidget {
  final String id;
  final Function(ItemBaseModel? newItem) itemUpdated;
  final Function(bool refresh) refreshOnClose;
  final Set<MetaEditOptions> options;

  const EditDialogSwitcher({
    required this.id,
    required this.itemUpdated,
    required this.refreshOnClose,
    required this.options,
    super.key,
  });

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _EditDialogSwitcherState();
}

class _EditDialogSwitcherState extends ConsumerState<EditDialogSwitcher> with TickerProviderStateMixin {
  Future<void> refreshEditor() async {
    return ref.read(editItemProvider.notifier).fetchInformation(widget.id);
  }

  int selectedTabIndex = 0;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => refreshEditor());
  }

  @override
  Widget build(BuildContext context) {
    final currentItem = ref.watch(editItemProvider.select((value) => value.item));
    final saving = ref.watch(editItemProvider.select((value) => value.saving));
    final state = ref.watch(editItemProvider).editedJson;
    final generalFields = ref.watch(editItemProvider.notifier).getFields ?? {};
    final advancedFields = ref.watch(editItemProvider.notifier).advancedFields ?? {};

    final plex = ref.watch(serverCapabilitiesProvider).owner;

    Map<MetaEditOptions, Widget> widgets = Map.fromEntries(
      {
        MetaEditOptions.general: EditFields(
            key: const ValueKey(MetaEditOptions.general),
            fields: generalFields,
            json: state),
        MetaEditOptions.primary: const EditImageContent(
            key: ValueKey(ImageType.primary), type: ImageType.primary),
        MetaEditOptions.logo: const EditImageContent(
            key: ValueKey(ImageType.logo), type: ImageType.logo),
        MetaEditOptions.thumb: const EditImageContent(
            key: ValueKey(ImageType.thumb), type: ImageType.thumb),
        MetaEditOptions.backdrops: const EditImageContent(
            key: ValueKey(ImageType.backdrop), type: ImageType.backdrop),
        MetaEditOptions.advanced: EditFields(
            key: const ValueKey(MetaEditOptions.advanced),
            fields: advancedFields,
            json: state),
      }.entries.where((entry) =>
          widget.options.contains(entry.key) &&
          // Plex n'a pas de vignette.
          !(plex && entry.key == MetaEditOptions.thumb)),
    );

    final title = currentItem?.detailedName(context.localized) ??
        currentItem?.name ??
        "";

    Future<void> save() async {
      if (saving) return;
      final response = await KinosSnack.showResponse(
        ref.read(editItemProvider.notifier).saveInformation(widgets.keys.toSet()),
        successTitle: context.localized.metaDataSavedFor(title),
      );
      if (response.isSuccess) {
        widget.refreshOnClose(true);
      }
      if (context.mounted) Navigator.of(context).pop();
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, control: true): save,
      },
      child: KinosWindow(
        kind: context.localized.editMetadata,
        title: title,
        image: KinosWindow.imageOf(currentItem),
        width: AppWindow.wideWidth,
        compact: true,
        headerAction: IconButton(
          style: glassIconButtonStyle,
          tooltip: context.localized.refresh,
          autofocus: AdaptiveLayout.inputDeviceOf(context) == InputDevice.dPad,
          onPressed: () => refreshEditor(),
          icon: const Icon(IconsaxPlusLinear.refresh),
        ),
        hints: const [
          KeyHint('Ctrl Entrée', 'enregistrer'),
          KeyHint('Échap', 'fermer'),
        ],
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.localized.close),
          ),
          FilledButton(
            onPressed: saving ? null : save,
            child: saving
                ? const SizedBox.square(
                    dimension: AppWindow.checkSize,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(context.localized.save),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            KinosWindowTabs(
              labels: [for (final value in widgets.keys) value.label(context)],
              active: selectedTabIndex,
              onSelected: (index) => setState(() => selectedTabIndex = index),
            ),
            const SizedBox(height: AppSpacing.sm),
            Flexible(
              child: AnimatedFadeSize(
                child: widgets.values.elementAt(selectedTabIndex),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
