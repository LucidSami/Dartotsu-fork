import 'package:weebverse/Screens/Detail/Tabs/Watch/Functions/MediaNameAdapter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fuzzywuzzy/fuzzywuzzy.dart';

void main() {
  group('MediaNameAdapter', () {
    test('normalizes tags, sub/dub suffixes, and punctuation', () {
      expect(
        MediaNameAdapter.normalizeTitle('[SubsPlease] Solo Leveling (Dub) - (TV)'),
        equals('solo leveling'),
      );
      expect(
        MediaNameAdapter.normalizeTitle('Frieren: Beyond Journey\'s End!'),
        equals('frieren beyond journey s end'),
      );
    });

    test('stripSubtitle removes colon and spaced hyphen subtitles', () {
      expect(
        MediaNameAdapter.stripSubtitle('Re:Zero - Starting Life in Another World'),
        equals('Re:Zero'),
      );
      expect(
        MediaNameAdapter.stripSubtitle('Frieren: Beyond Journey\'s End'),
        equals('Frieren'),
      );
      expect(
        MediaNameAdapter.stripSubtitle('Bleach'),
        equals('Bleach'),
      );
    });

    test('findSeasonNumber and findEpisodeNumber parse common formats', () {
      expect(MediaNameAdapter.findSeasonNumber('Jujutsu Kaisen Season 2'), equals(2));
      expect(MediaNameAdapter.findSeasonNumber('Overlord S4'), equals(4));
      expect(MediaNameAdapter.findSeasonNumber('2nd Season'), equals(2));

      expect(MediaNameAdapter.findEpisodeNumber('Episode 12'), equals(12));
      expect(MediaNameAdapter.findEpisodeNumber('Ep. 04.5'), equals(4.5));
    });

    test('scoreMatch ranks exact normalized match highest and penalizes wrong season', () {
      int fuzzy(String a, String b) => ratio(a, b);

      final exactNormalized = MediaNameAdapter.scoreMatch(
        'Solo Leveling (Sub)',
        'Solo Leveling',
        fuzzy,
      );
      final rightSeason = MediaNameAdapter.scoreMatch(
        'Jujutsu Kaisen Season 2',
        'Jujutsu Kaisen Season 2',
        fuzzy,
      );
      final wrongSeason = MediaNameAdapter.scoreMatch(
        'Jujutsu Kaisen Season 1',
        'Jujutsu Kaisen Season 2',
        fuzzy,
      );

      expect(exactNormalized, equals(100));
      expect(rightSeason, greaterThan(wrongSeason));
    });

    test('setSubDub toggles sub/dub while preserving capitalization', () {
      expect(MediaNameAdapter.setSubDub('Dubbed', SubDubType.sub), equals('Subbed'));
      expect(MediaNameAdapter.setSubDub('Sub', SubDubType.dub), equals('Dub'));
      expect(MediaNameAdapter.setSubDub('soft-sub', SubDubType.dub), equals('dub'));
    });

    test('findPartNumber parses Part and Cour formats', () {
      expect(MediaNameAdapter.findPartNumber('Attack on Titan Part 2'), equals(2));
      expect(MediaNameAdapter.findPartNumber('86 Eighty Six 2nd Cour'), equals(2));
      expect(MediaNameAdapter.findPartNumber('Mushoku Tensei Cour 1'), equals(1));
      expect(MediaNameAdapter.findPartNumber('Bleach'), isNull);
    });

    test('scoreAgainstTitles scores across multiple titles and penalizes season/part mismatches', () {
      final targetTitles = ['Re:Zero -Starting Life in Another World- Season 2', 'ReZero S2'];

      final exactScore = MediaNameAdapter.scoreAgainstTitles(
        'ReZero Season 2',
        targetTitles,
      );
      final wrongSeasonScore = MediaNameAdapter.scoreAgainstTitles(
        'ReZero Season 1',
        targetTitles,
      );
      final missingSeasonScore = MediaNameAdapter.scoreAgainstTitles(
        'ReZero',
        targetTitles,
      );

      expect(exactScore, inInclusiveRange(0.0, 1.0));
      expect(exactScore, greaterThan(wrongSeasonScore));
      expect(exactScore, greaterThan(missingSeasonScore));

      final partTargets = ['Bleach: Thousand-Year Blood War Part 2'];
      final rightPart = MediaNameAdapter.scoreAgainstTitles(
        'Bleach Thousand Year Blood War Part 2',
        partTargets,
      );
      final wrongPart = MediaNameAdapter.scoreAgainstTitles(
        'Bleach Thousand Year Blood War Part 1',
        partTargets,
      );
      expect(rightPart, greaterThan(wrongPart));
    });
  });
}
