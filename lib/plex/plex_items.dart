import 'package:path/path.dart' as p;

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/plex/plex_account.dart';
import 'package:kinos/plex/plex_client.dart';
import 'package:kinos/recommendations/adapters/catalog_inventory.dart'
    show canonicalGenreLabel, defaultGenreLabelTranslations;

/// Plex compte en millisecondes, Jellyfin en dixièmes de microseconde.
int plexTicks(num milliseconds) => (milliseconds * 10000).round();
int plexMilliseconds(num ticks) => ticks ~/ 10000;

/// L'étiquette d'une image porte son adresse : l'identifiant seul ne dit pas
/// où elle est. Le serveur y est aussi : deux Plex donnent les mêmes chemins à
/// des images différentes.
String plexTag(String machineId, String imagePath) => '$machineId:$imagePath';

/// L'adresse portée par une étiquette de [plexTag].
String plexTagPath(String tag) => tag.substring(tag.indexOf(':') + 1);

/// Le logo d'un titre dont Plex n'en a choisi aucun : sa liste, où Kinos en
/// prend un au téléchargement (cf. `PlexImageFileService`).
String plexAutoLogoPath(String itemId) =>
    '/library/metadata/$itemId/clearLogos';

/// Vrai si l'étiquette [tag] n'est pas un logo choisi sur le serveur.
bool isPlexAutoLogo(String tag) => plexTagPath(tag).endsWith('/clearLogos');

const _sectionPrefix = 'section-';
const _personPrefix = 'person-';
const _genrePrefix = 'genre-';
const _studioPrefix = 'studio-';

String plexSectionId(Object key) => '$_sectionPrefix$key';
String plexGenreId(String name) => '$_genrePrefix$name';
String plexStudioId(String name) => '$_studioPrefix$name';

String? _after(String prefix, String id) =>
    id.startsWith(prefix) ? id.substring(prefix.length) : null;

/// La bibliothèque, la personne, le genre ou le studio d'un identifiant de
/// Kinos ; null si c'en est un autre.
String? plexSectionKey(String id) => _after(_sectionPrefix, id);
String? plexPersonKey(String id) => _after(_personPrefix, id);
String? plexGenreOf(String id) => _after(_genrePrefix, id);
String? plexStudioOf(String id) => _after(_studioPrefix, id);

/// Les genres que Plex nomme autrement que TMDB, ou en anglais. Les noms rendus
/// sont ceux d'un Jellyfin en français : les goûts se rejoignent d'un serveur à
/// l'autre.
const _genreNames = {
  'action & adventure': 'Action & Adventure',
  'action & aventure': 'Action & Adventure',
  'action et aventure': 'Action & Adventure',
  'action/adventure': 'Action & Adventure',
  'biography': 'Biographie',
  'children': 'Enfants',
  'food': 'Cuisine',
  'game show': 'Jeu télévisé',
  'home and garden': 'Maison et jardin',
  'indie': 'Indépendant',
  'martial arts': 'Arts martiaux',
  'mini-series': 'Mini-série',
  'sci-fi & fantasy': 'Science-Fiction & Fantastique',
  'science fiction': 'Science-Fiction',
  'science-fiction': 'Science-Fiction',
  'science-fiction & fantastique': 'Science-Fiction & Fantastique',
  'science-fiction et fantastique': 'Science-Fiction & Fantastique',
  'short': 'Court métrage',
  'talk show': 'Talk-show',
  'travel': 'Voyage',
  'war & politics': 'War & Politics',
};

/// Un seul nom par genre : Plex mêle le français et l'anglais (« Comédie » et
/// « Comedy ») dans la même bibliothèque.
String plexGenre(String raw) =>
    _genreNames[raw.trim().toLowerCase()] ?? canonicalGenreLabel(raw);

/// Tous les noms sous lesquels Plex peut garder le genre [name].
Set<String> plexGenreNames(String name) {
  final genre = plexGenre(name);
  return {
    name,
    genre,
    for (final names in [_genreNames, defaultGenreLabelTranslations])
      for (final known in names.keys)
        if (plexGenre(known) == genre) known,
  };
}

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;
num? _number(Object? value) =>
    value is num ? value : num.tryParse('${value ?? ''}');
List<PlexJson> _list(Object? value) =>
    value is List ? value.whereType<PlexJson>().toList() : const [];
List<String> _tags(Object? value) =>
    _list(value).map((tag) => _text(tag['tag'])).nonNulls.toList();

DateTime? _instant(Object? seconds) => switch (_number(seconds)) {
      final num s when s > 0 =>
        DateTime.fromMillisecondsSinceEpoch(s.toInt() * 1000, isUtc: true),
      _ => null,
    };

/// Un jour, à minuit UTC comme chez Jellyfin.
DateTime? _day(Object? value) {
  final day = DateTime.tryParse('${value ?? ''}');
  return day == null ? null : DateTime.utc(day.year, day.month, day.day);
}

const _kinds = {
  'movie': BaseItemKind.movie,
  'show': BaseItemKind.series,
  'season': BaseItemKind.season,
  'episode': BaseItemKind.episode,
  'collection': BaseItemKind.boxset,
  'clip': BaseItemKind.video,
};

/// Vrai pour ce que Kinos sait montrer (ni musique, ni photos).
bool isPlexTitle(PlexJson item) => _kinds.containsKey(item['type']);

const _extraTypes = {
  'trailer': ExtraType.trailer,
  'behindTheScenes': ExtraType.behindthescenes,
  'deletedScene': ExtraType.deletedscene,
  'interview': ExtraType.interview,
  'scene': ExtraType.scene,
  'sceneOrSample': ExtraType.scene,
  'featurette': ExtraType.featurette,
  'short': ExtraType.short,
};

final _guid = RegExp(r'(imdb|tmdb|themoviedb|tvdb|thetvdb)://([^/?]+)');

Map<String, dynamic> _providerIds(PlexJson item) {
  final guids = [
    for (final guid in _list(item['Guid'])) '${guid['id']}',
    // Anciens agents de Plex. Un épisode y porte le numéro de sa série.
    if (item['type'] == 'movie' || item['type'] == 'show') '${item['guid']}',
  ];
  final ids = <String, dynamic>{};
  for (final guid in guids) {
    final match = _guid.firstMatch(guid);
    if (match == null) continue;
    ids.putIfAbsent(
        switch (match[1]) {
          'imdb' => 'Imdb',
          'tvdb' || 'thetvdb' => 'Tvdb',
          _ => 'Tmdb',
        },
        () => match[2]!);
  }
  return ids;
}

UserItemDataDto _userData(PlexJson item, String id) {
  final watched = _instant(item['lastViewedAt']);
  final leaves = _number(item['leafCount'])?.toInt();
  if (leaves != null) {
    final unplayed = leaves - (_number(item['viewedLeafCount'])?.toInt() ?? 0);
    return UserItemDataDto(
        key: id,
        itemId: id,
        isFavorite: false,
        played: leaves > 0 && unplayed <= 0,
        playCount: 0,
        playbackPositionTicks: 0,
        unplayedItemCount: unplayed < 0 ? 0 : unplayed,
        lastPlayedDate: watched);
  }
  final count = _number(item['viewCount'])?.toInt() ?? 0;
  final position = _number(item['viewOffset']) ?? 0;
  final duration = _number(item['duration']) ?? 0;
  return UserItemDataDto(
      key: id,
      itemId: id,
      isFavorite: false,
      played: count > 0,
      playCount: count,
      playbackPositionTicks: plexTicks(position),
      playedPercentage: position > 0 && duration > 0
          ? (position / duration * 100).clamp(0, 100).toDouble()
          : null,
      lastPlayedDate: watched);
}

List<BaseItemPerson> _people(PlexJson item, String machineId) => [
      for (final (list, kind) in const [
        ('Role', PersonKind.actor),
        ('Director', PersonKind.director),
        ('Writer', PersonKind.writer),
        ('Producer', PersonKind.producer),
      ])
        for (final person in _list(item[list]))
          if ((_text(person['tag']), person['tagKey'] ?? person['id'])
              case (final String name, final Object key))
            BaseItemPerson(
                name: name,
                id: '$_personPrefix$key',
                role: _text(person['role']),
                type: kind,
                primaryImageTag: switch (_text(person['thumb'])) {
                  final thumb? => plexTag(machineId, thumb),
                  _ => null,
                },
                // Kinos ne montre pas de portrait sans ce champ.
                imageBlurHashes: const BaseItemPerson$ImageBlurHashes()),
    ];

/// Une personne trouvée par la recherche ou par sa page.
BaseItemDto plexPerson(PlexJson person, {required String machineId}) =>
    BaseItemDto(
        id: '$_personPrefix${person['tagKey'] ?? person['id']}',
        name: _text(person['tag']) ?? '',
        type: BaseItemKind.person,
        imageTags: {
          if (_text(person['thumb']) case final thumb?)
            'Primary': plexTag(machineId, thumb)
        },
        userData: const UserItemDataDto(isFavorite: false, played: false));

VideoRangeType _range(PlexJson stream) {
  final transfer = stream['colorTrc'];
  if (stream['DOVIPresent'] == true) {
    return switch (_number(stream['DOVIBLCompatID'])) {
      1 || 6 => VideoRangeType.doviwithhdr10,
      2 => VideoRangeType.doviwithsdr,
      4 => VideoRangeType.doviwithhlg,
      _ => VideoRangeType.dovi,
    };
  }
  return switch (transfer) {
    'smpte2084' => VideoRangeType.hdr10,
    'arib-std-b67' => VideoRangeType.hlg,
    _ => VideoRangeType.sdr,
  };
}

const _streamTypes = {
  1: MediaStreamType.video,
  2: MediaStreamType.audio,
  3: MediaStreamType.subtitle,
};

/// Les sous-titres posés à côté du film n'ont pas de rang dans le fichier.
const _externalIndex = 1000;

MediaStream _stream(PlexJson stream, int position) {
  final external = _number(stream['index']) == null;
  final range = _range(stream);
  final video = stream['streamType'] == 1;
  final kbps = _number(stream['bitrate']);
  return MediaStream(
      type: _streamTypes[stream['streamType']],
      index: external ? _externalIndex + position : stream['index'] as int,
      codec: _text(stream['codec']),
      language: _text(stream['languageCode']),
      title: _text(stream['title']),
      displayTitle: _text(stream['extendedDisplayTitle']) ??
          _text(stream['displayTitle']),
      isDefault: stream['default'] == true,
      isForced: stream['forced'] == true,
      isHearingImpaired: stream['hearingImpaired'] == true,
      isExternal: external,
      channels: _number(stream['channels'])?.toInt(),
      channelLayout: _text(stream['audioChannelLayout']),
      sampleRate: _number(stream['samplingRate'])?.toInt(),
      bitRate: kbps == null ? null : (kbps * 1000).round(),
      bitDepth: _number(stream['bitDepth'])?.toInt(),
      profile: _text(stream['profile']),
      width: _number(stream['width'])?.toInt(),
      height: _number(stream['height'])?.toInt(),
      realFrameRate: _number(stream['frameRate'])?.toDouble(),
      videoRangeType: video ? range : null);
}

/// Les pistes du fichier [part], dans l'ordre de `MediaSourceInfo.mediaStreams`.
List<PlexJson> plexStreams(PlexJson part) => [
      for (final stream in _list(part['Stream']))
        if (_streamTypes.containsKey(stream['streamType'])) stream
    ];

MediaSourceInfo plexSource(PlexJson media) {
  final part = _list(media['Part']).firstOrNull ?? const {};
  final streams = [
    for (final (position, stream) in plexStreams(part).indexed)
      (stream, _stream(stream, position))
  ];
  int? chosen(int type, {bool orDefault = false}) {
    final all = streams.where((s) => s.$1['streamType'] == type);
    return (all.where((s) => s.$1['selected'] == true).firstOrNull ??
            (orDefault
                ? all.where((s) => s.$1['default'] == true).firstOrNull ??
                    all.firstOrNull
                : null))
        ?.$2
        .index;
  }

  final kbps = _number(media['bitrate']);
  final milliseconds = _number(media['duration']);
  final file = _text(part['file']);
  return MediaSourceInfo(
      id: '${media['id']}',
      name: file == null
          ? _text(media['videoResolution'])
          // Le serveur peut être sous Windows.
          : p.basenameWithoutExtension(file.replaceAll(r'\', '/')),
      container: _text(part['container']) ?? _text(media['container']),
      size: _number(part['size'])?.toInt(),
      bitrate: kbps == null ? null : (kbps * 1000).round(),
      runTimeTicks: milliseconds == null ? null : plexTicks(milliseconds),
      supportsDirectPlay: true,
      supportsDirectStream: true,
      supportsTranscoding: false,
      defaultAudioStreamIndex: chosen(2, orDefault: true),
      defaultSubtitleStreamIndex: chosen(3),
      mediaStreams: [for (final (_, stream) in streams) stream]);
}

/// Un titre de Plex, tel que Jellyfin l'aurait rendu. [sources] y ajoute les
/// fichiers et leurs pistes, que Plex ne donne que sur une fiche.
BaseItemDto plexItem(PlexJson item,
    {required String machineId, bool sources = false}) {
  final type = item['type'];
  final kind = _kinds[type];
  if (kind == null) throw PlexUnsupported('titre « $type »');
  final id = '${item['ratingKey']}';
  final season = type == 'season';
  final episode = type == 'episode';

  String? tag(Object? path) => switch (_text(path)) {
        final path? => plexTag(machineId, path),
        _ => null,
      };
  String? image(String type) => tag(_list(item['Image'])
      .where((image) => image['type'] == type)
      .firstOrNull?['url']);

  final seriesId = season
      ? _text(item['parentRatingKey'])
      : episode
          ? _text(item['grandparentRatingKey'])
          : null;
  final seasonId = episode ? _text(item['parentRatingKey']) : null;
  final poster = tag(item['thumb']);
  final backdrop = tag(item['art']);
  final logo = image('clearLogo') ??
      switch (kind) {
        BaseItemKind.movie ||
        BaseItemKind.series =>
          plexTag(machineId, plexAutoLogoPath(id)),
        _ when seriesId != null =>
          plexTag(machineId, plexAutoLogoPath(seriesId)),
        _ => null,
      };
  final released = _day(item['originallyAvailableAt']);
  final duration = _number(item['duration']);
  final leaves = _number(item['leafCount'])?.toInt();
  final children = _number(item['childCount'])?.toInt();
  final critics = _number(item['rating']);
  final rating = _text(item['contentRating']);
  final genres = {for (final genre in _tags(item['Genre'])) plexGenre(genre)};
  final studio = _text(item['studio']);
  final section = item['librarySectionID'];
  final media = sources ? _list(item['Media']) : const <PlexJson>[];
  final providers = _providerIds(item);

  return BaseItemDto(
      id: id,
      serverId: plexServerId(machineId),
      type: kind,
      name: _text(item['title']) ?? '',
      originalTitle: _text(item['originalTitle']),
      sortName: _text(item['titleSort']) ?? _text(item['title']),
      overview: _text(item['summary']),
      taglines: [_text(item['tagline'])].nonNulls.toList(),
      officialRating: rating == 'None' ? null : rating,
      communityRating: _number(item['audienceRating'])?.toDouble(),
      criticRating: critics == null ? null : critics * 10.0,
      productionYear: _number(item['year'])?.toInt() ?? released?.year,
      premiereDate: released,
      dateCreated: _instant(item['addedAt']),
      runTimeTicks: duration == null ? null : plexTicks(duration),
      productionLocations: _tags(item['Country']),
      providerIds: providers,
      genres: genres.toList(),
      genreItems: [
        for (final genre in genres)
          NameGuidPair(id: plexGenreId(genre), name: genre)
      ],
      studios: [
        if (studio != null) NameGuidPair(id: plexStudioId(studio), name: studio)
      ],
      people: _people(item, machineId),
      isFolder: type != 'movie' && type != 'episode' && type != 'clip',
      parentId: seasonId ??
          seriesId ??
          (section == null ? null : plexSectionId('$section')),
      seriesId: seriesId,
      seriesName: _text(item[season ? 'parentTitle' : 'grandparentTitle']),
      seasonId: seasonId,
      seasonName: episode ? _text(item['parentTitle']) : null,
      // Le rang d'un film ou d'une collection chez Plex ne veut rien dire ici.
      indexNumber: season || episode ? _number(item['index'])?.toInt() : null,
      parentIndexNumber: episode ? _number(item['parentIndex'])?.toInt() : null,
      childCount: season ? leaves : children,
      recursiveItemCount: leaves,
      episodeCount: leaves,
      locationType: LocationType.filesystem,
      mediaType: duration != null && leaves == null ? MediaType.video : null,
      extraType: type == 'clip'
          ? _extraTypes[item['subtype']] ?? ExtraType.clip
          : null,
      canDelete: false,
      canDownload: false,
      imageTags: {
        if (poster != null) 'Primary': poster,
        if (seriesId == null && logo != null) 'Logo': logo,
      },
      backdropImageTags: [if (backdrop != null) backdrop],
      seriesPrimaryImageTag:
          tag(item[season ? 'parentThumb' : 'grandparentThumb']),
      parentLogoItemId: seriesId != null && logo != null ? seriesId : null,
      parentLogoImageTag: seriesId != null ? logo : null,
      userData: _userData(item, id),
      chapters: [
        for (final chapter in _list(item['Chapter']))
          ChapterInfo(
              name: _text(chapter['tag']) ?? '',
              startPositionTicks:
                  plexTicks(_number(chapter['startTimeOffset']) ?? 0),
              imageTag: tag(chapter['thumb']))
      ],
      mediaSources: sources ? [for (final m in media) plexSource(m)] : null);
}

const _collectionTypes = {
  'movie': CollectionType.movies,
  'show': CollectionType.tvshows,
};

/// Vrai pour une bibliothèque de films ou de séries.
bool isPlexLibrary(PlexJson section) =>
    _collectionTypes.containsKey(section['type']);

/// Une bibliothèque, telle que Jellyfin la montre.
BaseItemDto plexView(PlexJson section, {required String machineId}) =>
    BaseItemDto(
        id: plexSectionId('${section['key']}'),
        serverId: plexServerId(machineId),
        name: _text(section['title']) ?? '',
        type: BaseItemKind.collectionfolder,
        collectionType: _collectionTypes[section['type']],
        isFolder: true,
        dateCreated: _instant(section['createdAt']),
        imageTags: {
          if (_text(section['composite']) case final composite?)
            'Primary': plexTag(machineId, composite)
        },
        userData: const UserItemDataDto(isFavorite: false, played: false));
