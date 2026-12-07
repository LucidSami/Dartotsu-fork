part of '../AnilistMutations.dart';

extension on AnilistMutations {
  Future<bool> _toggleFavourite(Media media) async {
    if (Anilist.userid == null) {
      snackString('Log in with AniList to favorite entries');
      return false;
    }

    final isAnime = media.anime != null;
    const query = '''
      mutation(\$animeId: Int, \$mangaId: Int) {
        ToggleFavourite(animeId: \$animeId, mangaId: \$mangaId) {
          anime {
            nodes {
              id
            }
          }
          manga {
            nodes {
              id
            }
          }
        }
      }
    ''';

    final variables = jsonEncode({
      if (isAnime) 'animeId': media.id else 'mangaId': media.id,
    });

    try {
      final res = await executeQuery<Map<String, dynamic>>(
        query,
        variables: variables,
        useToken: true,
        force: true,
      );
      if (res == null || res['errors'] != null) {
        return false;
      }
      ApiCacheManager.instance.invalidate('anilist_details_${media.id}');
      return true;
    } catch (_) {
      return false;
    }
  }
}
