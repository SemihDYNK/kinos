import 'package:kinos/widgets/shared/glass_panel.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';
import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/providers/control_panel/control_device_discovery_provider.dart';
import 'package:kinos/util/localization_helper.dart';

class DeviceDiscoveryDialog extends ConsumerStatefulWidget {
  final Future<List<TunerHostInfo>> Function() onDiscover;

  const DeviceDiscoveryDialog({super.key, required this.onDiscover});

  @override
  ConsumerState<DeviceDiscoveryDialog> createState() => _DeviceDiscoveryDialogState();
}

class _DeviceDiscoveryDialogState extends ConsumerState<DeviceDiscoveryDialog> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(controlDeviceDiscoveryProvider.notifier).discoverDevices(widget.onDiscover);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(controlDeviceDiscoveryProvider);

    return KinosWindow(
      title: context.localized.discoveredDevices,
      width: AppPanel.width,
      scrolls: true,
      child: SizedBox(
        width: double.maxFinite,
        height: 300,
        child: state.isLoading
            ? const Center(child: CircularProgressIndicator())
            : state.devices.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.devices_other, size: 48),
                        const SizedBox(height: 16),
                        Text(context.localized.noDevicesFound),
                      ],
                    ),
                  )
                : ListView.builder(
                    itemCount: state.devices.length,
                    itemBuilder: (context, index) {
                      final device = state.devices[index];
                      return PanelChoice(
                        label: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(device.friendlyName ?? device.url ?? context.localized.unknown),
                            Text('${device.type?.toUpperCase() ?? ''} • ${device.url ?? ''}'),
                          ],
                        ),
                        onTap: () => Navigator.of(context).pop(device),
                      );
                    },
                  ),
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.localized.cancel),
        ),
      ],
    );
  }
}
