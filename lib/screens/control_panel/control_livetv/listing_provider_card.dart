import 'package:flutter/material.dart';

import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/util/localization_helper.dart';

class ListingProviderCard extends StatelessWidget {
  final ListingsProviderInfo provider;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const ListingProviderCard({
    super.key,
    required this.provider,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) => SettingRow(
        label: provider.type ?? 'XMLTV',
        hint: [provider.path, provider.username].whereType<String>().where((part) => part.isNotEmpty).join(' · '),
        onTap: onEdit,
        menu: [
          SettingOption('Modifier', onEdit),
          SettingOption(context.localized.delete, onDelete),
        ],
      );
}
