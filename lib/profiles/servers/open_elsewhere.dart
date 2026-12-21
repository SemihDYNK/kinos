import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/episode_model.dart';
import 'package:kinos/profiles/servers/opening_server_view.dart';
import 'package:kinos/profiles/servers/server_item_resolver.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';

/// Ouvre le serveur de [title], puis sa fiche.
Future<void> openTitleOn(
    BuildContext context, WidgetRef ref, OriginTitle title) async {
  // La page d'où l'on part disparaît avec son serveur.
  final router = context.router.root;
  final container = ProviderScope.containerOf(context, listen: false);
  if (!await openServer(context, ref, title.server)) return;
  ItemBaseModel? item;
  try {
    item = (await container
            .read(jellyApiProvider)
            .usersUserIdItemsItemIdGet(itemId: title.itemId))
        .body;
  } catch (_) {}
  // Un autre serveur choisi entre-temps : l'identifiant n'y vaut rien.
  final open = container.read(userProvider);
  if (open == null || !title.server.matches(open)) return;
  if (item == null) {
    KinosSnack.show('« ${title.server.label} » n\'a pas rendu ce titre.');
    return;
  }
  await router.push(DetailsRoute(
      id: item is EpisodeModel ? item.parentId ?? item.id : item.id,
      item: item));
}

/// Un titre qui n'est pas sur le serveur ouvert : en changer remplace
/// l'accueil et arrête la lecture, donc on demande.
Future<void> askOpenTitleOn(BuildContext context, WidgetRef ref,
    {required OriginTitle title, required String name}) async {
  final open = await showDialog<bool>(
    context: context,
    builder: (context) => GlassAlertDialog(
      title: Text(name),
      content: Text('Ce titre est sur « ${title.server.label} ». '
          'Kinos ouvrira ce serveur, puis sa fiche.'),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(context.localized.cancel),
        ),
        FilledButton(
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text('Ouvrir sur ${title.server.label}',
              maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ],
    ),
  );
  if (open != true || !context.mounted) return;
  await openTitleOn(context, ref, title);
}
