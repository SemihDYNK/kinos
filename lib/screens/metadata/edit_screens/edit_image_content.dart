import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:flutter/material.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.enums.swagger.dart';
import 'package:kinos/models/item_editing_model.dart';
import 'package:kinos/providers/edit_item_provider.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/screens/settings/settings_list_tile.dart';
import 'package:kinos/screens/shared/file_picker.dart';
import 'package:kinos/util/custom_cache_manager.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/focus_provider.dart';
import 'package:kinos/util/localization_helper.dart';

class EditImageContent extends ConsumerStatefulWidget {
  final ImageType type;
  const EditImageContent({required this.type, super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _EditImageContentState();
}

class _EditImageContentState extends ConsumerState<EditImageContent> {
  bool loading = false;

  Future<void> loadAll() async {
    if (!mounted) return;
    setState(() {
      loading = true;
    });
    await ref.read(editItemProvider.notifier).fetchRemoteImages(type: widget.type);
    if (!mounted) return;
    setState(() {
      loading = false;
    });
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(() => loadAll());
  }

  @override
  Widget build(BuildContext context) {
    final includeAllImages = ref.watch(editItemProvider.select((value) => value.includeAllImages));
    final images = ref.watch(editItemProvider.select((value) => switch (widget.type) {
          ImageType.backdrop => value.backdrop.images,
          ImageType.logo => value.logo.images,
          ImageType.thumb => value.thumb.images,
          ImageType.primary || _ => value.primary.images,
        }));

    final customImages = ref.watch(editItemProvider.select((value) => switch (widget.type) {
          ImageType.backdrop => value.backdrop.customImages,
          ImageType.logo => value.logo.customImages,
          ImageType.thumb => value.thumb.customImages,
          ImageType.primary || _ => value.primary.customImages,
        }));

    final selectedImage = ref.watch(editItemProvider.select((value) => switch (widget.type) {
          ImageType.logo => value.logo.selected,
          ImageType.thumb => value.thumb.selected,
          ImageType.primary => value.primary.selected,
          _ => null,
        }));

    final serverImages = ref.watch(editItemProvider.select((value) => switch (widget.type) {
          ImageType.logo => value.logo.serverImages,
          ImageType.thumb => value.thumb.serverImages,
          ImageType.primary => value.primary.serverImages,
          ImageType.backdrop => value.backdrop.serverImages,
          _ => null,
        }));

    final selections = ref.watch(editItemProvider.select((value) => switch (widget.type) {
          ImageType.backdrop => value.backdrop.selection,
          _ => [],
        }));

    final fit = widget.type == ImageType.logo ? BoxFit.contain : BoxFit.cover;
    final (tileWidth, ratio) = switch (widget.type) {
      ImageType.logo => (AppWindow.logoTileWidth, AppWindow.logoRatio),
      ImageType.backdrop || ImageType.thumb => (AppWindow.backdropTileWidth, AppMedia.resumeAspectRatio),
      _ => (AppWindow.posterTileWidth, AppMedia.posterAspectRatio),
    };

    Widget buildImageCard(dynamic image, {required bool isServerImage, required bool isSelected}) {
      final tooltipMessage =
          isServerImage ? "Image du serveur" : "${image.providerName} - ${image.language} \n${image.width}x${image.height}";

      Future<void> showDeleteDialog() async {
        await showDialog(
          context: context,
          builder: (context) => GlassAlertDialog(
            title: const Text("Supprimer l'image"),
            content: const Text("La suppression est définitive. Continuer ?"),
            actions: [
              OutlinedButton(
                  autofocus: true, onPressed: () => Navigator.of(context).pop(), child: Text(context.localized.cancel)),
              OutlinedButton(
                style: const ButtonStyle(foregroundColor: WidgetStatePropertyAll(AppColors.error)),
                onPressed: () async {
                  // Le navigateur du dialogue, pris avant l'attente : son
                  // contexte peut ne plus exister après la suppression.
                  final navigator = Navigator.of(context);
                  await ref.read(editItemProvider.notifier).deleteImage(widget.type, image);
                  if (navigator.mounted) navigator.pop();
                },
                child: Text(context.localized.delete),
              )
            ],
          ),
        );
      }

      return Tooltip(
        message: tooltipMessage,
        child: FocusButton(
          onTap: () => ref.read(editItemProvider.notifier).selectImage(widget.type, isServerImage ? null : image),
          onLongPress: isServerImage
              ? () async {
                  await showDeleteDialog();
                }
              : null,
          onSecondaryTapDown: isServerImage
              ? (details) async {
                  await showDeleteDialog();
                }
              : null,
          child: ClipRRect(
            borderRadius: AppRadii.cardBorder,
            child: Container(
            // Les logos, souvent sans fond, sur un gris où le blanc comme
            // le noir se voient.
            color: widget.type == ImageType.logo ? AppColors.borderStrong : AppColors.surfaceHigh,
            padding: widget.type == ImageType.logo ? const EdgeInsets.all(AppSpacing.sm) : EdgeInsets.zero,
            foregroundDecoration: BoxDecoration(
              borderRadius: AppRadii.cardBorder,
              border: Border.all(
                  color: isSelected ? AppColors.textPrimary : Colors.transparent,
                  width: AppSpacing.xxs,
                  strokeAlign: BorderSide.strokeAlignInside),
            ),
            child: isServerImage
                ? CachedNetworkImage(
                    cacheKey: image.hashCode.toString(),
                    imageUrl: image.url ?? "",
                    fit: fit,
                    cacheManager: CustomCacheManager.instance,
                  )
                : (image.imageData != null
                    ? Image.memory(image.imageData!, fit: fit)
                    : CachedNetworkImage(
                        imageUrl: image.url ?? "",
                        fit: fit,
                        cacheManager: CustomCacheManager.instance,
                      )),
          ),
          ),
        ),
      );
    }

    final allImageCards = [
      ...?serverImages?.map((image) {
        final selected = selectedImage == null;
        return buildImageCard(image, isServerImage: true, isSelected: selected);
      }),
      ...([...customImages, ...images].map((image) {
        final selected = switch (widget.type) {
          ImageType.backdrop => selections.contains(image),
          _ => selectedImage == image,
        };
        return buildImageCard(image, isServerImage: false, isSelected: selected);
      }))
    ];
    final hintLabel = switch (AdaptiveLayout.inputDeviceOf(context)) {
      InputDevice.touch || InputDevice.dPad => context.localized.metadataImageLongPressTouch,
      InputDevice.pointer => context.localized.metadataImageLongPressClick,
    };
    return Column(
      children: [
        SizedBox(
          height: 80,
          child: FilePickerBar(
            multipleFiles: switch (widget.type) {
              ImageType.backdrop => true,
              _ => false,
            },
            extensions: KinosFile.imageTypes,
            urlPicked: (url) {
              final newFile = EditingImageModel(providerName: "Custom(URL)", url: url);
              ref.read(editItemProvider.notifier).addCustomImages(widget.type, [newFile]);
            },
            onFilesPicked: (file) {
              final newFiles = file.map(
                (e) => EditingImageModel(
                  providerName: "Custom(${e.name})",
                  imageData: e.data,
                ),
              );
              ref.read(editItemProvider.notifier).addCustomImages(widget.type, newFiles);
            },
          ),
        ),
        SettingsListTile(
          label: const Text("Toutes les langues"),
          trailing: Switch(
            value: includeAllImages,
            onChanged: (value) {
              ref.read(editItemProvider.notifier).setIncludeImages(value);
              loadAll();
            },
          ),
        ),
        Text(hintLabel, style: AppTypography.meta),
        const SizedBox(height: AppSpacing.sm),
        Flexible(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: Stack(
              children: [
                GridView(
                  shrinkWrap: true,
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: tileWidth,
                    childAspectRatio: ratio,
                    mainAxisSpacing: AppSpacing.sm,
                    crossAxisSpacing: AppSpacing.sm,
                  ),
                  children: allImageCards,
                ),
                if (loading) const Center(child: CircularProgressIndicator(strokeCap: StrokeCap.round)),
                if (!loading && allImageCards.isEmpty) const Center(child: Text("Aucune image trouvée"))
              ],
            ),
          ),
        ),
      ],
    );
  }
}
