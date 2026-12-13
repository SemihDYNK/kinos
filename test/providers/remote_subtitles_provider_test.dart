import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/providers/remote_subtitles_provider.dart';
import 'package:kinos/providers/service_provider.dart';

class _Api implements JellyService {
  int fetchStatus = 200;
  int saveStatus = 204;
  (String, UploadSubtitleDto)? uploaded;

  @override
  Future<http.Response> fetchRemoteSubtitle(String subtitleId) async =>
      http.Response.bytes(utf8.encode('é'), fetchStatus);

  @override
  Future<int> uploadSubtitle(String itemId, UploadSubtitleDto subtitle) async {
    uploaded = (itemId, subtitle);
    return saveStatus;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const info = RemoteSubtitleInfo(id: 'x', name: 'Film', format: 'SRT');

  test('le fichier est récupéré puis enregistré tel quel', () async {
    final api = _Api();
    final service = RemoteSubtitleService(api);
    final file = await service.fetch(info, 'fre');
    expect((file.format, file.language), ('srt', 'fre'));
    await service.save('film', file);
    final (item, sent) = api.uploaded!;
    expect(item, 'film');
    expect(utf8.decode(base64Decode(sent.data)), 'é');
  });

  test('un refus du fournisseur est une erreur, jamais un succès', () async {
    final service = RemoteSubtitleService(_Api()..fetchStatus = 500);
    await expectLater(
        service.fetch(info, 'fre'),
        throwsA(isA<RemoteSubtitleException>()
            .having((e) => e.step, 'étape', RemoteSubtitleStep.fetch)));
  });

  test('un échec d’enregistrement est signalé', () async {
    final service = RemoteSubtitleService(_Api()..saveStatus = 500);
    final file = await service.fetch(info, 'fre');
    await expectLater(
        service.save('film', file),
        throwsA(isA<RemoteSubtitleException>()
            .having((e) => e.step, 'étape', RemoteSubtitleStep.save)));
  });
}
