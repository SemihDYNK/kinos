import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/episode_model.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/models/items/season_model.dart';
import 'package:kinos/models/items/series_model.dart';
import 'package:kinos/plex/plex_client.dart';
import 'package:kinos/plex/plex_items.dart';
import 'package:kinos/providers/api_provider.dart';

const film = <String, dynamic>{
  'ratingKey': '10',
  'type': 'movie',
  'title': 'Le Phare',
  'titleSort': 'Phare',
  'originalTitle': 'The Lamp',
  'summary': 'Un gardien.',
  'tagline': 'Seul.',
  'studio': 'Studio Un',
  'contentRating': 'fr/12',
  'rating': 8.1,
  'audienceRating': 7.4,
  'year': 2019,
  'duration': 6000000,
  'originallyAvailableAt': '2019-12-18',
  'addedAt': 1700000000,
  'lastViewedAt': 1700086400,
  'viewCount': 2,
  'thumb': '/library/metadata/10/thumb/1',
  'art': '/library/metadata/10/art/1',
  'librarySectionID': 6,
  'Image': [
    {'type': 'coverPoster', 'url': '/library/metadata/10/thumb/1'},
    {'type': 'clearLogo', 'url': '/library/metadata/10/clearLogo/1'},
  ],
  'Genre': [
    {'tag': 'Comedy'},
    {'tag': 'Comédie'},
    {'tag': 'Science-Fiction'},
  ],
  'Country': [
    {'tag': 'France'}
  ],
  'Guid': [
    {'id': 'imdb://tt0000010'},
    {'id': 'tmdb://10'},
    {'id': 'tvdb://1010'},
  ],
  'Role': [
    {
      'id': 1,
      'tag': 'Jo Martin',
      'tagKey': 'aaa',
      'role': 'Le gardien',
      'thumb': 'https://portraits.test/jo.jpg'
    },
  ],
  'Director': [
    {'id': 2, 'tag': 'Ana Roy', 'tagKey': 'bbb'}
  ],
  'Writer': [
    {'id': 3, 'tag': 'Max Petit'}
  ],
  'Chapter': [
    {'tag': 'Début', 'startTimeOffset': 0, 'thumb': '/library/media/5/c/1'},
    {'startTimeOffset': 60000},
  ],
  'Media': [
    {
      'id': 100,
      'duration': 6000000,
      'bitrate': 9000,
      'container': 'mkv',
      'videoResolution': '4k',
      'Part': [
        {
          'id': 200,
          'key': '/library/parts/200/1/file.mkv',
          'file': r'D:\Films\Le Phare 4K.mkv',
          'size': 5000,
          'container': 'mkv',
          'Stream': [
            {
              'streamType': 1,
              'index': 0,
              'codec': 'hevc',
              'width': 3840,
              'height': 2160,
              'colorTrc': 'smpte2084',
              'frameRate': 24.0,
              'default': true
            },
            {
              'streamType': 2,
              'index': 1,
              'codec': 'eac3',
              'languageCode': 'eng',
              'channels': 6,
              'bitrate': 640,
              'default': true
            },
            {
              'streamType': 2,
              'index': 2,
              'codec': 'aac',
              'languageCode': 'fra',
              'selected': true
            },
            {'streamType': 3, 'codec': 'srt', 'languageCode': 'fra'},
            {'streamType': 4, 'codec': 'lrc'},
          ],
        }
      ],
    },
    {
      'id': 101,
      'videoResolution': '1080',
      'Part': [
        {'id': 201}
      ]
    },
  ],
};

const serie = <String, dynamic>{
  'ratingKey': '20',
  'type': 'show',
  'title': 'La Baie',
  'leafCount': 12,
  'viewedLeafCount': 5,
  'childCount': 2,
};

const season = <String, dynamic>{
  'ratingKey': '21',
  'type': 'season',
  'title': 'Saison 1',
  'index': 1,
  'parentRatingKey': '20',
  'parentTitle': 'La Baie',
  'parentThumb': '/library/metadata/20/thumb/1',
  'leafCount': 6,
  'viewedLeafCount': 6,
};

const episode = <String, dynamic>{
  'ratingKey': '22',
  'type': 'episode',
  'title': 'Marée haute',
  'index': 3,
  'parentIndex': 0,
  'parentRatingKey': '21',
  'grandparentRatingKey': '20',
  'parentTitle': 'Spéciaux',
  'grandparentTitle': 'La Baie',
  'guid': 'com.plexapp.agents.thetvdb://777/0/3?lang=fr',
  'duration': 1000000,
  'viewOffset': 250000,
  'thumb': '/library/metadata/22/thumb/1',
  'art': '/library/metadata/20/art/1',
  'grandparentThumb': '/library/metadata/20/thumb/1',
  'Image': [
    {'type': 'clearLogo', 'url': '/library/metadata/20/clearLogo/1'},
  ],
};

BaseItemDto item(PlexJson json, {bool sources = false}) =>
    plexItem(json, machineId: 'abc', sources: sources);

void main() {
  test('un film : titre, dates, notes et durée', () {
    final dto = item(film);
    expect(dto.id, '10');
    expect(dto.serverId, 'plex-abc');
    expect(dto.type, BaseItemKind.movie);
    expect(dto.sortName, 'Phare');
    expect(dto.originalTitle, 'The Lamp');
    expect(dto.premiereDate, DateTime.utc(2019, 12, 18));
    expect(dto.dateCreated,
        DateTime.fromMillisecondsSinceEpoch(1700000000000, isUtc: true));
    expect(dto.runTimeTicks, 60000000000);
    expect(dto.communityRating, 7.4);
    expect(dto.criticRating, 81);
    expect(dto.parentId, 'section-6');
    expect(dto.studios!.single.id, 'studio-Studio Un');
    expect(dto.productionLocations, ['France']);
  });

  test('un seul nom par genre, et tous ses noms pour le retrouver', () {
    expect(item(film).genres, ['Comédie', 'Science-Fiction']);
    expect(item(film).genreItems!.first.id, 'genre-Comédie');
    expect(plexGenreNames('Comédie'), containsAll(['Comédie', 'comedy']));
    expect(plexGenreNames('Comedy'), contains('Comédie'));
    expect(plexGenreNames('Science-fiction et fantastique'),
        containsAll(['sci-fi & fantasy', 'science-fiction & fantastique']));
    expect(plexGenreNames('Suspense'), {'Suspense'});
    // Les noms d'un Jellyfin en français, pour que les goûts se rejoignent.
    expect(plexGenre('Action/Adventure'), 'Action & Adventure');
    expect(plexGenre('Sci-Fi & Fantasy'), 'Science-Fiction & Fantastique');
    expect(plexGenre('Biography'), 'Biographie');
    expect(plexGenreNames('Action & Adventure'),
        containsAll(['action et aventure', 'action/adventure']));
  });

  test('les identifiants des autres sites', () {
    expect(item(film).providerIds,
        {'Imdb': 'tt0000010', 'Tmdb': '10', 'Tvdb': '1010'});
    expect(
        item({
          'ratingKey': '1',
          'type': 'movie',
          'guid': 'com.plexapp.agents.imdb://tt42?lang=fr'
        }).providerIds,
        {'Imdb': 'tt42'});
    // Celui-ci est le numéro de la série, pas de l'épisode.
    expect(item(episode).providerIds, isEmpty);
  });

  test('les personnes, leur rôle et leur portrait', () {
    final people = item(film).people!;
    expect([
      for (final p in people) (p.id, p.type, p.role)
    ], [
      ('person-aaa', PersonKind.actor, 'Le gardien'),
      ('person-bbb', PersonKind.director, null),
      ('person-3', PersonKind.writer, null),
    ]);
    expect(people.first.primaryImageTag, 'abc:https://portraits.test/jo.jpg');
    expect(plexTagPath(people.first.primaryImageTag!),
        'https://portraits.test/jo.jpg');
  });

  test('les images disent où elles sont, et sur quel serveur', () {
    final dto = item(film);
    expect(dto.imageTags, {
      'Primary': 'abc:/library/metadata/10/thumb/1',
      'Logo': 'abc:/library/metadata/10/clearLogo/1',
    });
    expect(dto.backdropImageTags, ['abc:/library/metadata/10/art/1']);
    expect(dto.chapters!.first.imageTag, 'abc:/library/media/5/c/1');
    expect(dto.chapters!.last.imageTag, isNull);
    expect(dto.chapters!.last.startPositionTicks, 600000000);
  });

  test('un épisode : sa série, sa saison et leurs images', () {
    final dto = item(episode);
    expect(dto.seriesId, '20');
    expect(dto.seasonId, '21');
    expect(dto.parentId, '21');
    expect(dto.seriesName, 'La Baie');
    expect(dto.seasonName, 'Spéciaux');
    expect(dto.indexNumber, 3);
    expect(dto.seriesPrimaryImageTag, 'abc:/library/metadata/20/thumb/1');
    expect(dto.parentLogoImageTag, 'abc:/library/metadata/20/clearLogo/1');
    // Le logo est celui de la série.
    expect(dto.imageTags, {'Primary': 'abc:/library/metadata/22/thumb/1'});
  });

  test('épisode spécial : saison 0 gardée',
      () => expect(item(episode).parentIndexNumber, 0));

  test('une série et une saison comptent leurs épisodes', () {
    expect(item(serie).userData!.unplayedItemCount, 7);
    expect(item(serie).userData!.played, isFalse);
    expect(item(serie).childCount, 2);
    expect(item(season).userData!.played, isTrue);
    expect(item(season).episodeCount, 6);
    expect(item(season).seriesId, '20');
    expect(
        item({'ratingKey': '1', 'type': 'show', 'leafCount': 0})
            .userData!
            .played,
        isFalse);
  });

  test('en cours : la part déjà vue, sans le dire vu', () {
    final data = item(episode).userData!;
    expect(data.playedPercentage, 25);
    expect(data.playbackPositionTicks, 2500000000);
    expect(data.played, isFalse);
  });

  test('revu et repris : vu, et position gardée', () {
    final data = item({...film, 'viewOffset': 60000}).userData!;
    expect(data.played, isTrue);
    expect(data.playCount, 2);
    expect(data.playbackPositionTicks, 600000000);
    expect(data.lastPlayedDate,
        DateTime.fromMillisecondsSinceEpoch(1700086400000, isUtc: true));
  });

  test('sans année, image, TMDB ni durée : un titre valide, sans faux champs',
      () {
    final dto = item({'ratingKey': '1', 'type': 'movie', 'title': 'X'});
    expect(dto.productionYear, isNull);
    expect(dto.premiereDate, isNull);
    expect(dto.runTimeTicks, isNull);
    expect(dto.imageTags, {'Logo': 'abc:/library/metadata/1/clearLogos'});
    expect(dto.backdropImageTags, isEmpty);
    expect(dto.providerIds, isEmpty);
    expect(dto.communityRating, isNull);
    expect(dto.officialRating, isNull);
    expect(dto.userData!.played, isFalse);
    expect(dto.userData!.playedPercentage, isNull);
  });

  test('deux versions : deux fichiers, dans l’ordre de Plex', () {
    final sources = item(film, sources: true).mediaSources!;
    expect(sources.map((s) => s.id), ['100', '101']);
    expect(sources.map((s) => s.name), ['Le Phare 4K', '1080']);
    expect(item(film).mediaSources, isNull);
  });

  test('les pistes d’un fichier', () {
    final source = item(film, sources: true).mediaSources!.first;
    expect(source.bitrate, 9000000);
    expect(source.size, 5000);
    // La piste choisie l'emporte sur celle par défaut.
    expect(source.defaultAudioStreamIndex, 2);
    expect(source.defaultSubtitleStreamIndex, isNull);
    final streams = source.mediaStreams!;
    expect(streams.map((s) => s.type), [
      MediaStreamType.video,
      MediaStreamType.audio,
      MediaStreamType.audio,
      MediaStreamType.subtitle
    ]);
    expect(streams.first.videoRangeType, VideoRangeType.hdr10);
    expect(streams[1].language, 'eng');
    expect(streams.last.isExternal, isTrue);
    expect(streams.map((s) => s.index).toSet(), hasLength(4));
  });

  test('un type que Kinos ne montre pas', () {
    expect(() => item({'ratingKey': '1', 'type': 'artist'}),
        throwsA(isA<PlexUnsupported>()));
    expect(isPlexTitle({'type': 'track'}), isFalse);
  });

  test('une bibliothèque', () {
    final view = plexView({
      'key': '6',
      'type': 'movie',
      'title': 'Films',
      'composite': '/library/sections/6/composite/1'
    }, machineId: 'abc');
    expect(view.id, 'section-6');
    expect(view.collectionType, CollectionType.movies);
    expect(plexSectionKey(view.id!), '6');
    expect(isPlexLibrary({'type': 'artist'}), isFalse);
  });

  test('les modèles de Kinos lisent chaque type', () {
    final container = ProviderContainer(
        overrides: [serverUrlProvider.overrideWith((ref) => 'https://x.test')]);
    addTearDown(container.dispose);
    final models = container.read(Provider((ref) => [
          for (final json in [film, serie, season, episode])
            // Comme sur le réseau.
            ItemBaseModel.fromBaseDto(
                BaseItemDto.fromJson(item(json, sources: true).toJson()), ref),
        ]));
    expect(models, [
      isA<MovieModel>(),
      isA<SeriesModel>(),
      isA<SeasonModel>(),
      isA<EpisodeModel>()
    ]);
    expect((models[3] as EpisodeModel).season, 0);
    expect(models.first.overview.tmdbId, '10');
  });
}
