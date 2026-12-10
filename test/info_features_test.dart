import 'dart:convert';

import 'package:weebverse/Api/Anilist/Data/media.dart' as anilist_api;
import 'package:weebverse/Api/MyAnimeList/Data/media.dart' as mal_api;
import 'package:weebverse/DataClass/Anime.dart';
import 'package:weebverse/DataClass/Media.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Info section models and MAL conversion', () {
    test('Media JSON round-trip preserves native title, spoiler tags, rankings, links, stats, and producers', () {
      final media = Media(
        id: 21,
        name: 'One Piece',
        nameRomaji: 'ONE PIECE',
        userPreferredName: 'One Piece',
        nameNative: 'ワンピース',
        tags: ['Shounen : 95%'],
        spoilerTags: ['Plot Twist : 80%'],
        rankings: [
          anilist_api.MediaRanking(
            id: 1,
            rank: 3,
            type: 'POPULAR',
            allTime: true,
            context: 'most popular all time',
          ),
        ],
        externalLinks: [
          anilist_api.MediaExternalLink(
            site: 'Crunchyroll',
            url: 'https://www.crunchyroll.com/one-piece',
            color: '#F47521',
            language: 'English',
          ),
        ],
        stats: anilist_api.MediaStats(
          scoreDistribution: [
            anilist_api.ScoreDistribution(score: 90, amount: 12000),
          ],
          statusDistribution: [
            anilist_api.StatusDistribution(status: 'CURRENT', amount: 85000),
          ],
        ),
        anime: Anime(
          mainStudio: anilist_api.Studio(id: 18, name: 'Toei Animation'),
          producers: [
            anilist_api.Studio(id: 169, name: 'Fuji TV'),
          ],
          op: ['We Are!'],
          ed: ['memories'],
        ),
      );

      final encoded = jsonDecode(jsonEncode(media.toJson())) as Map<String, dynamic>;
      final roundTrip = Media.fromJson(encoded);
      expect(roundTrip.nameNative, equals('ワンピース'));
      expect(roundTrip.spoilerTags, equals(['Plot Twist : 80%']));
      expect(roundTrip.rankings?.first.rank, equals(3));
      expect(roundTrip.externalLinks?.first.site, equals('Crunchyroll'));
      expect(roundTrip.stats?.scoreDistribution?.first.score, equals(90));
      expect(roundTrip.stats?.statusDistribution?.first.status, equals('CURRENT'));
      expect(roundTrip.anime?.producers.first.name, equals('Fuji TV'));
      expect(roundTrip.anime?.op, equals(['We Are!']));
    });

    test('Media.fromMal maps rankings, stats, duration, season, studios, themes, and prequel/sequel', () {
      final malJson = <String, dynamic>{
        'id': 5114,
        'title': 'Fullmetal Alchemist: Brotherhood',
        'alternative_titles': {
          'en': 'Fullmetal Alchemist: Brotherhood',
          'ja': '鋼の錬金術師 FULLMETAL ALCHEMIST',
          'synonyms': ['Hagane no Renkinjutsushi'],
        },
        'media_type': 'tv',
        'status': 'finished_airing',
        'mean': 9.1,
        'rank': 1,
        'popularity': 3,
        'num_episodes': 64,
        'num_favorites': 225000,
        'source': 'manga',
        'average_episode_duration': 1460,
        'start_season': {'season': 'spring', 'year': 2009},
        'studios': [
          {'id': 4, 'name': 'Bones'},
          {'id': 17, 'name': 'Aniplex'},
        ],
        'opening_themes': [
          {'text': '"again" by YUI'},
        ],
        'ending_themes': [
          {'text': '"Uso" by SID'},
        ],
        'statistics': {
          'status': {
            'watching': '200000',
            'completed': '2100000',
            'on_hold': '80000',
            'dropped': '40000',
            'plan_to_watch': '600000',
          },
        },
        'related_anime': [
          {
            'relation_type': 'sequel',
            'relation_type_formatted': 'Sequel',
            'node': {
              'id': 9135,
              'title': 'Fullmetal Alchemist: Brotherhood Specials',
              'media_type': 'special',
            },
          },
        ],
      };

      final malDto = mal_api.Media.fromJson(malJson);
      final converted = Media.fromMal(malDto);

      expect(converted.nameNative, equals('鋼の錬金術師 FULLMETAL ALCHEMIST'));
      expect(converted.source, equals('manga'));
      expect(converted.favourites, equals(225000));
      expect(converted.shareLink, equals('https://myanimelist.net/anime/5114'));
      expect(converted.rankings?.length, equals(2));
      expect(converted.rankings?.first.rank, equals(1));
      expect(converted.stats?.statusDistribution?.length, equals(5));
      expect(converted.anime?.episodeDuration, equals(24));
      expect(converted.anime?.season, equals('SPRING'));
      expect(converted.anime?.seasonYear, equals(2009));
      expect(converted.anime?.mainStudio?.name, equals('Bones'));
      expect(converted.anime?.producers.first.name, equals('Aniplex'));
      expect(converted.anime?.op, equals(['"again" by YUI']));
      expect(converted.anime?.ed, equals(['"Uso" by SID']));
      expect(converted.sequel?.id, equals(9135));
      expect(converted.relations?.first.relation, equals('Sequel'));
    });
  });
}
