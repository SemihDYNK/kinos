import 'package:flutter/material.dart';

import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/util/localization_helper.dart';

class TunerHostCard extends StatelessWidget {
  final TunerHostInfo tunerHost;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const TunerHostCard({
    super.key,
    required this.tunerHost,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) => SettingRow(
        label: tunerHost.friendlyName ?? tunerHost.type ?? context.localized.unknown,
        hint: [tunerHost.type, tunerHost.url].whereType<String>().where((part) => part.isNotEmpty).join(' · '),
        onTap: onEdit,
        menu: [
          SettingOption('Modifier', onEdit),
          SettingOption(context.localized.delete, onDelete),
        ],
      );
}
