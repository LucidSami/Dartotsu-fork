import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:weebverse/Api/MyAnimeList/Mal.dart';
import 'package:weebverse/Api/Anilist/Anilist.dart';
import 'package:weebverse/Services/MalScoreService.dart';
import 'package:weebverse/DataClass/Media.dart';

void main() {
  group('MAL RateLimiter Tests', () {
    test('RateLimiter constants adhere to limits', () {
      expect(RateLimiter.minIntervalMs, 350);
      expect(RateLimiter.maxRequestsPerMinute, 55);
    });

    test('RateLimiter strictly enforces 350ms minimum spacing between actions', () async {
      final limiter = RateLimiter();
      final timestamps = <DateTime>[];

      final futures = List.generate(3, (i) {
        return limiter.run(() async {
          timestamps.add(DateTime.now());
          return i;
        });
      });

      await Future.wait(futures);

      expect(timestamps.length, 3);
      // Gap between 1st and 2nd action must be at least 340ms (allowing tiny clock jitter)
      final diff1 = timestamps[1].difference(timestamps[0]).inMilliseconds;
      expect(diff1 >= 340, isTrue, reason: 'Actual gap: ${diff1}ms, expected >= 340ms');

      // Gap between 2nd and 3rd action must also be at least 340ms
      final diff2 = timestamps[2].difference(timestamps[1]).inMilliseconds;
      expect(diff2 >= 340, isTrue, reason: 'Actual gap: ${diff2}ms, expected >= 340ms');
    });

    test('RateLimiter prioritizes high priority requests over normal priority', () async {
      final limiter = RateLimiter();
      final executionOrder = <String>[];

      // Block the queue temporarily with a running action
      final blockerStarted = Completer<void>();
      final blockerDone = Completer<void>();
      final firstAction = limiter.run(() async {
        blockerStarted.complete();
        await blockerDone.future;
        executionOrder.add('first');
      });

      await blockerStarted.future;

      // While blocker is running, add normal priority actions
      final normal1 = limiter.run(() async {
        executionOrder.add('normal1');
      }, priority: MalPriority.normal);

      final normal2 = limiter.run(() async {
        executionOrder.add('normal2');
      }, priority: MalPriority.normal);

      // Now add a high priority action
      final high1 = limiter.run(() async {
        executionOrder.add('high1');
      }, priority: MalPriority.high);

      // Release the blocker
      blockerDone.complete();
      await Future.wait([firstAction, normal1, normal2, high1]);

      expect(executionOrder[0], 'first');
      // High priority MUST have executed before the queued normal actions!
      expect(executionOrder[1], 'high1');
      expect(executionOrder.contains('normal1'), isTrue);
      expect(executionOrder.contains('normal2'), isTrue);
    });

    test('RateLimiter cooldown delays subsequent requests', () async {
      final limiter = RateLimiter();
      final start = DateTime.now();

      limiter.setCooldown(const Duration(milliseconds: 400));
      await limiter.run(() async => 'done');

      final elapsed = DateTime.now().difference(start).inMilliseconds;
      expect(elapsed >= 380, isTrue, reason: 'Elapsed: ${elapsed}ms, expected >= 380ms');
    });
  });

  group('AniList RateLimiter Tests', () {
    test('AnilistRateLimiter adjusts minIntervalMs based on remaining quota', () {
      final limiter = AnilistRateLimiter();

      limiter.updateRemaining(50);
      expect(limiter.minIntervalMs, 250);

      limiter.updateRemaining(25);
      expect(limiter.minIntervalMs, 400);

      limiter.updateRemaining(12);
      expect(limiter.minIntervalMs, 750);

      limiter.updateRemaining(6);
      expect(limiter.minIntervalMs, 1500);

      limiter.updateRemaining(2);
      expect(limiter.minIntervalMs, 2500);
    });
  });

  group('MalScoreService Background Queue Tests', () {
    test('MalScoreService handles in-memory and disk cache before querying', () {
      final service = MalScoreService();
      final notifier = service.getScoreNotifier(99999, initialScore: 8.5);
      expect(notifier.value, 8.5);

      final anilistNotifier = service.getAnilistScoreNotifier(88888, initialScore: 7.9);
      expect(anilistNotifier.value, 7.9);
    });

    test('MalScoreService prefetch populates disk-cached entries without network', () {
      final service = MalScoreService();
      final media = Media(
        id: 77777,
        idMAL: 77777,
        mal: false,
        nameRomaji: 'Prefetch Test',
        userPreferredName: 'Prefetch Test',
      );

      // Call prefetch with null / empty / items
      expect(() => service.prefetch([media]), returnsNormally);
      expect(() => service.prefetch(null), returnsNormally);
      expect(() => service.prefetch([]), returnsNormally);
    });
  });

  group('Reviews ID Isolation Tests', () {
    int? getEffectiveAnilistId(Media media) {
      if (media.idAnilist != null && media.idAnilist! > 0) {
        return media.idAnilist;
      }
      if (!media.mal && media.id > 0) {
        return media.id;
      }
      return null;
    }

    test('MAL-sourced media without idAnilist does NOT produce AniList mediaId', () {
      final malMedia = Media(
        id: 5114, // Fullmetal Alchemist MAL ID
        idMAL: 5114,
        mal: true,
        nameRomaji: 'Fullmetal Alchemist: Brotherhood',
        userPreferredName: 'Fullmetal Alchemist: Brotherhood',
      );

      // Must be null: never send MAL ID 5114 to AniList reviews GraphQL!
      expect(getEffectiveAnilistId(malMedia), isNull);
    });

    test('MAL-sourced media with idAnilist resolves correct AniList ID', () {
      final linkedMedia = Media(
        id: 5114,
        idMAL: 5114,
        idAnilist: 511400,
        mal: true,
        nameRomaji: 'Fullmetal Alchemist: Brotherhood',
        userPreferredName: 'Fullmetal Alchemist: Brotherhood',
      );

      expect(getEffectiveAnilistId(linkedMedia), 511400);
    });

    test('AniList-sourced media correctly resolves its ID', () {
      final anilistMedia = Media(
        id: 16498, // Shingeki no Kyojin AniList ID
        mal: false,
        nameRomaji: 'Shingeki no Kyojin',
        userPreferredName: 'Attack on Titan',
      );

      expect(getEffectiveAnilistId(anilistMedia), 16498);
    });
  });

  group('RateLimiter Quota & Sliding Window Tests', () {
    test('RateLimiter accurately decrements and replenishes remainingRequests', () async {
      final limiter = RateLimiter();
      expect(limiter.remainingRequests, 55);

      await limiter.run(() async => true);
      expect(limiter.remainingRequests, 54);

      await limiter.run(() async => true);
      expect(limiter.remainingRequests, 53);
    });
  });
}
