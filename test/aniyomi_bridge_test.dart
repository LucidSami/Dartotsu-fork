import 'dart:convert';

import 'package:weebverse_extension_bridge/Extensions/ExtensionBridge.dart';
import 'package:weebverse_extension_bridge/Models/DEpisode.dart';
import 'package:weebverse_extension_bridge/Models/DMedia.dart';
import 'package:weebverse_extension_bridge/Models/Source.dart';
import 'package:weebverse_extension_bridge/Services/Aniyomi/AniyomiSourceMethods.dart';
import 'package:flutter_test/flutter_test.dart';

class _RecordingBridge extends ExtensionBridge {
  String? lastMethod;
  Map<String, dynamic>? lastArgs;

  @override
  Future<T> call<T>(String method, Map<String, dynamic> args) async {
    lastMethod = method;
    lastArgs = args;
    return <String, dynamic>{
      'title': 'A Silent Voice',
      'url': 'https://anikoto.to/watch/a-silent-voice?ref=https://example.com',
      'episodes': [],
    } as T;
  }
}

void main() {
  test('DMedia.fromJson and toJson round-trip memo cleanly', () {
    final media = DMedia.fromJson({
      'title': 'A Silent Voice',
      'url': 'https://anikoto.to/watch/a-silent-voice',
      'cover': '//cdn.example.com/poster.jpg',
      'memo': '{"animeId":"abc123"}',
      'episodes': [
        {
          'name': 'Episode 1',
          'url': '/ep/1?referer=https://anikoto.to',
          'episode_number': 1.0,
          'fillermark': true,
          'preview_url': 'https://cdn.example.com/ep1.jpg',
        },
      ],
    });

    expect(media.memo, '{"animeId":"abc123"}');
    expect(media.cover, 'https://cdn.example.com/poster.jpg');
    expect(media.toJson()['memo'], '{"animeId":"abc123"}');

    final ep = media.episodes!.single;
    expect(ep.episodeNumber, '1');
    expect(ep.filler, isTrue);
    expect(ep.thumbnail, 'https://cdn.example.com/ep1.jpg');
  });

  test('DEpisode.fromJson supports filler and thumbnail fallback keys', () {
    final fromFillermark = DEpisode.fromJson({
      'name': 'Ep 2',
      'url': 'https://example.com/watch/2',
      'episodeNumber': '2',
      'fillermark': false,
      'preview_url': 'https://img.example.com/2.png',
    });
    expect(fromFillermark.filler, isFalse);
    expect(fromFillermark.thumbnail, 'https://img.example.com/2.png');

    final fromFiller = DEpisode.fromJson({
      'name': 'Ep 3',
      'url': 'https://example.com/watch/3',
      'episode_number': 3.5,
      'filler': true,
      'thumbnail': 'https://img.example.com/3.png',
    });
    expect(fromFiller.episodeNumber, '3.5');
    expect(fromFiller.filler, isTrue);
    expect(fromFiller.thumbnail, 'https://img.example.com/3.png');
  });

  test('AniyomiSourceMethods preserves full URLs and memo in getDetail', () async {
    final bridge = _RecordingBridge();
    final source = Source(
      id: '12345',
      name: 'Anikoto',
      baseUrl: 'https://anikoto.to',
      itemType: ItemType.anime,
    );
    final methods = AniyomiSourceMethods(source, bridge);

    await methods.getDetail(
      DMedia(
        title: 'A Silent Voice',
        url: '  https://anikoto.to/watch/a-silent-voice?referer=https://anikoto.to  ',
        memo: '{"slug":"a-silent-voice"}',
      ),
    );

    expect(bridge.lastMethod, 'getDetail');
    final encodedMedia = jsonDecode(bridge.lastArgs!['media'] as String) as Map<String, dynamic>;
    expect(
      encodedMedia['url'],
      'https://anikoto.to/watch/a-silent-voice?referer=https://anikoto.to',
    );
    expect(encodedMedia['memo'], '{"slug":"a-silent-voice"}');
  });
}
