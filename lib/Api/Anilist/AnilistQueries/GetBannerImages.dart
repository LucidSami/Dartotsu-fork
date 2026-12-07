part of '../AnilistQueries.dart';

extension on AnilistQueries {
  Future<List<String?>> _getBannerImages() async {
    final b = <String?>[null, null];
    b[0] = await _bannerImage("ANIME");
    b[1] = await _bannerImage("MANGA");
    if (b[0] == null && b[1] != null) b[0] = b[1];
    if (b[1] == null && b[0] != null) b[1] = b[0];
    return b;
  }

  Future<String?> _bannerImage(String type) async {
    var url = loadCustomData<String>("banner_${type}_url");
    var time = loadCustomData<int>("banner_${type}_time");
    bool checkTime() {
      if (time == null) return true;
      return DateTime.now()
              .difference(DateTime.fromMillisecondsSinceEpoch(time))
              .inDays >
          1;
    }

    if (url == null || url.isEmpty || checkTime()) {
      List<String> entries = [];
      final int resolvedUserId = (Anilist.userid != null && Anilist.userid! > 0)
          ? Anilist.userid!
          : loadData(PrefName.anilistUserId);

      if (resolvedUserId > 0) {
        try {
          final response = await executeQuery<MediaListCollectionResponse>(
              _queryBanner(type, resolvedUserId));
          entries = response?.data?.mediaListCollection?.lists
                  ?.expand((list) => list.entries ?? [] as List<api.MediaList>)
                  .where((e) => !(e.media?.isAdult ?? false))
                  .map((e) => e.media?.bannerImage)
                  .where((img) => img != null && img.isNotEmpty && img != 'null')
                  .cast<String>()
                  .toList() ??
              [];
        } catch (_) {}
      }

      if (entries.isEmpty) {
        // Fallback to trending media if user has no entries or is not logged in
        final trendingQuery = '''{
          Page(page: 1, perPage: 15) {
            media(type: $type, sort: TRENDING_DESC, isAdult: false) {
              bannerImage
              coverImage {
                extraLarge
              }
            }
          }
        }''';
        try {
          final res = await executeQuery<Map<String, dynamic>>(trendingQuery);
          final mediaList = res?['data']?['Page']?['media'] as List<dynamic>?;
          if (mediaList != null && mediaList.isNotEmpty) {
            for (final m in mediaList) {
              final banner = m['bannerImage'] as String? ?? m['coverImage']?['extraLarge'] as String?;
              if (banner != null && banner.isNotEmpty && banner != 'null') {
                entries.add(banner);
              }
            }
          }
        } catch (_) {}
      }

      if (entries.isNotEmpty) {
        entries.shuffle(Random());
        final picked = entries.first;
        saveCustomData("banner_${type}_url", picked);
        saveCustomData(
            "banner_${type}_time", DateTime.now().millisecondsSinceEpoch);
        return picked;
      }

      return (url != null && url.isNotEmpty) ? url : null;
    } else {
      return url;
    }
  }
}

String _queryBanner(String type, int userId) => '''{
  MediaListCollection(
    userId: $userId, 
    type: $type, 
    chunk: 1, 
    perChunk: 25, 
    sort: [SCORE_DESC, UPDATED_TIME_DESC]
  ) { 
    lists { 
      entries { 
        media { 
          id 
          bannerImage 
          isAdult
        } 
      } 
    } 
  } 
}
''';
