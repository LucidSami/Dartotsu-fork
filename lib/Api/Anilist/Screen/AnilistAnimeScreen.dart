import 'package:weebverse/DataClass/Media.dart';
import 'package:weebverse/DataClass/SearchResults.dart';
import 'package:flutter/cupertino.dart';
import 'package:get/get_rx/src/rx_types/rx_types.dart';
import 'package:get/get_utils/src/extensions/context_extensions.dart';

import '../../../Adaptor/Media/Widgets/MediaSection.dart';
import '../../../DataClass/MediaSection.dart';
import '../../../Functions/Function.dart';
import '../../../Preferences/PrefManager.dart';
import '../../../Screens/MediaList/MediaListDetailScreen.dart';
import '../../../Services/ApiCacheManager.dart';
import '../../../Services/Screens/BaseAnimeScreen.dart';
import '../../../Theme/LanguageSwitcher.dart';
import '../Anilist.dart' hide Anilist;
import '../AnilistQueries.dart';

class AnilistAnimeScreen extends BaseAnimeScreen {
  final AnilistController Anilist;

  AnilistAnimeScreen(this.Anilist);

  int _trendingRequestId = 0;
  var animePopular = Rxn<List<Media>>();
  var updated = Rxn<List<Media>>();
  var popularMovies = Rxn<List<Media>>();
  var topRatedSeries = Rxn<List<Media>>();
  var mostFavSeries = Rxn<List<Media>>();

  Future<void> getUserId() async {
    if (Anilist.userid != null && Anilist.userid! > 0) return;
    if (Anilist.token.isNotEmpty) {
      await Anilist.query!.getUserData();
    }
  }

  void _populateFromMap(Map<String, List<Media>> list) {
    if (list["trendingAnime"]?.isNotEmpty ?? false) trending.value = list["trendingAnime"];
    if (list["popularAnime"]?.isNotEmpty ?? false) animePopular.value = list["popularAnime"];
    if (list["recentUpdates"]?.isNotEmpty ?? false) updated.value = list["recentUpdates"];
    if (list["trendingMovies"]?.isNotEmpty ?? false) popularMovies.value = list["trendingMovies"];
    if (list["topRatedSeries"]?.isNotEmpty ?? false) topRatedSeries.value = list["topRatedSeries"];
    if (list["mostFavSeries"]?.isNotEmpty ?? false) mostFavSeries.value = list["mostFavSeries"];
  }

  @override
  Future<void> loadAll({bool force = false}) async {
    ++_trendingRequestId;
    selectedTrendingSeason.value = 1;
    if (force) {
      ApiCacheManager.instance.invalidatePrefix('anilist_anime_page');
    }
    if (!force && (animePopular.value == null || animePopular.value!.isEmpty)) {
      final cached = ApiCacheManager.instance.get<Map<String, dynamic>>(
        AnilistQueries.animePageCacheKey,
      );
      if (cached != null) {
        try {
          final cachedMap = MediaMapWrapper.fromJson(cached).mediaMap;
          if (cachedMap.isNotEmpty && cachedMap.values.any((items) => items.isNotEmpty)) {
            _populateFromMap(cachedMap);
          }
        } catch (_) {}
      }
    }
    if (animePopular.value == null || animePopular.value!.isEmpty) {
      resetPageData();
    } else {
      page = 1;
      loadMore.value = true;
      canLoadMore.value = true;
    }
    if (Anilist.userid == null || Anilist.userid! <= 0) {
      getUserId();
    }
    try {
      final list = await Anilist.query!.getAnimeList(force: force);
      _populateFromMap(list);
      trending.value ??= [];
      animePopular.value ??= [];
      updated.value ??= [];
      popularMovies.value ??= [];
      topRatedSeries.value ??= [];
      mostFavSeries.value ??= [];
    } catch (e) {
      if (animePopular.value == null || animePopular.value!.isEmpty) {
        snackString("AniList API is down or unreachable");
        trending.value = [];
        animePopular.value = [];
        updated.value = [];
        popularMovies.value = [];
        topRatedSeries.value = [];
        mostFavSeries.value = [];
      }
    }
  }

  @override
  int get refreshID => RefreshId.Anilist.animePage;

  void resetPageData() {
    trending.value = null;
    animePopular.value = null;
    updated.value = null;
    popularMovies.value = null;
    topRatedSeries.value = null;
    mostFavSeries.value = null;
    loadMore.value = true;
    canLoadMore.value = true;
    page = 1;
  }

  @override
  Future<void> loadNextPage() async {
    try {
      final result = await Anilist.query!.search(
        SearchResults(
          type: SearchType.ANIME,
          page: page + 1,
          perPage: 50,
          sort: Anilist.sortBy[1],
          onList: loadData(PrefName.includeAnimeList),
        ),
      );
      page++;
      if (result != null) {
        canLoadMore.value = result.hasNextPage ?? false;
        animePopular.value = [...?animePopular.value, ...?result.results];
      }
    } catch (_) {}
    loadMore.value = true;
  }

  @override
  Future<void> loadTrending(int page) async {
    final seasonIndex = page.clamp(0, 2);
    selectedTrendingSeason.value = seasonIndex;
    final requestId = ++_trendingRequestId;
    trending.value = null;
    try {
      var currentSeasonMap = Anilist.currentSeasons[seasonIndex];
      var season = currentSeasonMap.keys.first;
      var year = currentSeasonMap.values.first;
      var trendingRes = await Anilist.query!.search(
        SearchResults(
          type: SearchType.ANIME,
          perPage: 12,
          sort: Anilist.sortBy[2],
          season: season,
          seasonYear: year,
          hdCover: true,
        ),
      );
      if (requestId != _trendingRequestId) return;
      trending.value = trendingRes?.results ?? [];
    } catch (_) {
      if (requestId != _trendingRequestId) return;
      trending.value = [];
    }
  }

  @override
  List<Widget> mediaContent(BuildContext context) {
    final mediaSections = [
      MediaSectionData(
        type: 0,
        title: getString.recentUpdates,
        pairTitle: 'Recent Updates',
        list: updated.value,
      ),
      MediaSectionData(
        type: 0,
        title: getString.trending(getString.movie(2)),
        pairTitle: 'Trending Movies',
        list: popularMovies.value,
      ),
      MediaSectionData(
        type: 0,
        title: getString.topRated(getString.series),
        pairTitle: 'Top Rated Series',
        list: topRatedSeries.value,
      ),
      MediaSectionData(
        type: 0,
        title: getString.mostFavourite(getString.series),
        pairTitle: 'Most Favourite Series',
        list: mostFavSeries.value,
      ),
    ];

    final animeLayoutMap = loadData(PrefName.anilistAnimeLayout);

    final sectionMap = {
      for (final section in mediaSections) section.pairTitle: section,
    };

    final sections = animeLayoutMap.entries
        .where((entry) => entry.value)
        .map((entry) => sectionMap[entry.key])
        .whereType<MediaSectionData>()
        .toList();

    Future<List<Media>> Function(int page)? getFetchMore(String pairTitle) {
      switch (pairTitle) {
        case 'Recent Updates':
          return (page) async {
            final res = await (Anilist.query as AnilistQueries?)
                ?.getRecentUpdates(page);
            return res ?? [];
          };
        case 'Trending Movies':
          return (page) async {
            final res = await Anilist.query!.search(
              SearchResults(
                type: SearchType.ANIME,
                format: "MOVIE",
                page: page,
                perPage: 50,
                sort: "POPULARITY_DESC",
                onList: loadData(PrefName.includeAnimeList),
              ),
            );
            return res?.results ?? [];
          };
        case 'Top Rated Series':
          return (page) async {
            final res = await Anilist.query!.search(
              SearchResults(
                type: SearchType.ANIME,
                format: "TV",
                page: page,
                perPage: 50,
                sort: "SCORE_DESC",
                onList: loadData(PrefName.includeAnimeList),
              ),
            );
            return res?.results ?? [];
          };
        case 'Most Favourite Series':
          return (page) async {
            final res = await Anilist.query!.search(
              SearchResults(
                type: SearchType.ANIME,
                format: "TV",
                page: page,
                perPage: 50,
                sort: "FAVOURITES_DESC",
                onList: loadData(PrefName.includeAnimeList),
              ),
            );
            return res?.results ?? [];
          };
        default:
          return null;
      }
    }

    final groupedWidgets = sections
        .map(
          (section) => MediaSection(
            context: context,
            type: section.type,
            title: section.title,
            mediaList: section.list,
            onTrailingIconTap: () {
              if (section.list?.isNotEmpty ?? false) {
                navigateToPage(
                  context,
                  MediaListDetailScreen(
                    title: section.title,
                    mediaList: section.list!,
                    fetchMore: getFetchMore(section.pairTitle),
                  ),
                );
              }
            },
          ),
        )
        .toList();
    final popularSection = MediaSection(
      context: context,
      type: 2,
      title: getString.popular(getString.anime),
      mediaList: animePopular.value,
      onTrailingIconTap: () {
        if (animePopular.value?.isNotEmpty ?? false) {
          navigateToPage(
            context,
            MediaListDetailScreen(
              title: getString.popular(getString.anime),
              mediaList: animePopular.value!,
              fetchMore: (page) async {
                final res = await Anilist.query!.search(
                  SearchResults(
                    type: SearchType.ANIME,
                    page: page,
                    perPage: 50,
                    sort: Anilist.sortBy[1],
                    onList: loadData(PrefName.includeAnimeList),
                  ),
                );
                return res?.results ?? [];
              },
            ),
          );
        }
      },
    );

    return [
      LayoutBuilder(
        builder: (context, constraints) {
          final spacing = context.isPhone ? 0.0 : 16.0;
          final horizontalPadding = context.isPhone ? 0.0 : 16.0;
          final maxWidth = constraints.maxWidth - (horizontalPadding * 2);

          final columns = context.isPhone ? 1 : 2;
          final width = (maxWidth - ((columns - 1) * spacing)) / columns;
          final useColumnLayout = width < 480;

          final children = groupedWidgets
              .map(
                (widget) => SizedBox(
                  width: useColumnLayout ? null : width,
                  child: widget,
                ),
              )
              .toList();

          return Padding(
            padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
            child: Column(
              children: [
                useColumnLayout
                    ? Column(
                        children: children
                            .map(
                              (child) => Padding(
                                padding: EdgeInsets.only(bottom: spacing),
                                child: child,
                              ),
                            )
                            .toList(),
                      )
                    : Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: children,
                      ),
                SizedBox(height: spacing),

                popularSection,
                const SizedBox(height: 128),
              ],
            ),
          );
        },
      ),
    ];
  }
}
