import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weebverse/DataClass/Media.dart';
import 'package:weebverse/DataClass/Anime.dart';
import 'package:weebverse/DataClass/Manga.dart';
import 'package:weebverse/Adaptor/Media/Widgets/MediaCountdownPill.dart';
import 'package:weebverse/Screens/Detail/Widgets/Releasing.dart';
import 'package:weebverse/Theme/ThemeProvider.dart';
import 'package:provider/provider.dart';

void main() {
  group('MediaCountdownPill Widget & Timer Tests', () {
    testWidgets('Displays correct hours for show airing in 18 hours without 1000x multiplier bug',
        (tester) async {
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final targetSec = nowSec + 18 * 3600; // 18 hours in future

      final media = Media(
        id: 195516,
        nameRomaji: 'The Apothecary Diaries Season 3',
        userPreferredName: 'The Apothecary Diaries Season 3',
        status: 'RELEASING',
        cameFromContinue: true,
        airingAtTimestamp: targetSec,
        timeUntilAiring: 18 * 3600 * 1000, // 64,800,000 ms (< 100,000,000)
        anime: Anime(
          totalEpisodes: 12,
          nextAiringEpisode: 1, // Episode 1 aired, Ep 2 is upcoming
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                MediaCountdownPill(mediaInfo: media),
              ],
            ),
          ),
        ),
      );

      // Verify the countdown text starts with "Ep 2 • 17h" or "Ep 2 • 18h", and NEVER "790d"
      final textFinder = find.byType(Text);
      expect(textFinder, findsOneWidget);
      final textWidget = tester.widget<Text>(textFinder);
      expect(textWidget.data, contains('Ep 2 • 1'));
      expect(textWidget.data, contains('h'));
      expect(textWidget.data, isNot(contains('790d')));
      expect(textWidget.data, isNot(contains('d ')));
    });

    testWidgets('Displays days for show airing in 2 days and 12 hours', (tester) async {
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final targetSec = nowSec + (60 * 3600); // 2.5 days

      final media = Media(
        id: 189123,
        nameRomaji: 'Blue Box Season 2',
        userPreferredName: 'Blue Box Season 2',
        status: 'RELEASING',
        cameFromContinue: true,
        airingAtTimestamp: targetSec,
        anime: Anime(
          totalEpisodes: 12,
          nextAiringEpisode: 1,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                MediaCountdownPill(mediaInfo: media),
              ],
            ),
          ),
        ),
      );

      final textFinder = find.byType(Text);
      expect(textFinder, findsOneWidget);
      final textWidget = tester.widget<Text>(textFinder);
      expect(textWidget.data, contains('Ep 2 • 2d '));
    });

    testWidgets('Hides countdown badge for FINISHED anime', (tester) async {
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final targetSec = nowSec + 3600;

      final media = Media(
        id: 120377,
        nameRomaji: 'Cyberpunk: Edgerunners',
        userPreferredName: 'Cyberpunk: Edgerunners',
        status: 'FINISHED',
        cameFromContinue: true,
        airingAtTimestamp: targetSec,
        anime: Anime(totalEpisodes: 10, nextAiringEpisode: 0),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                MediaCountdownPill(mediaInfo: media),
              ],
            ),
          ),
        ),
      );

      // Should be completely hidden (SizedBox.shrink)
      expect(find.byType(Text), findsNothing);
    });

    testWidgets('Hides countdown badge for Manga media', (tester) async {
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final targetSec = nowSec + 3600;

      final media = Media(
        id: 213457,
        nameRomaji: 'Fool Night',
        userPreferredName: 'Fool Night',
        format: 'MANGA',
        status: 'RELEASING',
        cameFromContinue: true,
        airingAtTimestamp: targetSec,
        manga: Manga(totalChapters: 80),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                MediaCountdownPill(mediaInfo: media),
              ],
            ),
          ),
        ),
      );

      expect(find.byType(Text), findsNothing);
    });

    testWidgets('Hides countdown badge when episode has already aired (past timestamp)',
        (tester) async {
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final targetSec = nowSec - 3600; // 1 hour ago

      final media = Media(
        id: 111,
        nameRomaji: 'Past Show',
        userPreferredName: 'Past Show',
        status: 'RELEASING',
        cameFromContinue: true,
        airingAtTimestamp: targetSec,
        anime: Anime(totalEpisodes: 12, nextAiringEpisode: 1),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                MediaCountdownPill(mediaInfo: media),
              ],
            ),
          ),
        ),
      );

      expect(find.byType(Text), findsNothing);
    });

    testWidgets('Hides countdown badge when total episodes reached', (tester) async {
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final targetSec = nowSec + 3600;

      final media = Media(
        id: 222,
        nameRomaji: 'All Aired Show',
        userPreferredName: 'All Aired Show',
        status: 'RELEASING',
        cameFromContinue: true,
        airingAtTimestamp: targetSec,
        anime: Anime(totalEpisodes: 12, nextAiringEpisode: 12),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                MediaCountdownPill(mediaInfo: media),
              ],
            ),
          ),
        ),
      );

      expect(find.byType(Text), findsNothing);
    });
  });

  group('Media Serialization of airingAtTimestamp', () {
    test('airingAtTimestamp correctly serializes and deserializes', () {
      final media = Media(
        id: 9999,
        nameRomaji: 'Serial Test',
        userPreferredName: 'Serial Test',
        airingAtTimestamp: 1791554400,
        timeUntilAiring: 65711000,
      );

      final jsonMap = media.toJson();
      expect(jsonMap['airingAtTimestamp'], 1791554400);

      final encoded = jsonEncode(jsonMap);
      final decoded = jsonDecode(encoded) as Map<String, dynamic>;
      final restored = Media.fromJson(decoded);
      expect(restored.airingAtTimestamp, 1791554400);
      expect(restored.timeUntilAiring, 65711000);
    });
  });

  group('releasingIn Detail Widget Tests', () {
    testWidgets('releasingIn hides for manga or finished media', (tester) async {
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final futureSec = nowSec + 3600;

      final manga = Media(
        id: 301,
        nameRomaji: 'Manga Test',
        userPreferredName: 'Manga Test',
        format: 'MANGA',
        status: 'RELEASING',
        manga: Manga(totalChapters: 20),
        anime: Anime(nextAiringEpisodeTime: futureSec, nextAiringEpisode: 1),
      );

      final finishedAnime = Media(
        id: 302,
        nameRomaji: 'Finished Test',
        userPreferredName: 'Finished Test',
        status: 'FINISHED',
        anime: Anime(nextAiringEpisodeTime: futureSec, nextAiringEpisode: 1),
      );

      final pastAnime = Media(
        id: 303,
        nameRomaji: 'Past Test',
        userPreferredName: 'Past Test',
        status: 'RELEASING',
        anime: Anime(nextAiringEpisodeTime: nowSec - 3600, nextAiringEpisode: 1),
      );

      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => ThemeNotifier(),
          child: Builder(
            builder: (context) {
              final widgets1 = releasingIn(manga, context);
              final widgets2 = releasingIn(finishedAnime, context);
              final widgets3 = releasingIn(pastAnime, context);

              expect(widgets1, isEmpty);
              expect(widgets2, isEmpty);
              expect(widgets3, isEmpty);

              return const Placeholder();
            },
          ),
        ),
      );
    });
  });
}
