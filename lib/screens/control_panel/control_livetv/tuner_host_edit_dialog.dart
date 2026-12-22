import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';
import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/providers/control_panel/control_tuner_edit_provider.dart';
import 'package:kinos/screens/control_panel/control_livetv/device_discovery_dialog.dart';
import 'package:kinos/screens/shared/outlined_text_field.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/enum_selection.dart';
import 'package:kinos/widgets/shared/item_actions.dart';

class TunerHostEditDialog extends ConsumerWidget {
  final TunerHostInfo? tunerHost;

  const TunerHostEditDialog({super.key, this.tunerHost});

  Future<void> _discoverDevices(BuildContext context, WidgetRef ref) async {
    final selected = await showKinosWindow<TunerHostInfo>(context,builder: (context) => DeviceDiscoveryDialog(
        onDiscover: () => ref.read(controlTunerEditProvider(tunerHost).notifier).discoverDevices(),
      ),
    );

    if (selected != null) {
      ref.read(controlTunerEditProvider(tunerHost).notifier).addDiscoveredDevice(selected);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(controlTunerEditProvider(tunerHost));
    final notifier = ref.read(controlTunerEditProvider(tunerHost).notifier);

    return KinosWindow(
      title: tunerHost == null ? context.localized.addTunerDevice : context.localized.editTunerDevice,
      width: AppPanel.width,
      scrolls: true,
      child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!state.isEditMode) ...[
              FilledButton.icon(
                onPressed: () => _discoverDevices(context, ref),
                icon: const Icon(Icons.search),
                label: Text(context.localized.detectDevices),
              ),
              const SizedBox(height: 16),
            ],
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.localized.type(1),
                    style: AppSettings.label,
                  ),
                ),
                EnumBox(
                  current: state.selectedType.displayName,
                  itemBuilder: (context) => state.isEditMode
                      ? []
                      : TunerType.values
                          .map(
                            (type) => ItemActionButton(
                              label: Text(type.displayName),
                              action: () => notifier.updateType(type),
                            ),
                          )
                          .toList(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            OutlinedTextField(
              controller: TextEditingController(text: state.friendlyName)
                ..selection = TextSelection.collapsed(offset: state.friendlyName.length),
              label: context.localized.friendlyName,
              onChanged: notifier.updateFriendlyName,
            ),
            const SizedBox(height: 8),
            if (state.selectedType == TunerType.m3u) ..._buildM3uFields(context, state, notifier),
            if (state.selectedType == TunerType.hdhomerun) ..._buildHdhomerunFields(context, state, notifier),
          ],
        ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.localized.cancel),
        ),
        FilledButton(
          onPressed: () {
            final tunerHost = notifier.buildTunerHostInfo();
            Navigator.of(context).pop(tunerHost);
          },
          child: Text(context.localized.save),
        ),
      ],
    );
  }

  List<Widget> _buildM3uFields(BuildContext context, ControlTunerEditModel state, ControlTunerEdit notifier) {
    return [
      OutlinedTextField(
        controller: TextEditingController(text: state.url)
          ..selection = TextSelection.collapsed(offset: state.url.length),
        label: context.localized.fileOrUrl,
        onChanged: notifier.updateUrl,
      ),
      const SizedBox(height: 8),
      OutlinedTextField(
        controller: TextEditingController(text: state.userAgent)
          ..selection = TextSelection.collapsed(offset: state.userAgent.length),
        label: context.localized.userAgentOptional,
        onChanged: notifier.updateUserAgent,
      ),
      const SizedBox(height: 8),
      OutlinedTextField(
        controller: TextEditingController(text: state.tunerCount.toString())
          ..selection = TextSelection.collapsed(offset: state.tunerCount.toString().length),
        label: context.localized.concurrentStreams,
        placeHolder: context.localized.concurrentStreamsHint,
        keyboardType: TextInputType.number,
        onChanged: notifier.updateTunerCount,
      ),
      const SizedBox(height: 8),
      OutlinedTextField(
        controller: TextEditingController(text: state.fallbackBitrateMbps.toString())
          ..selection = TextSelection.collapsed(offset: state.fallbackBitrateMbps.toString().length),
        label: context.localized.fallbackMaxBitrate,
        keyboardType: TextInputType.number,
        onChanged: notifier.updateFallbackBitrate,
      ),
      const SizedBox(height: 8),
      Builder(builder: (context) { final on = state.allowFmp4Container; return KinosCheckRow(label: context.localized.allowFmp4Container, value: on, mark: SettingSwitch(on: on), onTap: () => notifier.updateAllowFmp4Container(!on)); }),
      Builder(builder: (context) { final on = state.allowStreamSharing; return KinosCheckRow(label: context.localized.allowStreamSharing, value: on, mark: SettingSwitch(on: on), onTap: () => notifier.updateAllowStreamSharing(!on)); }),
      Builder(builder: (context) { final on = state.enableStreamLooping; return KinosCheckRow(label: context.localized.enableStreamLooping, value: on, mark: SettingSwitch(on: on), onTap: () => notifier.updateEnableStreamLooping(!on)); }),
      Builder(builder: (context) { final on = state.ignoreDts; return KinosCheckRow(label: context.localized.ignoreDts, value: on, mark: SettingSwitch(on: on), onTap: () => notifier.updateIgnoreDts(!on)); }),
      Builder(builder: (context) { final on = state.readAtNativeFramerate; return KinosCheckRow(label: context.localized.readAtNativeFramerate, value: on, mark: SettingSwitch(on: on), onTap: () => notifier.updateReadAtNativeFramerate(!on)); }),
    ];
  }

  List<Widget> _buildHdhomerunFields(BuildContext context, ControlTunerEditModel state, ControlTunerEdit notifier) {
    return [
      OutlinedTextField(
        controller: TextEditingController(text: state.url)
          ..selection = TextSelection.collapsed(offset: state.url.length),
        label: context.localized.tunerIpAddress,
        onChanged: notifier.updateUrl,
      ),
      const SizedBox(height: 8),
      OutlinedTextField(
        controller: TextEditingController(text: state.fallbackBitrateMbps.toString())
          ..selection = TextSelection.collapsed(offset: state.fallbackBitrateMbps.toString().length),
        label: context.localized.fallbackMaxBitrate,
        keyboardType: TextInputType.number,
        onChanged: notifier.updateFallbackBitrate,
      ),
      const SizedBox(height: 8),
      OutlinedTextField(
        controller: TextEditingController(text: state.tunerCount.toString())
          ..selection = TextSelection.collapsed(offset: state.tunerCount.toString().length),
        label: context.localized.concurrentStreams,
        placeHolder: context.localized.concurrentStreamsHint,
        keyboardType: TextInputType.number,
        onChanged: notifier.updateTunerCount,
      ),
      const SizedBox(height: 8),
      Builder(builder: (context) { final on = state.importFavoritesOnly; return KinosCheckRow(label: context.localized.importFavoritesOnly, value: on, mark: SettingSwitch(on: on), onTap: () => notifier.updateImportFavoritesOnly(!on)); }),
      Builder(builder: (context) { final on = state.allowHWTranscoding; return KinosCheckRow(label: context.localized.allowHWTranscoding, value: on, mark: SettingSwitch(on: on), onTap: () => notifier.updateAllowHWTranscoding(!on)); }),
    ];
  }
}
