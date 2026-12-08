part of '../Media.dart';

Media _fromMal(malApi.Media apiMedia) {
  String mapAiringStatus(String status) {
    switch (status) {
      case 'finished_airing':
        return 'FINISHED';
      case 'currently_airing':
        return 'RELEASING';
      case 'currently_publishing':
        return 'RELEASING';
      case 'not_yet_published':
        return 'NOT_YET_RELEASED';
      case 'not_yet_aired':
        return 'NOT_YET_RELEASED';
      default:
        return 'UNKNOWN';
    }
  }

  anilistApi.MediaType? getMediaType(String? mediaType) {
    anilistApi.MediaType type;
    if (['tv', 'ova', 'movie', 'special', 'ona', 'music'].contains(mediaType)) {
      type = anilistApi.MediaType.ANIME;
    } else if ([
      'unknown',
      'manga',
      'novel',
      'light_novel',
      'one_shot',
      'doujinshi',
      'manhwa',
      'manhua',
      'oel'
    ].contains(mediaType)) {
      type = anilistApi.MediaType.MANGA;
    } else {
      type = anilistApi.MediaType.ANIME;
    }
    return type;
  }

  int? nextAiringEpisode;
  int? airingAtTimestamp;
  int? timeUntilAiring;

  final mediaTypeEnum = getMediaType(apiMedia.mediaType);
  final now = DateTime.now();
  final rawStatus = apiMedia.status ?? '';

  if (mediaTypeEnum == anilistApi.MediaType.ANIME) {
    if (rawStatus == 'currently_airing') {
      if (apiMedia.startDate != null) {
        final diff = now.difference(apiMedia.startDate!);
        if (diff.isNegative) {
          nextAiringEpisode = 0;
          final remainingSec = apiMedia.startDate!.difference(now).inSeconds;
          if (remainingSec > 0) {
            airingAtTimestamp = apiMedia.startDate!.millisecondsSinceEpoch ~/ 1000;
            timeUntilAiring = remainingSec * 1000;
          }
        } else {
          final days = diff.inDays;
          int released = (days ~/ 7) + 1;
          if (apiMedia.numEpisodes != null &&
              apiMedia.numEpisodes! > 0 &&
              released > apiMedia.numEpisodes!) {
            released = apiMedia.numEpisodes!;
          }
          nextAiringEpisode = released;

          if (apiMedia.numEpisodes == null ||
              apiMedia.numEpisodes! == 0 ||
              released < apiMedia.numEpisodes!) {
            final nextEpDate = apiMedia.startDate!.add(Duration(days: released * 7));
            final nextSec = nextEpDate.difference(now).inSeconds;
            if (nextSec > 0) {
              airingAtTimestamp = nextEpDate.millisecondsSinceEpoch ~/ 1000;
              timeUntilAiring = nextSec * 1000;
            }
          }
        }
      } else {
        nextAiringEpisode = 1;
      }
    } else if (rawStatus == 'not_yet_aired') {
      nextAiringEpisode = 0;
      if (apiMedia.startDate != null) {
        final remainingSec = apiMedia.startDate!.difference(now).inSeconds;
        if (remainingSec > 0) {
          airingAtTimestamp = apiMedia.startDate!.millisecondsSinceEpoch ~/ 1000;
          timeUntilAiring = remainingSec * 1000;
        }
      }
    }
  }

  final isAnime = mediaTypeEnum == anilistApi.MediaType.ANIME;
  final englishTitle = (apiMedia.alternativeTitles?.en?.trim().isNotEmpty == true)
      ? apiMedia.alternativeTitles!.en!.trim()
      : null;
  final romajiTitle = apiMedia.title ?? '';
  final nativeTitle = (apiMedia.alternativeTitles?.ja?.trim().isNotEmpty == true)
      ? apiMedia.alternativeTitles!.ja!.trim()
      : null;

  final rankings = <anilistApi.MediaRanking>[
    if (apiMedia.rank != null && apiMedia.rank! > 0)
      anilistApi.MediaRanking(
        rank: apiMedia.rank,
        type: 'RATED',
        allTime: true,
        context: 'highest rated all time',
      ),
    if (apiMedia.popularity != null && apiMedia.popularity! > 0)
      anilistApi.MediaRanking(
        rank: apiMedia.popularity,
        type: 'POPULAR',
        allTime: true,
        context: 'most popular all time',
      ),
  ];

  anilistApi.MediaStats? stats;
  final rawStatusStats = apiMedia.statistics?['status'];
  if (rawStatusStats is Map) {
    int? asInt(dynamic v) => v is num ? v.toInt() : int.tryParse('$v');
    final dist = <anilistApi.StatusDistribution>[
      if (asInt(rawStatusStats['watching']) != null)
        anilistApi.StatusDistribution(
          status: 'CURRENT',
          amount: asInt(rawStatusStats['watching']),
        ),
      if (asInt(rawStatusStats['completed']) != null)
        anilistApi.StatusDistribution(
          status: 'COMPLETED',
          amount: asInt(rawStatusStats['completed']),
        ),
      if (asInt(rawStatusStats['on_hold']) != null)
        anilistApi.StatusDistribution(
          status: 'PAUSED',
          amount: asInt(rawStatusStats['on_hold']),
        ),
      if (asInt(rawStatusStats['dropped']) != null)
        anilistApi.StatusDistribution(
          status: 'DROPPED',
          amount: asInt(rawStatusStats['dropped']),
        ),
      if (asInt(rawStatusStats['plan_to_watch']) != null)
        anilistApi.StatusDistribution(
          status: 'PLANNING',
          amount: asInt(rawStatusStats['plan_to_watch']),
        ),
    ];
    if (dist.isNotEmpty) {
      stats = anilistApi.MediaStats(statusDistribution: dist);
    }
  }

  final studios = apiMedia.studios ?? [];
  final mainStudio = studios.isNotEmpty && studios.first.id != null
      ? anilistApi.Studio(id: studios.first.id!, name: studios.first.name)
      : null;
  final producers = studios.length > 1
      ? studios
          .skip(1)
          .where((s) => s.id != null)
          .map((s) => anilistApi.Studio(id: s.id!, name: s.name))
          .toList()
      : <anilistApi.Studio>[];

  author? mangaAuthor;
  if (apiMedia.authors != null && apiMedia.authors!.isNotEmpty) {
    final first = apiMedia.authors!.first;
    final node = first['node'];
    if (node is Map) {
      final fullName = [
        node['first_name']?.toString().trim() ?? '',
        node['last_name']?.toString().trim() ?? '',
      ].where((p) => p.isNotEmpty).join(' ');
      if (fullName.isNotEmpty || node['id'] != null) {
        mangaAuthor = author(
          id: (node['id'] as num?)?.toInt() ?? 0,
          name: fullName.isNotEmpty ? fullName : 'Unknown',
          role: first['role']?.toString() ?? 'AUTHOR',
        );
      }
    }
  }

  Media? prequel;
  Media? sequel;
  final relations = <Media>[];
  for (final rel in [
    ...?apiMedia.relatedAnime,
    ...?apiMedia.relatedManga,
  ]) {
    if (rel.node == null) continue;
    final mapped = Media.fromMal(rel.node!);
    final relType = rel.relationType?.toLowerCase();
    mapped.relation = rel.relationTypeFormatted ?? rel.relationType?.toUpperCase();
    relations.add(mapped);
    if (relType == 'prequel' && prequel == null) {
      prequel = mapped;
    } else if (relType == 'sequel' && sequel == null) {
      sequel = mapped;
    }
  }

  return Media(
    id: apiMedia.id!,
    idMAL: apiMedia.id,
    mal: true,
    malScore: apiMedia.mean?.toDouble(),
    name: englishTitle ?? romajiTitle,
    nameRomaji: romajiTitle,
    userPreferredName: romajiTitle,
    nameNative: nativeTitle,
    synonyms: apiMedia.alternativeTitles?.synonyms ?? const [],
    source: apiMedia.source,
    favourites: apiMedia.numFavorites,
    shareLink: 'https://myanimelist.net/${isAnime ? "anime" : "manga"}/${apiMedia.id}',
    rankings: rankings.isNotEmpty ? rankings : null,
    stats: stats,
    cover: apiMedia.mainPicture?.medium ?? '',
    banner: apiMedia.mainPicture?.large ?? apiMedia.mainPicture?.medium ?? '',
    status: mapAiringStatus(apiMedia.status ?? ''),
    isAdult: apiMedia.nsfw == 'black',
    userStatus: apiMedia.myListStatus?.status,
    userProgress: apiMedia.myListStatus?.numEpisodesWatched ??
        apiMedia.myListStatus?.numChaptersRead,
    userScore: ((apiMedia.myListStatus?.score ?? 0) * 10).toInt(),
    notes: apiMedia.myListStatus?.comments,
    userRepeat: apiMedia.myListStatus?.numTimesRewatched ??
        apiMedia.myListStatus?.numTimesReread ??
        0,
    userStartedAt: apiMedia.myListStatus?.startDate != null
        ? FuzzyDate(
            year: apiMedia.myListStatus!.startDate!.year,
            month: apiMedia.myListStatus!.startDate!.month,
            day: apiMedia.myListStatus!.startDate!.day,
          )
        : null,
    userCompletedAt: apiMedia.myListStatus?.finishDate != null
        ? FuzzyDate(
            year: apiMedia.myListStatus!.finishDate!.year,
            month: apiMedia.myListStatus!.finishDate!.month,
            day: apiMedia.myListStatus!.finishDate!.day,
          )
        : null,
    meanScore: ((apiMedia.mean ?? 0) * 10).toInt(),
    genres: apiMedia.genres?.map((genre) => genre.name ?? '').toList() ?? [],
    format: apiMedia.mediaType,
    timeUntilAiring: timeUntilAiring,
    airingAtTimestamp: airingAtTimestamp,
    anime: isAnime
        ? Anime(
            totalEpisodes:
                apiMedia.numEpisodes != 0 ? apiMedia.numEpisodes : null,
            episodeDuration: apiMedia.averageEpisodeDuration != null
                ? (apiMedia.averageEpisodeDuration! / 60).round()
                : null,
            season: apiMedia.startSeason?['season']?.toString().toUpperCase(),
            seasonYear: (apiMedia.startSeason?['year'] as num?)?.toInt(),
            mainStudio: mainStudio,
            producers: producers,
            op: apiMedia.openingThemes,
            ed: apiMedia.endingThemes,
            nextAiringEpisode: nextAiringEpisode,
            nextAiringEpisodeTime: airingAtTimestamp,
          )
        : null,
    manga: !isAnime
        ? Manga(
            totalChapters:
                apiMedia.numChapters != 0 ? apiMedia.numChapters : null,
            mediaAuthor: mangaAuthor,
          )
        : null,
    description: apiMedia.synopsis,
    popularity: apiMedia.popularity,
    startDate: apiMedia.startDate != null
        ? FuzzyDate(
            year: apiMedia.startDate!.year,
            month: apiMedia.startDate!.month,
            day: apiMedia.startDate!.day,
          )
        : null,
    endDate: apiMedia.endDate != null
        ? FuzzyDate(
            year: apiMedia.endDate!.year,
            month: apiMedia.endDate!.month,
            day: apiMedia.endDate!.day,
          )
        : null,
    recommendations: apiMedia.recommendations
        ?.where((r) => r.node != null)
        .map((r) => Media.fromMal(r.node!))
        .toList(),
    prequel: prequel,
    sequel: sequel,
    relations: relations,
  );
}
