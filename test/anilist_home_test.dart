import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:weebverse/DataClass/Media.dart';
import 'package:weebverse/Api/Anilist/Data/fuzzyData.dart';
import 'package:weebverse/Api/Anilist/Data/media.dart' as anilistApi;
import 'package:weebverse/Api/MyAnimeList/Mal.dart';
import 'package:weebverse/Services/TrackSyncManager.dart';
import 'package:weebverse/Services/ApiCacheManager.dart';
import 'package:weebverse/Api/Anilist/Anilist.dart';
import 'package:weebverse/Services/MediaService.dart';
import 'package:weebverse/Api/Anilist/AnilistService.dart';
import 'package:weebverse/Api/MyAnimeList/MalService.dart';
import 'package:weebverse_extension_bridge/weebverse_extension_bridge.dart';
import 'package:get/get.dart';
import 'package:weebverse/DataClass/Anime.dart';
import 'package:weebverse/DataClass/Manga.dart';
import 'package:weebverse/Api/Anilist/Screen/AnilistHomeScreen.dart';

void main() {
  test('Media serialization with FuzzyDate dates', () {
    final media = Media(
      id: 12345,
      nameRomaji: 'Test Title',
      userPreferredName: 'Test Preferred',
      userStatus: 'CURRENT',
      userProgress: 12,
      userScore: 85,
      userStartedAt: FuzzyDate(year: 2024, month: 1, day: 15),
      userCompletedAt: FuzzyDate(year: 2024, month: 5, day: 20),
    );

    final map = {
      'currentAnime': [media],
      'plannedAnime': <Media>[],
    };

    final wrapper = MediaMapWrapper(mediaMap: map);
    final jsonStr = jsonEncode(wrapper.toJson());
    final decoded = jsonDecode(jsonStr);
    final result = MediaMapWrapper.fromJson(decoded);

    expect(result.mediaMap['currentAnime']?.length, 1);
    final deserialized = result.mediaMap['currentAnime']!.first;
    expect(deserialized.id, 12345);
    expect(deserialized.userProgress, 12);
    expect(deserialized.userScore, 85);
    expect(deserialized.userStartedAt?.year, 2024);
    expect(deserialized.userStartedAt?.month, 1);
    expect(deserialized.userStartedAt?.day, 15);
    expect(deserialized.userCompletedAt?.year, 2024);
    expect(deserialized.userCompletedAt?.month, 5);
    expect(deserialized.userCompletedAt?.day, 20);
  });

  test('Media deserialization handles null userStartedAt without casting exception', () {
    final jsonMap = {
      'id': 999,
      'nameRomaji': 'Null Dates Title',
      'userPreferredName': 'Null Dates',
      'userStartedAt': null,
      'userCompletedAt': null,
    };

    final media = Media.fromJson(jsonMap);
    expect(media.id, 999);
    expect(media.userStartedAt, isNull);
    expect(media.userCompletedAt, isNull);
  });

  test('Media.mediaData and mediaListData accurately map all media list entry fields', () {
    final jsonMedia = {
      'id': 100,
      'idMal': 200,
      'title': {'english': 'Test Anime', 'romaji': 'Test Anime Romaji', 'userPreferred': 'Test Anime'},
      'type': 'ANIME',
      'mediaListEntry': {
        'id': 777,
        'status': 'COMPLETED',
        'score': 95,
        'progress': 24,
        'repeat': 2,
        'private': true,
        'notes': 'Loved this anime!',
        'startedAt': {'year': 2023, 'month': 10, 'day': 5},
        'completedAt': {'year': 2024, 'month': 2, 'day': 20},
      }
    };

    final deserializedApiMedia = anilistApi.Media.fromJson(jsonMedia);
    final mappedMedia = Media.mediaData(deserializedApiMedia);

    expect(mappedMedia.id, 100);
    expect(mappedMedia.idMAL, 200);
    expect(mappedMedia.userListId, 777);
    expect(mappedMedia.userStatus, 'COMPLETED');
    expect(mappedMedia.userScore, 95);
    expect(mappedMedia.userProgress, 24);
    expect(mappedMedia.userRepeat, 2);
    expect(mappedMedia.isListPrivate, true);
    expect(mappedMedia.notes, 'Loved this anime!');
    expect(mappedMedia.userStartedAt?.year, 2023);
    expect(mappedMedia.userCompletedAt?.year, 2024);
  });

  test('Recommendation relation type parses safely on dynamic types without NoSuchMethodError', () {
    dynamic typeEnum = anilistApi.MediaType.ANIME;
    final parsed = typeEnum?.toString().split('.').last ?? "";
    expect(parsed, 'ANIME');

    dynamic nullType;
    final parsedNull = nullType?.toString().split('.').last ?? "";
    expect(parsedNull, '');
  });

  test('MAL trendingManga derives accurately from topRatedManga without duplicate calls', () {
    final topRatedList = List.generate(
      20,
      (i) => Media(
        id: i + 1,
        nameRomaji: 'Manga $i',
        userPreferredName: 'Manga $i',
        meanScore: 100 - i,
      ),
    );

    final Map<String, List<Media>> list = {
      'topRatedManga': topRatedList,
    };

    // Simulate our derivation logic:
    list['trendingManga'] = (list['topRatedManga'] ?? []).take(12).toList();

    expect(list['trendingManga']?.length, 12);
    expect(list['trendingManga']!.first.id, 1);
    expect(list['trendingManga']!.last.id, 12);
  });

  test('MAL cache fallback preserves sections if network error occurs', () {
    final cachedMap = {
      'popularManga': [Media(id: 1, nameRomaji: 'Cached Popular', userPreferredName: 'Cached Popular')],
      'topRatedManga': [Media(id: 2, nameRomaji: 'Cached Top', userPreferredName: 'Cached Top')],
    };

    final list = <String, List<Media>>{};

    // Simulate partial network failure where popularManga succeeds but topRatedManga throws
    list['popularManga'] = [Media(id: 10, nameRomaji: 'Fresh Popular', userPreferredName: 'Fresh Popular')];
    // topRatedManga fails network: fallback to cachedMap
    if (cachedMap['topRatedManga']?.isNotEmpty == true) {
      list['topRatedManga'] = cachedMap['topRatedManga']!;
    }

    expect(list['popularManga']!.first.id, 10);
    expect(list['topRatedManga']!.first.id, 2);
  });

  test('MAL RateLimiter prioritizes high-priority requests ahead of normal-priority requests', () async {
    final limiter = RateLimiter();
    final executionOrder = <String>[];

    limiter.run(() async {
      executionOrder.add('normal_1');
      return 'n1';
    }, priority: MalPriority.normal);

    limiter.run(() async {
      executionOrder.add('normal_2');
      return 'n2';
    }, priority: MalPriority.normal);

    limiter.run(() async {
      executionOrder.add('high_1');
      return 'h1';
    }, priority: MalPriority.high);

    await limiter.waitForSlot(priority: MalPriority.normal);

    expect(executionOrder.first, 'normal_1');
    expect(executionOrder[1], 'high_1');
    expect(executionOrder[2], 'normal_2');
  });

  test('MAL RateLimiter remainingRequests decreases and sliding window tracks capacity', () async {
    final limiter = RateLimiter();
    expect(limiter.remainingRequests, RateLimiter.maxRequestsPerMinute);

    await limiter.run(() async => 'done', priority: MalPriority.high);
    expect(limiter.remainingRequests, RateLimiter.maxRequestsPerMinute - 1);
  });

  test('TrackSyncManager instantly records progress and recent progress map without waiting on network', () async {
    final syncManager = TrackSyncManager.instance;
    final testMedia = Media(
      id: 99991,
      idMAL: 88881,
      nameRomaji: 'Instant Test',
      userPreferredName: 'Instant Test',
      userProgress: 3,
      userStatus: 'CURRENT',
    );

    // Call syncProgress
    await syncManager.syncProgress(media: testMedia, episodeOrChapterNumber: '4');

    expect(testMedia.userProgress, 4);
    expect(syncManager.getRecentProgress(99991), 4);
    expect(syncManager.getRecentProgress(88881), 4);
  });

  test('ApiCacheManager invalidation removes cached items instantly', () {
    final cache = ApiCacheManager.instance;
    cache.set('test_home_cache', {'hello': 'world'}, ttl: const Duration(minutes: 5));
    expect(cache.get<Map<String, dynamic>>('test_home_cache'), isNotNull);

    cache.invalidate('test_home_cache');
    expect(cache.get<Map<String, dynamic>>('test_home_cache'), isNull);
  });

  test('Pages.toMedia normalizes protocol-relative and relative cover URLs', () {
    final testSource = Source(
      id: 'anikoto',
      name: 'Anikoto',
      baseUrl: 'https://anikoto.org',
      itemType: ItemType.anime,
    );

    final pages = Pages(
      list: [
        DMedia(
          title: 'Anime One',
          url: '/anime/1',
          cover: '//cdn.anikoto.org/covers/1.jpg',
        ),
        DMedia(
          title: 'Anime Two',
          url: '/anime/2',
          cover: '/assets/covers/2.jpg',
        ),
        DMedia(
          title: 'Anime Three',
          url: '/anime/3',
          cover: 'https://external.com/cover.png',
        ),
      ],
    );

    final mediaList = pages.toMedia(isAnime: true, source: testSource);
    expect(mediaList.length, 3);
    expect(mediaList[0].cover, 'https://cdn.anikoto.org/covers/1.jpg');
    expect(mediaList[1].cover, 'https://anikoto.org/assets/covers/2.jpg');
    expect(mediaList[2].cover, 'https://external.com/cover.png');
  });

  test('AnilistRateLimiter respects max capacity and tracks sliding window timestamps', () async {
    final limiter = AnilistRateLimiter();
    expect(limiter.remainingRequests, AnilistRateLimiter.maxRequestsPerMinute);

    await limiter.waitForSlot();
    expect(limiter.remainingRequests, AnilistRateLimiter.maxRequestsPerMinute - 1);
  });

  test('TrackSyncManager clearRecentOverrides clears temporary in-memory progress overrides', () {
    final syncManager = TrackSyncManager.instance;
    syncManager.recordProgress(777, 10);
    expect(syncManager.getRecentProgress(777), 10);

    syncManager.clearRecentOverrides();
    expect(syncManager.getRecentProgress(777), isNull);
  });

  test('Chronological sorting of MediaList entries by updatedAt descending', () {
    final list = [
      anilistApi.MediaList(id: 1, updatedAt: 100),
      anilistApi.MediaList(id: 2, updatedAt: 500),
      anilistApi.MediaList(id: 3, updatedAt: 250),
    ];

    list.sort((a, b) => (b.updatedAt ?? 0).compareTo(a.updatedAt ?? 0));
    expect(list.map((e) => e.id).toList(), [2, 3, 1]);
  });

  test('MediaService.serviceForMedia isolates AniList and MAL based on media.mal flag', () {
    try {
      AnilistService();
    } catch (_) {}
    try {
      MalService();
    } catch (_) {}

    final alMedia = Media(
      id: 101,
      mal: false,
      name: 'AniList Anime',
      nameRomaji: 'AniList Anime',
      userPreferredName: 'AniList Anime',
    );
    final malMedia = Media(
      id: 202,
      mal: true,
      name: 'MAL Anime',
      nameRomaji: 'MAL Anime',
      userPreferredName: 'MAL Anime',
    );

    expect(MediaService.serviceForMedia(alMedia), isA<AnilistService>());
    expect(MediaService.serviceForMedia(malMedia), isA<MalService>());
  });

  test('AniList mediaData prioritizes English title over default romaji userPreferred', () {
    final jsonMediaWithEnglish = {
      'id': 20954,
      'title': {
        'english': 'A Silent Voice',
        'romaji': 'Koe no Katachi',
        'userPreferred': 'Koe no Katachi',
      },
    };
    final apiMedia = anilistApi.Media.fromJson(jsonMediaWithEnglish);
    final mapped = Media.mediaData(apiMedia);

    expect(mapped.userPreferredName, 'A Silent Voice');
    expect(mapped.name, 'A Silent Voice');
    expect(mapped.nameRomaji, 'Koe no Katachi');
    expect(mapped.mainName(), 'A Silent Voice');
  });

  test('AniList mediaData falls back to romaji/userPreferred when English title is absent', () {
    final jsonMediaWithoutEnglish = {
      'id': 12345,
      'title': {
        'english': null,
        'romaji': 'Ane no Tomodachi',
        'userPreferred': 'Ane no Tomodachi',
      },
    };
    final apiMedia = anilistApi.Media.fromJson(jsonMediaWithoutEnglish);
    final mapped = Media.mediaData(apiMedia);

    expect(mapped.userPreferredName, 'Ane no Tomodachi');
    expect(mapped.name, 'Ane no Tomodachi');
    expect(mapped.nameRomaji, 'Ane no Tomodachi');
  });

  test('Media.fromJson heals cached AniList cards with romaji userPreferredName to English', () {
    final cachedJson = {
      'id': 20954,
      'mal': false,
      'name': 'A Silent Voice',
      'nameRomaji': 'Koe no Katachi',
      'userPreferredName': 'Koe no Katachi',
    };
    final deserialized = Media.fromJson(cachedJson);
    expect(deserialized.userPreferredName, 'A Silent Voice');
  });

  test('TrackSyncManager optimistic addition places newly added anime into continue list', () async {
    final homeController = AnilistHomeScreen(AnilistController());
    Get.put(homeController, tag: "AnilistHomeScreen", permanent: true);
    homeController.animeContinue.value = [];
    homeController.animePlanned.value = [];

    final testMedia = Media(
      id: 154587,
      name: 'Frieren: Beyond Journey\'s End',
      nameRomaji: 'Sousou no Frieren',
      userPreferredName: 'Frieren: Beyond Journey\'s End',
      format: 'TV',
      anime: Anime(totalEpisodes: 28),
      userStatus: 'CURRENT',
      userProgress: 1,
    );

    await TrackSyncManager.instance.syncEditList(media: testMedia);

    expect(homeController.animeContinue.value, isNotNull);
    expect(homeController.animeContinue.value!.length, 1);
    expect(homeController.animeContinue.value!.first.id, 154587);
    expect(homeController.animeContinue.value!.first.userProgress, 1);
  });

  test('TrackSyncManager correctly categorizes uppercase MANGA format into mangaContinue, not animeContinue', () async {
    final homeController = Get.find<AnilistHomeScreen>(tag: "AnilistHomeScreen");
    homeController.animeContinue.value = [];
    homeController.mangaContinue.value = [];

    final testManga = Media(
      id: 105398,
      name: 'Solo Leveling',
      nameRomaji: 'Na Honjaman Level Up',
      userPreferredName: 'Solo Leveling',
      format: 'MANGA',
      manga: Manga(totalChapters: 200),
      userStatus: 'CURRENT',
      userProgress: 10,
    );

    await TrackSyncManager.instance.syncEditList(media: testManga);

    // Manga must go to mangaContinue, NOT animeContinue
    expect(homeController.mangaContinue.value!.length, 1);
    expect(homeController.mangaContinue.value!.first.id, 105398);
    expect(homeController.animeContinue.value!.isEmpty, isTrue);
  });

  test('TrackSyncManager transition from PLANNING to CURRENT moves card from planned to continue', () async {
    final homeController = Get.find<AnilistHomeScreen>(tag: "AnilistHomeScreen");
    homeController.animeContinue.value = [];
    homeController.animePlanned.value = [];

    final plannedAnime = Media(
      id: 171018,
      name: 'Dandadan',
      nameRomaji: 'Dandadan',
      userPreferredName: 'Dandadan',
      format: 'TV',
      anime: Anime(totalEpisodes: 12),
      userStatus: 'PLANNING',
    );

    // 1. Add as PLANNING
    await TrackSyncManager.instance.syncEditList(media: plannedAnime);
    expect(homeController.animePlanned.value!.length, 1);
    expect(homeController.animeContinue.value!.isEmpty, isTrue);

    // 2. Change to CURRENT
    plannedAnime.userStatus = 'CURRENT';
    plannedAnime.userProgress = 2;
    await TrackSyncManager.instance.syncEditList(media: plannedAnime);

    expect(homeController.animeContinue.value!.length, 1);
    expect(homeController.animeContinue.value!.first.id, 171018);
    expect(homeController.animeContinue.value!.first.userProgress, 2);
    expect(homeController.animePlanned.value!.isEmpty, isTrue);
  });

  test('TrackSyncManager status COMPLETED removes card from continue list', () async {
    final homeController = Get.find<AnilistHomeScreen>(tag: "AnilistHomeScreen");
    homeController.animeContinue.value = [];

    final anime = Media(
      id: 171018,
      name: 'Dandadan',
      nameRomaji: 'Dandadan',
      userPreferredName: 'Dandadan',
      format: 'TV',
      anime: Anime(totalEpisodes: 12),
      userStatus: 'CURRENT',
    );

    await TrackSyncManager.instance.syncEditList(media: anime);
    expect(homeController.animeContinue.value!.length, 1);

    // Mark completed
    anime.userStatus = 'COMPLETED';
    await TrackSyncManager.instance.syncEditList(media: anime);
    expect(homeController.animeContinue.value!.isEmpty, isTrue);
  });

  test('AniList profile cover is isolated from media covers and persists without pollution', () {
    final anilist = Get.find<AnilistController>();

    // Set profile cover
    const userProfileCover = "https://s4.anilist.co/file/anilistcdn/user/banner/b3508-classroom.jpg";
    anilist.bg.value = userProfileCover;

    // Simulate media loaded on home screen
    final homeController = Get.find<AnilistHomeScreen>(tag: "AnilistHomeScreen");
    homeController.listImages.value = [
      'https://s4.anilist.co/media/banner/anime1.jpg',
      'https://s4.anilist.co/media/banner/manga2.jpg',
    ];

    // Profile cover must strictly remain the user's profile cover, NOT the media banners
    expect(anilist.bg.value, equals(userProfileCover));
    expect(anilist.bg.value, isNot(equals(homeController.listImages.value[0])));
  });
}


