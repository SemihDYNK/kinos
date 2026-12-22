import 'package:flutter/material.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/providers/items/identify_provider.dart';
import 'package:kinos/providers/server_capabilities_provider.dart';
import 'package:kinos/screens/shared/adaptive_dialog.dart';
import 'package:kinos/screens/shared/animated_fade_size.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/screens/shared/focused_outlined_text_field.dart';
import 'package:kinos/theme/app_icons.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/custom_cache_manager.dart';
import 'package:kinos/util/list_padding.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/glass_button.dart' show glassIconButtonStyle;
import 'package:kinos/widgets/shared/kinos_window.dart';

Future<void> showIdentifyScreen(BuildContext context, ItemBaseModel item) async {
  return showDialogAdaptive(
    context: context,
    builder: (context) => IdentifyScreen(
      item: item,
    ),
  );
}

class IdentifyScreen extends ConsumerStatefulWidget {
  final ItemBaseModel item;
  const IdentifyScreen({required this.item, super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _IdentifyScreenState();
}

enum IdentifyScreenTab {
  search,
  result;

  String label(BuildContext context) => switch (this) {
        IdentifyScreenTab.search => context.localized.search,
        IdentifyScreenTab.result => context.localized.result,
      };
}

class _IdentifyScreenState extends ConsumerState<IdentifyScreen> {
  AutoDisposeStateNotifierProvider<IdentifyNotifier, IdentifyModel> get provider => identifyProvider(widget.item.id);

  late final TextEditingController _nameController;
  late final TextEditingController _yearController;
  final Map<String, TextEditingController> _dynamicControllers = {};

  IdentifyScreenTab selectedTab = IdentifyScreenTab.search;

  ProviderSubscription<IdentifyModel>? listener;

  @override
  void initState() {
    super.initState();

    final initialState = ref.read(provider);

    _nameController = TextEditingController(text: initialState.searchString);
    _yearController = TextEditingController(text: initialState.year?.toString() ?? "");
    for (final entry in initialState.keys.entries) {
      _dynamicControllers[entry.key] = TextEditingController(text: entry.value);
    }

    listener = ref.listenManual(provider, (IdentifyModel? previous, IdentifyModel next) {
      final yearString = next.year?.toString() ?? "";

      if (_nameController.text != next.searchString) {
        _nameController.text = next.searchString;
      }

      if (_yearController.text != yearString) {
        _yearController.text = yearString;
      }

      final newKeys = next.keys.keys.toSet();
      final oldKeys = _dynamicControllers.keys.toSet();

      for (final key in newKeys.difference(oldKeys)) {
        _dynamicControllers[key] = TextEditingController(text: next.keys[key]);
      }

      for (final key in newKeys.intersection(oldKeys)) {
        final controller = _dynamicControllers[key]!;
        final newValue = next.keys[key] ?? "";
        if (controller.text != newValue) {
          controller.text = newValue;
        }
      }

      for (final key in oldKeys.difference(newKeys)) {
        _dynamicControllers.remove(key)?.dispose();
      }
    });

    Future.microtask(() => ref.read(provider.notifier).fetchInformation());
  }

  @override
  void dispose() {
    _nameController.dispose();
    _yearController.dispose();
    for (final controller in _dynamicControllers.values) {
      controller.dispose();
    }
    listener?.close();
    super.dispose();
  }

  /// Le résultat retenu dans la grille, avant de l'appliquer.
  int _picked = 0;

  Future<void> _search() async {
    await ref.read(provider.notifier).remoteSearch();
    if (!mounted) return;
    setState(() {
      _picked = 0;
      selectedTab = IdentifyScreenTab.result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(provider);
    final posters = state.results;
    final processing = state.processing;
    final onSearch = selectedTab == IdentifyScreenTab.search;
    final picked = _picked < posters.length ? posters[_picked] : null;

    return KinosWindow(
      kind: context.localized.identify,
      title: widget.item.detailedName(context.localized) ?? widget.item.name,
      image: KinosWindow.imageOf(widget.item),
      width: AppWindow.wideWidth,
      headerAction: IconButton(
        style: glassIconButtonStyle,
        tooltip: context.localized.refresh,
        onPressed: () => ref.read(provider.notifier).fetchInformation(),
        icon: const Icon(IconsaxPlusLinear.refresh),
      ),
      hints: const [KeyHint('Échap', 'fermer')],
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.localized.cancel),
        ),
        FilledButton(
          onPressed: processing || (!onSearch && picked == null)
              ? null
              : onSearch
                  ? _search
                  : () async {
                      await KinosSnack.showResponse(
                        ref.read(provider.notifier).setIdentity(picked!),
                        successTitle: context.localized
                            .setIdentityTo(picked.name ?? ""),
                      );
                      if (context.mounted) Navigator.of(context).pop();
                    },
          child: processing
              ? const SizedBox.square(
                  dimension: AppWindow.checkSize,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(onSearch ? context.localized.search : 'Choisir ce titre'),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          KinosWindowTabs(
            labels: [
              for (final tab in IdentifyScreenTab.values) tab.label(context)
            ],
            active: selectedTab.index,
            onSelected: (index) => setState(
                () => selectedTab = IdentifyScreenTab.values[index]),
          ),
          const SizedBox(height: AppSpacing.md),
          Flexible(
            child: AnimatedFadeSize(
              child: onSearch ? inputFields(state) : resultsContent(state),
            ),
          ),
        ],
      ),
    );
  }

  Widget resultsContent(IdentifyModel state) {
    final results = state.results;
    if (results.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: state.processing
            ? const CircularProgressIndicator(strokeCap: StrokeCap.round)
            : Text(context.localized.noResults),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: GridView.builder(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: AppWindow.resultWidth,
              crossAxisSpacing: AppSpacing.sm,
              mainAxisSpacing: AppSpacing.sm,
              mainAxisExtent: AppWindow.resultHeight,
            ),
            itemCount: results.length,
            itemBuilder: (context, index) {
              final result = results[index];
              final year = result.productionYear;
              return FocusRing(
                autofocus: index == 0,
                borderRadius: AppRadii.cardBorder,
                onActivate: () => setState(() => _picked = index),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: AppRadii.cardBorder,
                        child: CachedNetworkImage(
                          width: double.infinity,
                          fit: BoxFit.cover,
                          imageUrl: result.imageUrl ?? "",
                          cacheManager: CustomCacheManager.instance,
                          errorWidget: (context, url, error) => ColoredBox(
                            color: AppColors.surfaceHigh,
                            child: Center(
                                child: Text(result.name ?? "",
                                    textAlign: TextAlign.center,
                                    style: AppTypography.meta)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Row(
                      children: [
                        if (index == _picked) ...[
                          const Icon(AppIcons.watched, size: AppSpacing.md),
                          const SizedBox(width: AppSpacing.xxs),
                        ],
                        Expanded(
                          child: Text(result.name ?? "",
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.cardTitle),
                        ),
                      ],
                    ),
                    Text(
                      [
                        if (year != null) '$year',
                        ...?result.providerIds?.keys,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.meta,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        if (!ref.watch(serverCapabilitiesProvider).owner)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: KinosCheckRow(
              label: context.localized.replaceAllImages,
              value: state.replaceAllImages,
              mark: Switch(value: state.replaceAllImages, onChanged: (_) {}),
              onTap: () => ref.read(provider.notifier).update((state) =>
                  state.copyWith(replaceAllImages: !state.replaceAllImages)),
            ),
          ),
      ],
    );
  }

  Widget inputFields(IdentifyModel state) {
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            OutlinedButton(
                onPressed: () {
                  ref.read(provider.notifier).clearFields();
                },
                child: Text(context.localized.clear)),
          ],
        ),
        const SizedBox(height: 6),
        FocusedOutlinedTextField(
          label: context.localized.name,
          controller: _nameController,
          onChanged: (value) {
            ref.read(provider.notifier).update((state) => state.copyWith(searchString: value));
          },
          onSubmitted: (value) {
            ref.read(provider.notifier).update((state) => state.copyWith(searchString: value));
          },
        ),
        FocusedOutlinedTextField(
          label: context.localized.year(1),
          controller: _yearController,
          keyboardType: TextInputType.number,
          onChanged: (value) {
            if (value.isEmpty) {
              ref.read(provider.notifier).update((state) => state.copyWith(
                    year: () => null,
                  ));
              return;
            }
            final newYear = int.tryParse(value);
            if (newYear != null) {
              ref.read(provider.notifier).update((state) => state.copyWith(
                    year: () => newYear,
                  ));
            } else {
              _yearController.text = state.year?.toString() ?? "";
            }
          },
          onSubmitted: (value) {
            if (value.isEmpty) {
              ref.read(provider.notifier).update((state) => state.copyWith(
                    year: () => null,
                  ));
            }
            final newYear = int.tryParse(value);
            if (newYear != null) {
              ref.read(provider.notifier).update((state) => state.copyWith(
                    year: () => newYear,
                  ));
            }
          },
        ),
        ...state.keys.entries.map(
          (searchKey) {
            final controller = _dynamicControllers[searchKey.key];
            return FocusedOutlinedTextField(
              label: searchKey.key,
              controller: controller,
              onChanged: (value) {
                ref.read(provider.notifier).updateKey(MapEntry(searchKey.key, value));
              },
              onSubmitted: (value) => ref.read(provider.notifier).updateKey(MapEntry(searchKey.key, value)),
            );
          },
        ),
      ].addInBetween(const SizedBox(height: 12)),
    );
  }
}
