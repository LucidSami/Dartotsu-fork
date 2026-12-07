import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../Api/Anilist/Anilist.dart';
import '../Api/MyAnimeList/Mal.dart';
import '../DataClass/Media.dart';
import '../Preferences/PrefManager.dart';

class MalScoreService {
  static final MalScoreService _instance = MalScoreService._internal();
  factory MalScoreService() => _instance;
  MalScoreService._internal();

  static const double scoreNotFound = -1.0;

  // Shared pooled HTTP client with Keep-Alive connection reuse for AniList batching
  static final http.Client _client = http.Client();

  // MAL Score Cache & State
  final Map<int, double> _scoreCache = {};
  final Map<int, Completer<double?>> _pendingMalCompleters = {};
  final Map<int, ValueNotifier<double?>> _scoreNotifiers = {};

  // Background queue management to avoid flooding the rate limiter
  static const int _maxPendingBackground = 10;
  final List<int> _pendingBackgroundQueue = [];

  // AniList Score Cache & State
  final Map<int, double> _anilistScoreCache = {};
  final Map<int, Completer<double?>> _pendingAnilistCompleters = {};
  final Map<int, ValueNotifier<double?>> _anilistScoreNotifiers = {};
  final Set<int> _anilistBatchSet = {};
  Timer? _anilistBatchTimer;
  bool _isFlushingAnilistBatch = false;

  ValueNotifier<double?> getScoreNotifier(int malId, {double? initialScore}) {
    if (!_scoreNotifiers.containsKey(malId)) {
      final diskScore = _scoreCache[malId] ?? loadCustomData<double>('mal_score_$malId');
      if (diskScore != null) _scoreCache[malId] = diskScore;
      _scoreNotifiers[malId] = ValueNotifier<double?>(initialScore ?? diskScore);
    }
    if (initialScore != null && initialScore > 0 && (_scoreCache[malId] == null || _scoreCache[malId]! <= 0)) {
      _scoreCache[malId] = initialScore;
      saveCustomData('mal_score_$malId', initialScore);
      _scoreNotifiers[malId]!.value = initialScore;
    }
    return _scoreNotifiers[malId]!;
  }

  ValueNotifier<double?> getAnilistScoreNotifier(int malId, {double? initialScore}) {
    if (!_anilistScoreNotifiers.containsKey(malId)) {
      final diskScore = _anilistScoreCache[malId] ?? loadCustomData<double>('anilist_score_$malId');
      if (diskScore != null) _anilistScoreCache[malId] = diskScore;
      _anilistScoreNotifiers[malId] = ValueNotifier<double?>(initialScore ?? diskScore);
    }
    if (initialScore != null && initialScore > 0 && (_anilistScoreCache[malId] == null || _anilistScoreCache[malId]! <= 0)) {
      _anilistScoreCache[malId] = initialScore;
      saveCustomData('anilist_score_$malId', initialScore);
      _anilistScoreNotifiers[malId]!.value = initialScore;
    }
    return _anilistScoreNotifiers[malId]!;
  }

  /// Prepopulates scores from local persistent disk cache only.
  /// Never makes network requests.
  void prefetch(List<Media>? list) {
    if (list == null || list.isEmpty) return;
    for (final media in list) {
      final malId = media.idMAL ?? (media.mal ? media.id : null);
      if (malId != null && malId > 0) {
        if (media.mal) {
          if (!_anilistScoreCache.containsKey(malId)) {
            final disk = loadCustomData<double>('anilist_score_$malId');
            if (disk != null) {
              _anilistScoreCache[malId] = disk;
              _anilistScoreNotifiers[malId]?.value = disk;
            }
          }
        } else {
          if (media.malScore == null && !_scoreCache.containsKey(malId)) {
            final disk = loadCustomData<double>('mal_score_$malId');
            if (disk != null) {
              _scoreCache[malId] = disk;
              _scoreNotifiers[malId]?.value = disk;
            }
          }
        }
      }
    }
  }

  /// Fetches MAL score for a given MAL ID through Mal.instance.executeQuery and RateLimiter.
  /// Primary requests (e.g. current Info screen) run with MalPriority.high.
  /// Background requests (e.g. carousel cards) run with MalPriority.normal and are capped at 10 items.
  Future<double?> fetchMalScore(int malId, {bool isAnime = true, bool isPrimary = false}) async {
    // 1. Check in-memory cache
    if (_scoreCache.containsKey(malId)) {
      final val = _scoreCache[malId]!;
      return (val > 0) ? val : null;
    }

    // 2. Check persistent disk cache
    final diskScore = loadCustomData<double>('mal_score_$malId');
    if (diskScore != null) {
      _scoreCache[malId] = diskScore;
      _scoreNotifiers[malId]?.value = diskScore;
      return (diskScore > 0) ? diskScore : null;
    }

    // 3. De-duplicate inflight request
    if (_pendingMalCompleters.containsKey(malId)) {
      return _pendingMalCompleters[malId]!.future;
    }

    // 4. If background card request, cap pending queue to prevent flood
    if (!isPrimary) {
      if (_pendingBackgroundQueue.length >= _maxPendingBackground) {
        final oldestId = _pendingBackgroundQueue.removeAt(0);
        final oldCompleter = _pendingMalCompleters.remove(oldestId);
        if (oldCompleter != null && !oldCompleter.isCompleted) {
          oldCompleter.complete(null);
        }
      }
      _pendingBackgroundQueue.add(malId);
    }

    final completer = Completer<double?>();
    _pendingMalCompleters[malId] = completer;

    _executeMalScore(malId, isAnime, isPrimary, completer);

    return completer.future;
  }

  Future<void> _executeMalScore(
    int malId,
    bool isAnime,
    bool isPrimary,
    Completer<double?> completer,
  ) async {
    try {
      final type = isAnime ? 'anime' : 'manga';
      final url = 'https://api.myanimelist.net/v2/$type/$malId?fields=mean';
      final priority = isPrimary ? MalPriority.high : MalPriority.normal;

      final res = await Mal.executeQuery<Map<String, dynamic>>(
        url,
        priority: priority,
      );

      if (res != null) {
        if (res['mean'] != null) {
          final score = (res['mean'] as num).toDouble();
          _scoreCache[malId] = score;
          saveCustomData('mal_score_$malId', score);
          _scoreNotifiers[malId]?.value = score;
          if (!completer.isCompleted) completer.complete(score);
        } else {
          // Persistent negative caching only when MAL confirms entry exists without a score
          _scoreCache[malId] = scoreNotFound;
          saveCustomData('mal_score_$malId', scoreNotFound);
          _scoreNotifiers[malId]?.value = scoreNotFound;
          if (!completer.isCompleted) completer.complete(null);
        }
      } else {
        // Transient network / 429 failure: do not permanently cache scoreNotFound
        if (!completer.isCompleted) completer.complete(null);
      }
    } catch (_) {
      if (!completer.isCompleted) completer.complete(null);
    } finally {
      _pendingBackgroundQueue.remove(malId);
      _pendingMalCompleters.remove(malId);
    }
  }

  /// Fetches AniList score for a given MAL ID using high-speed GraphQL batching.
  /// Collects up to 50 IDs and resolves them in a single network request.
  Future<double?> fetchAnilistScore(int malId) async {
    // 1. Check in-memory cache
    if (_anilistScoreCache.containsKey(malId)) {
      final val = _anilistScoreCache[malId]!;
      return (val > 0) ? val : null;
    }

    // 2. Check persistent disk cache
    final diskScore = loadCustomData<double>('anilist_score_$malId');
    if (diskScore != null) {
      _anilistScoreCache[malId] = diskScore;
      _anilistScoreNotifiers[malId]?.value = diskScore;
      return (diskScore > 0) ? diskScore : null;
    }

    // 3. De-duplicate inflight request
    if (_pendingAnilistCompleters.containsKey(malId)) {
      return _pendingAnilistCompleters[malId]!.future;
    }

    final completer = Completer<double?>();
    _pendingAnilistCompleters[malId] = completer;

    _anilistBatchSet.add(malId);
    _scheduleAnilistBatch();

    return completer.future;
  }

  void _scheduleAnilistBatch() {
    if (_anilistBatchSet.length >= 50) {
      _anilistBatchTimer?.cancel();
      _flushAnilistBatch();
    } else if (_anilistBatchTimer == null || !_anilistBatchTimer!.isActive) {
      _anilistBatchTimer = Timer(const Duration(milliseconds: 50), () {
        _flushAnilistBatch();
      });
    }
  }

  Future<void> _flushAnilistBatch() async {
    if (_isFlushingAnilistBatch || _anilistBatchSet.isEmpty) return;
    _isFlushingAnilistBatch = true;

    final batch = _anilistBatchSet.take(50).toList();
    for (final id in batch) {
      _anilistBatchSet.remove(id);
    }

    try {
      // Coordinate with Anilist rate limiter
      await Anilist.rateLimiter.waitForSlot();

      const query = '''
        query (\$ids: [Int]) {
          Page(page: 1, perPage: 50) {
            media(idMal_in: \$ids) {
              idMal
              meanScore
              averageScore
            }
          }
        }
      ''';
      final url = Uri.parse('https://graphql.anilist.co/');
      final headers = {
        'Content-Type': 'application/json; charset=UTF-8',
        'Accept': 'application/json',
      };
      final body = jsonEncode({
        'query': query,
        'variables': {'ids': batch},
      });

      final res = await _client.post(url, headers: headers, body: body).timeout(const Duration(seconds: 8));

      // Update AniList rate limiter spacing from response headers
      final remainingHeader = res.headers['x-ratelimit-remaining'] ?? res.headers['X-RateLimit-Remaining'];
      final remaining = int.tryParse(remainingHeader ?? '');
      if (remaining != null) {
        Anilist.rateLimiter.updateRemaining(remaining);
      }

      final foundIds = <int>{};
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final mediaList = data?['data']?['Page']?['media'] as List<dynamic>?;
        if (mediaList != null) {
          for (final item in mediaList) {
            final idMal = item['idMal'] as int?;
            if (idMal != null) {
              foundIds.add(idMal);
              final raw = (item['meanScore'] ?? item['averageScore']) as num?;
              final score = (raw != null && raw > 0) ? (raw.toDouble() / 10.0) : scoreNotFound;
              _anilistScoreCache[idMal] = score;
              saveCustomData('anilist_score_$idMal', score);
              _anilistScoreNotifiers[idMal]?.value = score;
              final completer = _pendingAnilistCompleters.remove(idMal);
              if (completer != null && !completer.isCompleted) {
                completer.complete((score > 0) ? score : null);
              }
            }
          }
        }
      } else if (res.statusCode == 429) {
        final retryHeader = res.headers['retry-after'] ?? res.headers['Retry-After'];
        final resetHeader = res.headers['x-ratelimit-reset'] ?? res.headers['X-RateLimit-Reset'];
        final retrySec = int.tryParse(retryHeader ?? '') ?? 60;
        final currentEpoch = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        final resetTimestamp = int.tryParse(resetHeader ?? '');
        final waitSec = (resetTimestamp != null && resetTimestamp > currentEpoch)
            ? (resetTimestamp - currentEpoch).clamp(5, 65)
            : retrySec.clamp(5, 65);

        debugPrint("AniList batch 429 hit, setting rate limiter cooldown for ${waitSec}s...");
        Anilist.rateLimiter.setCooldown(DateTime.now().add(Duration(seconds: waitSec)));
        _anilistBatchSet.addAll(batch);
        await Future.delayed(Duration(seconds: waitSec));
        _isFlushingAnilistBatch = false;
        _scheduleAnilistBatch();
        return;
      }

      // Any ID not in the GraphQL response has no score on AniList
      for (final id in batch) {
        if (!foundIds.contains(id)) {
          _anilistScoreCache[id] = scoreNotFound;
          saveCustomData('anilist_score_$id', scoreNotFound);
          _anilistScoreNotifiers[id]?.value = scoreNotFound;
          final completer = _pendingAnilistCompleters.remove(id);
          if (completer != null && !completer.isCompleted) {
            completer.complete(null);
          }
        }
      }
    } catch (e) {
      debugPrint("AniList batch query exception: $e");
      for (final id in batch) {
        final completer = _pendingAnilistCompleters.remove(id);
        if (completer != null && !completer.isCompleted) {
          completer.complete(null);
        }
      }
    } finally {
      _isFlushingAnilistBatch = false;
      if (_anilistBatchSet.isNotEmpty) {
        Future.delayed(const Duration(milliseconds: 200), () => _scheduleAnilistBatch());
      }
    }
  }

  void clearCache() {
    _scoreCache.clear();
    _scoreNotifiers.clear();
    _anilistScoreCache.clear();
    _anilistScoreNotifiers.clear();
    _pendingBackgroundQueue.clear();
    _pendingMalCompleters.clear();
    _pendingAnilistCompleters.clear();
  }
}
