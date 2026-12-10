part of '../MalQueries.dart';

const String malSearchFields =
    "fields=alternative_titles,mean,num_list_users,status,nsfw,my_list_status,num_episodes,num_chapters,genres,media_type,start_date,end_date,synopsis";

const Set<String> _validMalAnimeRankings = {
  'all',
  'airing',
  'upcoming',
  'tv',
  'ova',
  'movie',
  'special',
  'bypopularity',
  'favorite',
};

const Set<String> _validMalMangaRankings = {
  'all',
  'manga',
  'novels',
  'oneshots',
  'doujin',
  'manhwa',
  'manhua',
  'bypopularity',
  'favorite',
};

String _normalizeMalFormatForRanking(String rawFormat) {
  switch (rawFormat.toLowerCase().trim()) {
    case 'one_shot':
    case 'oneshot':
      return 'oneshots';
    case 'novel':
    case 'light_novel':
      return 'novels';
    case 'doujinshi':
      return 'doujin';
    default:
      return rawFormat.toLowerCase().trim();
  }
}

int computeMalSearchFetchLimit(SearchResults searchResults) {
  final baseLimit = searchResults.perPage ?? 25;
  final rawQuery = searchResults.search?.trim() ?? '';
  if (rawQuery.isNotEmpty && rawQuery.length < 3) {
    return baseLimit < 100 ? 100 : baseLimit;
  }
  final hasClientSideFilter =
      (searchResults.genres != null && searchResults.genres!.isNotEmpty) ||
      searchResults.onList == true ||
      (rawQuery.isNotEmpty &&
          (searchResults.format != null || searchResults.status != null));
  if (hasClientSideFilter) {
    return baseLimit < 50 ? 50 : baseLimit;
  }
  return baseLimit;
}

String buildMalSearchUrl(
  SearchResults searchResults, {
  int? fetchLimitOverride,
}) {
  final isAnime = searchResults.type == SearchType.ANIME;
  final typeStr = isAnime ? 'anime' : 'manga';
  final page = (searchResults.page ?? 1).clamp(1, 10000);
  final fetchLimit = fetchLimitOverride ?? computeMalSearchFetchLimit(searchResults);
  final offset = (page - 1) * fetchLimit;

  final rawQuery = searchResults.search?.trim() ?? '';
  final hasShortQuery = rawQuery.isNotEmpty && rawQuery.length < 3;

  // MAL v2 /anime and /manga reject queries shorter than 3 chars with HTTP 400
  // and limit `q` to 64 chars. For >= 3 chars, use native MAL text search.
  if (rawQuery.length >= 3) {
    final truncated = rawQuery.length > 64 ? rawQuery.substring(0, 64) : rawQuery;
    final encodedQuery = Uri.encodeComponent(truncated);
    return '${MalStrings.endPoint}$typeStr?q=$encodedQuery&limit=$fetchLimit&offset=$offset&$malSearchFields';
  }

  // Seasonal anime endpoint when no text query is present and season + year are set.
  if (isAnime &&
      !hasShortQuery &&
      searchResults.season != null &&
      searchResults.seasonYear != null) {
    final season = searchResults.season!.toLowerCase().trim();
    final year = searchResults.seasonYear!;
    return '${MalStrings.endPoint}anime/season/$year/$season?limit=$fetchLimit&offset=$offset&sort=anime_num_list_users&$malSearchFields';
  }

  final validRankings =
      isAnime ? _validMalAnimeRankings : _validMalMangaRankings;
  String rankingType = hasShortQuery ? 'bypopularity' : 'all';

  if (!hasShortQuery) {
    if (searchResults.sort != null) {
      final s = searchResults.sort!.toLowerCase().trim();
      if (s.contains('popular')) {
        rankingType = 'bypopularity';
      } else if (s.contains('fav')) {
        rankingType = 'favorite';
      } else if (s.contains('score') || s == 'all') {
        rankingType = 'all';
      } else if (validRankings.contains(s)) {
        rankingType = s;
      }
    } else if (searchResults.format != null) {
      final f = _normalizeMalFormatForRanking(searchResults.format!);
      if (validRankings.contains(f)) {
        rankingType = f;
      }
    } else if (searchResults.status != null && isAnime) {
      final st = searchResults.status!.toLowerCase();
      if (st.contains('releasing') || st.contains('airing')) {
        rankingType = 'airing';
      } else if (st.contains('not_yet') || st.contains('upcoming')) {
        rankingType = 'upcoming';
      }
    } else if (searchResults.genres != null && searchResults.genres!.isNotEmpty) {
      rankingType = 'bypopularity';
    }
  }

  return '${MalStrings.endPoint}$typeStr/ranking?ranking_type=$rankingType&limit=$fetchLimit&offset=$offset&$malSearchFields';
}

bool _matchesMalFormat(Media item, String targetFormat) {
  final actual = (item.format ?? '').toLowerCase().trim();
  if (actual.isEmpty) return false;
  final normalizedTarget = targetFormat.toLowerCase().trim();
  switch (normalizedTarget) {
    case 'novels':
    case 'novel':
      return actual == 'novel' || actual == 'light_novel';
    case 'oneshots':
    case 'one_shot':
      return actual == 'one_shot' || actual == 'oneshots';
    case 'doujin':
    case 'doujinshi':
      return actual == 'doujinshi' || actual == 'doujin';
    default:
      return actual == normalizedTarget;
  }
}

bool _matchesMalStatus(Media item, String targetStatus) {
  final actual = (item.status ?? '').toUpperCase().trim();
  if (actual.isEmpty) return false;
  final s = targetStatus.toLowerCase().trim();
  if (s.contains('airing') || s.contains('releasing') || s == 'publishing') {
    return actual == 'RELEASING';
  }
  if (s.contains('finished') || s.contains('completed')) {
    return actual == 'FINISHED';
  }
  if (s.contains('upcoming') || s.contains('not_yet')) {
    return actual == 'NOT_YET_RELEASED';
  }
  return actual == targetStatus.toUpperCase().trim();
}

List<Media> filterMalSearchResults(
  List<Media> items,
  SearchResults searchResults,
) {
  var filtered = items;
  final rawQuery = searchResults.search?.trim() ?? '';

  if (rawQuery.isNotEmpty && rawQuery.length < 3) {
    final qLower = rawQuery.toLowerCase();
    filtered = filtered.where((m) {
      if ((m.name ?? '').toLowerCase().contains(qLower)) return true;
      if (m.nameRomaji.toLowerCase().contains(qLower)) return true;
      if (m.userPreferredName.toLowerCase().contains(qLower)) return true;
      if ((m.nameNative ?? '').toLowerCase().contains(qLower)) return true;
      return m.synonyms.any((syn) => syn.toLowerCase().contains(qLower));
    }).toList();
  }

  if (searchResults.genres != null && searchResults.genres!.isNotEmpty) {
    final targetGenres = searchResults.genres!
        .map((g) => g.toLowerCase().trim())
        .where((g) => g.isNotEmpty)
        .toSet();
    filtered = filtered.where((m) {
      if (m.genres.isEmpty) return false;
      final itemGenres = m.genres.map((g) => g.toLowerCase().trim()).toSet();
      return targetGenres.every(itemGenres.contains);
    }).toList();
  }

  if (searchResults.format != null && searchResults.format!.trim().isNotEmpty) {
    filtered = filtered
        .where((m) => _matchesMalFormat(m, searchResults.format!))
        .toList();
  }

  if (searchResults.status != null && searchResults.status!.trim().isNotEmpty) {
    filtered = filtered
        .where((m) => _matchesMalStatus(m, searchResults.status!))
        .toList();
  }

  if (searchResults.onList == true) {
    filtered = filtered
        .where((m) => m.userStatus != null && m.userStatus!.isNotEmpty)
        .toList();
  }

  return filtered;
}

extension MalSearch on MalQueries {
  Future<SearchResults?> _search(SearchResults? searchResults) async {
    if (searchResults == null) return null;

    final fetchLimit = computeMalSearchFetchLimit(searchResults);
    final url = buildMalSearchUrl(
      searchResults,
      fetchLimitOverride: fetchLimit,
    );

    try {
      final res = await executeQuery<MediaResponse>(url);
      final rawList = await processMediaResponse(res);
      final mediaList = filterMalSearchResults(rawList, searchResults);

      searchResults.results = mediaList;
      searchResults.hasNextPage = (res?.data?.length ?? 0) >= fetchLimit;
      return searchResults;
    } catch (e) {
      Logger.log("Error during MAL search: $e");
      searchResults.results = [];
      searchResults.hasNextPage = false;
      return searchResults;
    }
  }
}
