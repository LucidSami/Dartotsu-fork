import 'dart:async';

import 'package:async/async.dart';
import 'package:weebverse/Downloader/AnimeLocalSource.dart';
import 'package:weebverse/Theme/LanguageSwitcher.dart';
import 'package:weebverse_extension_bridge/weebverse_extension_bridge.dart';
import 'package:flutter/cupertino.dart';
import 'package:fuzzywuzzy/fuzzywuzzy.dart';
import 'package:get/get.dart';

import '../../../../DataClass/Media.dart';
import '../../../../Preferences/IsarDataClasses/ShowResponse/ShowResponse.dart';
import '../../../../Preferences/PrefManager.dart';
import '../../../../Widgets/CustomBottomDialog.dart';
import '../../../Settings/language.dart';
import 'Functions/CloudflareHelper.dart';
import 'Functions/MediaNameAdapter.dart';
import 'Widgets/WrongTitle.dart';

abstract class BaseParser extends GetxController {
  var selectedMedia = Rxn<DMedia?>(null);
  var status = Rxn<String>(null);
  var source = Rxn<Source>(null);
  var error = Rxn<ParserError>();

  var scanlator = Rxn<List<String>>(null);

  var toggledScanlators = Rxn<List<bool>>(null);
  final Rx<List<Source>> sourceList = Rx([]);
  final RxBool sourcesLoaded = false.obs;

  StreamSubscription<List<Source>>? _sourceListSubscription;
  Worker? _managerWorker;
  Worker? _languageWorker;
  void initSourceList(Media media) {
    final isAnime = media.anime != null;
    final itemType = isAnime
        ? ItemType.anime
        : isNovelMedia(media)
        ? ItemType.novel
        : ItemType.manga;

    final extensionManager = Get.find<ExtensionManager>();
    String orderKey =
        '${extensionManager[itemType].name}_${itemType.name}_order';

    void updateSourceList(List<Source> sources) {
      final selectedLanguages = extensionManager[itemType]
          .state(itemType)
          .selectedLanguages;
      final filteredSources = selectedLanguages.isEmpty
          ? sources
          : sources.where((source) {
              final lang = source.lang?.toLowerCase() ?? '';
              return selectedLanguages.contains(lang);
            }).toList();

      final sortedSources = [
        ...applySavedOrder(List<Source>.from(filteredSources), orderKey),
        if (itemType == ItemType.anime) AnimeLocalSource(),
      ];

      sourceList.value = sortedSources;

      final nonLocalSources =
          sortedSources.where((s) => s is! AnimeLocalSource).toList();

      final currentSourceExists = source.value != null &&
          sortedSources.any(
            (s) =>
                s.id == source.value!.id &&
                s.managerId == source.value!.managerId,
          );
      final isCurrentlyLocalOnly =
          source.value == null || source.value is AnimeLocalSource;
      final hasRealSources = nonLocalSources.isNotEmpty;

      if (!sourcesLoaded.value || !currentSourceExists || (isCurrentlyLocalOnly && hasRealSources)) {
        if (nonLocalSources.isEmpty && sources.isEmpty) {
          sourcesLoaded.value = true;
          final fallback = sortedSources.firstOrNull;
          source.value = fallback;
          if (fallback != null) {
            clearMediaContent();
            searchMedia(fallback, media);
          }
          return;
        }

        String nameAndLang(Source source) {
          final isDuplicateName =
              sortedSources.where((s) => s.name == source.name).length > 1;

          return isDuplicateName
              ? '${source.name!} - ${completeLanguageName((source.lang ?? 'all').toLowerCase())}'
              : source.name!;
        }

        var lastUsedSource = media.settings.lastUsedSource;
        if (lastUsedSource == null ||
            !sortedSources.any((e) => nameAndLang(e) == lastUsedSource)) {
          final firstCandidate = nonLocalSources.isNotEmpty
              ? nonLocalSources.first
              : sortedSources.first;
          lastUsedSource = nameAndLang(firstCandidate);
        }

        final selectedSource =
            sortedSources.firstWhereOrNull(
              (e) => nameAndLang(e) == lastUsedSource,
            ) ??
            (nonLocalSources.isNotEmpty
                ? nonLocalSources.first
                : sortedSources.first);

        source.value = selectedSource;
        clearMediaContent();
        searchMedia(selectedSource, media);
        sourcesLoaded.value = true;
      }
    }

    void subscribeToCurrentManager({bool isSwitch = false}) {
      _sourceListSubscription?.cancel();
      _languageWorker?.dispose();

      if (isSwitch) {
        _currentOperation?.cancel();
        sourcesLoaded.value = false;
        source.value = null;
        clearMediaContent();
      }

      final manager = extensionManager[itemType];
      final state = manager.state(itemType);

      if (state.installed.value.isEmpty) {
        if (itemType == ItemType.anime) {
          manager.fetchInstalledAnimeExtensions();
        } else if (itemType == ItemType.manga) {
          manager.fetchInstalledMangaExtensions();
        } else if (itemType == ItemType.novel) {
          manager.fetchInstalledNovelExtensions();
        }
      }

      updateSourceList(state.installed.value);

      _sourceListSubscription = state.installed.listen(updateSourceList);

      _languageWorker = ever<Set<String>>(
        state.selectedLanguages,
        (_) => updateSourceList(state.installed.value),
      );
    }

    _sourceListSubscription?.cancel();
    _managerWorker?.dispose();

    subscribeToCurrentManager();

    _managerWorker = ever(extensionManager.current, (_) {
      subscribeToCurrentManager(isSwitch: true);
    });
  }

  void clearMediaContent() {
    selectedMedia.value = null;
    error.value = null;
    status.value = null;
  }

  void switchManager(ItemType itemType, String managerId, Media media) {
    final extensionManager = Get.find<ExtensionManager>();
    if (extensionManager[itemType].id == managerId) return;

    _currentOperation?.cancel();
    sourcesLoaded.value = false;
    source.value = null;
    clearMediaContent();

    extensionManager.switchManager(itemType, managerId);
  }

  List<Source> applySavedOrder(List<Source> list, String orderKey) {
    final saved = loadCustomData<List<String>>(
      orderKey,
      defaultValue: const [],
    );

    if (saved == null || saved.isEmpty) return list;

    final order = <String, int>{
      for (var i = 0; i < saved.length; i++) saved[i]: i,
    };

    list.sort((a, b) {
      final ai = order[a.id] ?? 1 << 30;
      final bi = order[b.id] ?? 1 << 30;
      return ai.compareTo(bi);
    });

    return list;
  }

  @override
  void dispose() {
    _currentOperation?.cancel();
    _sourceListSubscription?.cancel();
    _managerWorker?.dispose();
    _languageWorker?.dispose();
    super.dispose();
  }

  CancelableOperation? _currentOperation;
  bool _usedCachedShowResponse = false;

  bool get usedCachedShowResponse => _usedCachedShowResponse;

  Future<void> searchMedia(
    Source source,
    Media mediaData, {
    Function(DMedia? response)? onFinish,
  }) async {
    _currentOperation?.cancel();

    _currentOperation = CancelableOperation.fromFuture(
      _performSearch(source, mediaData, onFinish),
      onCancel: () {
        status.value = "Search canceled";
      },
    );

    await _currentOperation?.valueOrCancellation();
  }

  Future<void> _performSearch(
    Source source,
    Media mediaData,
    Function(DMedia? response)? onFinish,
  ) async {
    try {
      _usedCachedShowResponse = false;
      selectedMedia.value = null;
      status.value = "Searching...";
      var saved = _loadShowResponse(source, mediaData);
      if (saved != null) {
        final savedMemo = _loadShowMemo(source, mediaData);
        var response = DMedia(
          title: saved.name,
          cover: saved.coverUrl,
          url: saved.link,
          memo: savedMemo,
        );
        selectedMedia.value = response;
        _usedCachedShowResponse = true;
        _saveShowResponse(mediaData, response, source, selected: true);
        onFinish?.call(response);
        return;
      }
      final targetTitles = <String>{
        mediaData.mainName().trim(),
        mediaData.nameRomaji.trim(),
        MediaNameAdapter.stripSubtitle(mediaData.mainName()).trim(),
        if (mediaData.nameRomaji.trim().isNotEmpty)
          MediaNameAdapter.stripSubtitle(mediaData.nameRomaji).trim(),
        ...mediaData.synonyms.map((s) => s.trim()),
      }.where((t) => t.isNotEmpty).toList();

      DMedia? bestMatch;
      double bestScore = 0.0;
      Object? lastSearchError;
      Object? cloudflareError;
      final attemptedQueries = <String>{};

      Future<bool> searchCandidate(String queryText) async {
        final cleanQuery = queryText.trim();
        if (cleanQuery.isEmpty) return true;
        if (!attemptedQueries.add(cleanQuery.toLowerCase())) return true;
        status.value = "Searching : $cleanQuery";
        try {
          final res = await source.methods.search(cleanQuery, 1, []);
          final validList = res.list
              .where((m) => m.title != null && m.title!.trim().isNotEmpty)
              .toList();
          if (validList.isEmpty) return true;

          validList.sort((a, b) {
            final aScore = MediaNameAdapter.scoreAgainstTitles(
              a.title,
              targetTitles,
              ratio,
              mediaData.format,
            );
            final bScore = MediaNameAdapter.scoreAgainstTitles(
              b.title,
              targetTitles,
              ratio,
              mediaData.format,
            );
            return bScore.compareTo(aScore);
          });

          final top = validList.first;
          final topScore = MediaNameAdapter.scoreAgainstTitles(
            top.title,
            targetTitles,
            ratio,
            mediaData.format,
          );
          if (bestMatch == null || topScore > bestScore) {
            bestMatch = top;
            bestScore = topScore;
          }
          return true;
        } catch (e) {
          lastSearchError = e;
          debugPrint('Search candidate "$cleanQuery" failed: $e');
          if (CloudflareHelper.isCloudflareError(e)) {
            cloudflareError = e;
            return false;
          }
          return true;
        }
      }

      // Phase 1: Preferred / English title
      final mainName = mediaData.mainName();
      var shouldContinue = await searchCandidate(mainName);

      // Phase 2: Romaji title if different and not yet exact
      final romajiName = mediaData.nameRomaji;
      if (shouldContinue &&
          (bestMatch == null || bestScore < 0.95) &&
          romajiName.isNotEmpty &&
          romajiName != mainName) {
        shouldContinue = await searchCandidate(romajiName);
      }

      // Phase 3: Stripped / simplified title (drops subtitle/tags)
      if (shouldContinue && (bestMatch == null || bestScore < 0.85)) {
        final strippedMain = MediaNameAdapter.stripSubtitle(mainName);
        if (strippedMain.isNotEmpty &&
            strippedMain != mainName &&
            strippedMain != romajiName) {
          shouldContinue = await searchCandidate(strippedMain);
        }
        if (shouldContinue &&
            (bestMatch == null || bestScore < 0.85) &&
            romajiName.isNotEmpty) {
          final strippedRomaji = MediaNameAdapter.stripSubtitle(romajiName);
          if (strippedRomaji.isNotEmpty &&
              strippedRomaji != romajiName &&
              strippedRomaji != strippedMain &&
              strippedRomaji != mainName) {
            shouldContinue = await searchCandidate(strippedRomaji);
          }
        }
      }

      // Phase 4: Synonyms (up to first 4 non-empty unique entries)
      if (shouldContinue && (bestMatch == null || bestScore < 0.80)) {
        int tried = 0;
        for (final rawSynonym in mediaData.synonyms) {
          final synonym = rawSynonym.trim();
          if (synonym.isEmpty ||
              synonym == mainName ||
              synonym == romajiName) {
            continue;
          }
          shouldContinue = await searchCandidate(synonym);
          tried++;
          if (!shouldContinue || bestScore >= 0.92 || tried >= 4) {
            break;
          }
        }
      }

      // Phase 5: Heavy-normalized alphanumeric queries for strict site engines
      if (shouldContinue && (bestMatch == null || bestScore < 0.72)) {
        final heavyMain = MediaNameAdapter.heavyNormalizeQuery(mainName);
        if (heavyMain.isNotEmpty) {
          shouldContinue = await searchCandidate(heavyMain);
        }
        if (shouldContinue &&
            (bestMatch == null || bestScore < 0.80) &&
            romajiName.isNotEmpty) {
          final heavyRomaji = MediaNameAdapter.heavyNormalizeQuery(romajiName);
          if (heavyRomaji.isNotEmpty && heavyRomaji != heavyMain) {
            shouldContinue = await searchCandidate(heavyRomaji);
          }
        }
      }

      final response = (bestMatch != null && bestScore >= 0.38) ? bestMatch : null;
      if (response != null) {
        error.value = null;
        _saveShowResponse(mediaData, response, source);
        selectedMedia.value = response;
        onFinish?.call(response);
      } else if (cloudflareError != null) {
        status.value = "Cloudflare verification required";
        error.value = ParserError(
          ErrorType.Cloudflare,
          cloudflareError.toString(),
          challengeUrl: CloudflareHelper.extractChallengeUrl(
            cloudflareError,
            baseUrl: source.baseUrl,
          ),
        );
        onFinish?.call(null);
      } else if (lastSearchError != null) {
        status.value = "Search failed";
        error.value = ParserError(
          ErrorType.Error,
          lastSearchError.toString(),
        );
        onFinish?.call(null);
      } else {
        status.value = "Nothing Found";
        error.value = ParserError(
          ErrorType.NotFound,
          "No matching media found",
        );
        onFinish?.call(response);
      }
    } catch (e, c) {
      if (CloudflareHelper.isCloudflareError(e)) {
        status.value = "Cloudflare verification required";
        error.value = ParserError(
          ErrorType.Cloudflare,
          e.toString(),
          challengeUrl: CloudflareHelper.extractChallengeUrl(
            e,
            baseUrl: source.baseUrl,
          ),
        );
      } else {
        status.value = "Error during search";
        error.value = ParserError(ErrorType.Error, e.toString());
      }
      debugPrint("Error during search: $e \n$c");
      onFinish?.call(null);
    }
  }

  static String responseCacheKey(Source source, int mediaId) =>
      "${source.managerId ?? source.runtimeType}_${source.id ?? source.name}_${mediaId}_source";

  static String legacyResponseCacheKey(Source source, int mediaId) =>
      "${source.name}_${mediaId}_source";

  ShowResponse? _loadShowResponse(Source source, Media mediaData) {
    final key = responseCacheKey(source, mediaData.id);
    final current = loadCustomData<ShowResponse?>(key);
    if (current != null) return current;

    final legacyKey = legacyResponseCacheKey(source, mediaData.id);
    if (legacyKey != key) {
      final legacy = loadCustomData<ShowResponse?>(legacyKey);
      if (legacy != null) {
        saveCustomData<ShowResponse>(key, legacy);
        removeCustomData(legacyKey);
        final legacyMemo = loadCustomData<String>('${legacyKey}_memo');
        if (legacyMemo != null && legacyMemo.isNotEmpty) {
          saveCustomData<String>('${key}_memo', legacyMemo);
          removeCustomData('${legacyKey}_memo');
        }
        return legacy;
      }
    }
    return null;
  }

  String? _loadShowMemo(Source source, Media mediaData) {
    final key = responseCacheKey(source, mediaData.id);
    return loadCustomData<String>('${key}_memo');
  }

  void _saveShowResponse(
    Media mediaData,
    DMedia response,
    Source source, {
    bool selected = false,
  }) {
    status.value = selected
        ? "${getString.selected} : ${response.title}"
        : "${getString.found} : ${response.title}";
    var show = ShowResponse(
      name: response.title,
      link: response.url,
      coverUrl: response.cover,
    );
    final key = responseCacheKey(source, mediaData.id);
    saveCustomData<ShowResponse>(key, show);
    final memo = response.memo;
    if (memo != null && memo.isNotEmpty) {
      saveCustomData<String>('${key}_memo', memo);
    } else {
      removeCustomData('${key}_memo');
    }
  }

  void clearResponseCache(Source source, Media mediaData) {
    final key = responseCacheKey(source, mediaData.id);
    final legacyKey = legacyResponseCacheKey(source, mediaData.id);
    removeCustomData(key);
    removeCustomData('${key}_memo');
    removeCustomData(legacyKey);
    removeCustomData('${legacyKey}_memo');
    searchMedia(source, mediaData);
  }

  Future<void> retryAfterCloudflare(Media mediaData) async {
    final activeSource = source.value;
    if (activeSource == null) return;
    error.value = null;
    await searchMedia(activeSource, mediaData);
  }

  Future<void> wrongTitle(
    BuildContext context,
    Media mediaData,
    Function(DMedia)? onChange,
  ) async {
    final activeSource = source.value;
    if (activeSource == null) return;
    var dialog = WrongTitleDialog(
      source: activeSource,
      mediaData: mediaData,
      selectedMedia: selectedMedia,
      onChanged: (m) {
        _currentOperation?.cancel();
        _usedCachedShowResponse = false;
        error.value = null;
        selectedMedia.value = m;
        _saveShowResponse(mediaData, m, activeSource, selected: true);
        onChange?.call(m);
      },
    );
    showCustomBottomDialog(context, dialog);
  }
}

class ParserError {
  final ErrorType type;
  final String message;
  final String? challengeUrl;

  ParserError(this.type, this.message, {this.challengeUrl});
}

enum ErrorType { None, NotFound, NoResult, Error, Cloudflare }
