import 'package:weebverse/Adaptor/Media/MediaPageSmallViewHolder.dart';
import 'package:weebverse/Api/Anilist/Anilist.dart';
import 'package:weebverse/Api/Anilist/AnilistQueries.dart';
import 'package:weebverse/Api/MyAnimeList/Mal.dart';
import 'package:weebverse/DataClass/Anime.dart';
import 'package:weebverse/DataClass/Media.dart';
import 'package:weebverse/Functions/SeasonUtils.dart';
import 'package:weebverse/Services/ApiCacheManager.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SeasonUtils', () {
    test('seasonIndexForMonth maps all 12 1-based calendar months accurately', () {
      expect(seasonIndexForMonth(1), 0); // January -> WINTER
      expect(seasonIndexForMonth(2), 0); // February -> WINTER
      expect(seasonIndexForMonth(3), 0); // March -> WINTER
      expect(seasonIndexForMonth(4), 1); // April -> SPRING
      expect(seasonIndexForMonth(5), 1); // May -> SPRING
      expect(seasonIndexForMonth(6), 1); // June -> SPRING
      expect(seasonIndexForMonth(7), 2); // July -> SUMMER
      expect(seasonIndexForMonth(8), 2); // August -> SUMMER
      expect(seasonIndexForMonth(9), 2); // September -> SUMMER
      expect(seasonIndexForMonth(10), 3); // October -> FALL
      expect(seasonIndexForMonth(11), 3); // November -> FALL
      expect(seasonIndexForMonth(12), 3); // December -> FALL
    });

    test('resolveCurrentSeasons handles Dec 10, 2026 accurately for AniList and MAL', () {
      final dec10 = DateTime(2026, 12, 10);
      expect(
        resolveCurrentSeasons(dec10, seasons: anilistSeasons),
        [
          {'SUMMER': 2026},
          {'FALL': 2026},
          {'WINTER': 2027},
        ],
      );
      expect(
        resolveCurrentSeasons(dec10, seasons: malSeasons),
        [
          {'summer': 2026},
          {'fall': 2026},
          {'winter': 2027},
        ],
      );
    });

    test('resolveCurrentSeasons handles Jan 15, 2027 backward year rollover', () {
      final jan15 = DateTime(2027, 1, 15);
      expect(
        resolveCurrentSeasons(jan15, seasons: anilistSeasons),
        [
          {'FALL': 2026},
          {'WINTER': 2027},
          {'SPRING': 2027},
        ],
      );
    });

    test('resolveCurrentSeasons handles quarter boundary months accurately', () {
      expect(
        resolveCurrentSeasons(DateTime(2026, 3, 31), seasons: anilistSeasons),
        [
          {'FALL': 2025},
          {'WINTER': 2026},
          {'SPRING': 2026},
        ],
      );
      expect(
        resolveCurrentSeasons(DateTime(2026, 6, 30), seasons: anilistSeasons),
        [
          {'WINTER': 2026},
          {'SPRING': 2026},
          {'SUMMER': 2026},
        ],
      );
      expect(
        resolveCurrentSeasons(DateTime(2026, 9, 30), seasons: anilistSeasons),
        [
          {'SPRING': 2026},
          {'SUMMER': 2026},
          {'FALL': 2026},
        ],
      );
    });
  });

  group('Controller & Query Alignment', () {
    test('AnilistController and MalController expose accurate currentSeasons', () {
      final now = DateTime.now();
      expect(
        Anilist.currentSeasons,
        resolveCurrentSeasons(now, seasons: anilistSeasons),
      );
      expect(
        Mal.currentSeasons,
        resolveCurrentSeasons(now, seasons: malSeasons),
      );
    });

    test('AnilistQueries anime list query uses current season, omits onList:false from trendingAnime, and fetches full airing info', () {
      final anilistQueries = Anilist.query as AnilistQueries;
      final queryStr = anilistQueries.buildAnimeListQueryForTesting();
      final currentSeason = Anilist.currentSeasons[1];
      final expectedSeason = currentSeason.keys.first;
      final expectedYear = currentSeason.values.first;

      final trendingStart = queryStr.indexOf('trendingAnime:');
      expect(trendingStart, isNonNegative);
      final trendingSection = queryStr.substring(trendingStart);

      expect(trendingSection, contains('season:$expectedSeason'));
      expect(trendingSection, contains('seasonYear:$expectedYear'));
      expect(trendingSection.contains('onList:false'), isFalse);
      expect(trendingSection, contains('airingAt'));
      expect(trendingSection, contains('timeUntilAiring'));
    });
  });

  group('Hero Carousel Episode Formatting', () {
    test('formatMediaInfo renders releasing counts and unknown totals accurately', () {
      final ongoingUnknownTotal = Media(
        id: 1,
        nameRomaji: 'Black Clover 2nd Season',
        userPreferredName: 'Black Clover Season 2',
        status: 'RELEASING',
        anime: Anime(totalEpisodes: null, nextAiringEpisode: 10),
      );
      expect(formatMediaInfo(ongoingUnknownTotal), '10 / ??');

      final ongoingEpZero = Media(
        id: 2,
        nameRomaji: 'New Show',
        userPreferredName: 'New Show',
        status: 'RELEASING',
        anime: Anime(totalEpisodes: 12, nextAiringEpisode: 0),
      );
      expect(formatMediaInfo(ongoingEpZero), '0 / 12');

      final finishedShow = Media(
        id: 3,
        nameRomaji: 'Sentenced',
        userPreferredName: 'Sentenced to Be a Hero',
        status: 'FINISHED',
        anime: Anime(totalEpisodes: 12, nextAiringEpisode: null),
      );
      expect(formatMediaInfo(finishedShow), '12');

      final notYetReleased = Media(
        id: 4,
        nameRomaji: 'Upcoming',
        userPreferredName: 'Upcoming',
        status: 'NOT_YET_RELEASED',
        anime: Anime(totalEpisodes: 12, nextAiringEpisode: 0),
      );
      expect(formatMediaInfo(notYetReleased), '12');
    });
  });

  group('ApiCacheManager prefix invalidation', () {
    test('invalidatePrefix removes matching keys and preserves unrelated keys', () {
      final cache = ApiCacheManager.instance;
      cache.set('anilist_anime_page_WINTER_2026_false', {'a': 1});
      cache.set('anilist_anime_page_FALL_2026_false', {'b': 2});
      cache.set('anilist_manga_page', {'c': 3});

      cache.invalidatePrefix('anilist_anime_page');

      expect(cache.get('anilist_anime_page_WINTER_2026_false'), isNull);
      expect(cache.get('anilist_anime_page_FALL_2026_false'), isNull);
      expect(cache.get('anilist_manga_page'), {'c': 3});

      cache.invalidate('anilist_manga_page');
    });
  });
}
