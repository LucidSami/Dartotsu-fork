import 'package:weebverse/Api/Anilist/AnilistQueries.dart';
import 'package:weebverse/Api/MyAnimeList/MalQueries.dart';
import 'package:weebverse/DataClass/Media.dart';
import 'package:weebverse/DataClass/SearchResults.dart';
import 'package:weebverse/Preferences/PrefManager.dart';
import 'package:weebverse/Theme/ThemeManager.dart';
import 'package:weebverse/Theme/ThemeProvider.dart';
import 'package:weebverse/Theme/Themes/saikou.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WeebVerse Theme Defaults & Saikou AMOLED', () {
    test('Default preferences select Saikou theme, Dark Mode, and AMOLED Black', () {
      expect(PrefName.theme.defaultValue, 'saikou');
      expect(PrefName.isOled.defaultValue, isTrue);
      expect(PrefName.isDarkMode.defaultValue, 1);
    });

    test('saikouLightTheme and saikouDarkTheme contain zero #00FF00 placeholders', () {
      const placeholder = Color(0xFF00FF00);
      for (final theme in [saikouLightTheme, saikouDarkTheme]) {
        final cs = theme.colorScheme;
        final colors = [
          cs.primary,
          cs.onPrimary,
          cs.primaryContainer,
          cs.onPrimaryContainer,
          cs.secondary,
          cs.onSecondary,
          cs.secondaryContainer,
          cs.onSecondaryContainer,
          cs.tertiary,
          cs.onTertiary,
          cs.tertiaryContainer,
          cs.onTertiaryContainer,
          cs.error,
          cs.onError,
          cs.errorContainer,
          cs.onErrorContainer,
          cs.surface,
          cs.onSurface,
          cs.outline,
          cs.inverseSurface,
          cs.inversePrimary,
          cs.shadow,
          cs.surfaceTint,
          cs.outlineVariant,
          cs.scrim,
        ];
        for (final color in colors) {
          expect(color, isNot(placeholder));
        }
      }
      expect(saikouDarkTheme.colorScheme.primary, const Color(0xFFFF5DAE));
      expect(saikouDarkTheme.colorScheme.tertiary, const Color(0xFFFF1744));
      expect(saikouLightTheme.colorScheme.primary, const Color(0xFFFF007F));
    });

    test('Default ThemeNotifier + getTheme produces pure AMOLED black + Saikou Dark', () {
      final notifier = ThemeNotifier();
      expect(notifier.theme, 'saikou');
      expect(notifier.isOled, isTrue);
      expect(notifier.isDarkMode, isTrue);

      final resolved = getTheme(null, notifier);
      expect(resolved.brightness, Brightness.dark);
      expect(resolved.scaffoldBackgroundColor, Colors.black);
      expect(resolved.canvasColor, Colors.black);
      expect(resolved.colorScheme.surface, Colors.black);
      expect(resolved.colorScheme.primary, const Color(0xFFFF5DAE));
      expect(resolved.colorScheme.tertiary, const Color(0xFFFF1744));
    });
  });

  group('AniList Search Query Builder & Escaping', () {
    test('buildAnilistSearchVariables auto-applies SEARCH_MATCH when text query has no explicit sort', () {
      final vars = buildAnilistSearchVariables(
        SearchResults(
          type: SearchType.ANIME,
          search: '  Frieren  ',
          page: 1,
        ),
        adultOnly: false,
      );
      expect(vars['search'], 'Frieren');
      expect(vars['sort'], ['SEARCH_MATCH', 'POPULARITY_DESC']);
      expect(vars.containsKey('isAdult'), isFalse);
    });

    test('buildAnilistSearchVariables preserves explicit sort and strips empty search', () {
      final vars = buildAnilistSearchVariables(
        SearchResults(
          type: SearchType.MANGA,
          search: '   ',
          sort: 'SCORE_DESC',
          startYear: 2024,
        ),
        adultOnly: true,
      );
      expect(vars.containsKey('search'), isFalse);
      expect(vars['sort'], 'SCORE_DESC');
      expect(vars['isAdult'], isTrue);
      expect(vars['yearGreater'], 20240000);
      expect(vars['yearLesser'], 20250000);
    });

    test('escapeGraphQlString safely escapes quotes, backslashes, and newlines', () {
      expect(
        escapeGraphQlString('Fate\\stay "night"\n'),
        r'Fate\\stay \"night\"\n',
      );
    });
  });

  group('MAL Search URL Builder & Client-Side Filters', () {
    test('buildMalSearchUrl uses seasonal endpoint for Anime when season & seasonYear are set', () {
      final url = buildMalSearchUrl(
        SearchResults(
          type: SearchType.ANIME,
          season: 'SPRING',
          seasonYear: 2026,
          page: 1,
        ),
      );
      expect(url, contains('/v2/anime/season/2026/spring'));
      expect(url, contains('sort=anime_num_list_users'));
      expect(url, contains('alternative_titles'));
    });

    test('buildMalSearchUrl guards invalid manga ranking types and maps one_shot -> oneshots', () {
      final guardedUrl = buildMalSearchUrl(
        SearchResults(
          type: SearchType.MANGA,
          sort: 'airing',
          page: 1,
        ),
      );
      expect(guardedUrl, contains('/v2/manga/ranking'));
      expect(guardedUrl, contains('ranking_type=all'));

      final oneShotUrl = buildMalSearchUrl(
        SearchResults(
          type: SearchType.MANGA,
          format: 'one_shot',
          page: 1,
        ),
      );
      expect(oneShotUrl, contains('ranking_type=oneshots'));
    });

    test('buildMalSearchUrl computes non-overlapping pagination offset from fetchLimit', () {
      final url = buildMalSearchUrl(
        SearchResults(
          type: SearchType.MANGA,
          genres: ['Action'],
          page: 2,
          perPage: 25,
        ),
      );
      expect(url, contains('limit=50'));
      expect(url, contains('offset=50'));
    });

    test('buildMalSearchUrl falls back cleanly for < 3 char query and truncates > 64 char query', () {
      final shortUrl = buildMalSearchUrl(
        SearchResults(
          type: SearchType.ANIME,
          search: '86',
          page: 1,
        ),
      );
      expect(shortUrl, contains('/v2/anime/ranking'));
      expect(shortUrl, contains('ranking_type=bypopularity'));
      expect(shortUrl, contains('limit=100'));

      final longQuery = List.filled(80, 'a').join();
      final longUrl = buildMalSearchUrl(
        SearchResults(
          type: SearchType.ANIME,
          search: longQuery,
          page: 1,
        ),
      );
      final encodedPart = Uri.parse(longUrl).queryParameters['q'] ?? '';
      expect(encodedPart.length, 64);
    });

    test('filterMalSearchResults filters accurately by short query, genre, format, status, and onList', () {
      final items = [
        Media(
          id: 1,
          name: '86: Eighty-Six',
          nameRomaji: '86',
          userPreferredName: '86',
          format: 'TV',
          status: 'FINISHED',
          genres: ['Action', 'Drama', 'Sci-Fi'],
          userStatus: 'COMPLETED',
        ),
        Media(
          id: 2,
          name: 'Other Movie',
          nameRomaji: 'Other Movie',
          userPreferredName: 'Other Movie',
          format: 'MOVIE',
          status: 'RELEASING',
          genres: ['Comedy'],
          userStatus: '',
        ),
      ];

      final filtered = filterMalSearchResults(
        items,
        SearchResults(
          type: SearchType.ANIME,
          search: '86',
          genres: ['Action', 'Sci-Fi'],
          format: 'tv',
          status: 'finished',
          onList: true,
        ),
      );

      expect(filtered.length, 1);
      expect(filtered.first.id, 1);
    });
  });
}
