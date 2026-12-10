import 'package:weebverse_extension_bridge/Engines/TorrentEngine/Models/TorrentInfo.dart';
import 'package:weebverse_extension_bridge/Engines/TorrentEngine/RestClient.dart';
import 'package:weebverse_extension_bridge/Engines/TorrentEngine/TorrServerAddon.dart';
import 'package:weebverse_extension_bridge/Engines/TorrentEngine/TorrServerControllerRust.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  group('TorrServer ExoPlayer hardening', () {
    test('exoPlayerSettings configures 128MB cache and 300s pause survival', () {
      expect(TorrServerAddon.exoPlayerSettings.cacheSize, equals(128 * 1024 * 1024));
      expect(TorrServerAddon.exoPlayerSettings.torrentDisconnectTimeout, equals(300));
      expect(TorrServerAddon.exoPlayerSettings.responsiveMode, isTrue);
      expect(TorrServerAddon.exoPlayerSettings.connectionsLimit, equals(50));
    });

    test('enhanceMagnetUrl injects public trackers without duplicating existing ones', () {
      const base = 'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567&dn=Test';
      final enhanced = TorrServerAddon.enhanceMagnetUrl(base);

      expect(enhanced, contains('opentrackr.org'));
      expect(enhanced, contains('stealth.si'));

      final secondPass = TorrServerAddon.enhanceMagnetUrl(enhanced);
      expect(secondPass, equals(enhanced));
    });

    test('parseEpisodeNumberFromFilename ignores resolution tokens and release years', () {
      expect(
        TorrServerAddon.parseEpisodeNumberFromFilename(
          '[SubsPlease] Dandadan - 07 (1080p) [2024].mkv',
        ),
        equals(7.0),
      );
      expect(
        TorrServerAddon.parseEpisodeNumberFromFilename(
          'Show.Name.E12.2160p.WEB-DL.mkv',
        ),
        equals(12.0),
      );
      expect(
        TorrServerAddon.parseEpisodeNumberFromFilename(
          '[Group] Title Ep 03.5 [720p].mp4',
        ),
        equals(3.5),
      );
    });

    test('selectStreamableFile picks requested episode in batch torrent and ignores non-video files', () {
      const info = TorrentInfo(
        title: 'Batch Release',
        hash: 'abc123',
        fileStats: [
          TorrentFileStat(id: 1, path: 'Batch/01.mkv', length: 500000000),
          TorrentFileStat(id: 2, path: 'Batch/02.mkv', length: 520000000),
          TorrentFileStat(id: 3, path: 'Batch/03.mkv', length: 490000000),
          TorrentFileStat(id: 4, path: 'Batch/Poster.jpg', length: 900000000),
        ],
      );

      final ep2 = TorrServerAddon.selectStreamableFile(info, episodeNumber: '2');
      expect(ep2?.id, equals(2));

      final fallbackLargestVideo = TorrServerAddon.selectStreamableFile(info);
      expect(fallbackLargestVideo?.id, equals(2));
    });

    test('TorrServerRestClient.streamUrl embeds encoded filename in path for Media3 extractor sniffing', () {
      final client = TorrServerRestClient(
        Uri.parse('http://127.0.0.1:8090'),
        client: http.Client(),
      );
      final uri = client.streamUrl(
        'deadbeef',
        fileIndex: 3,
        fileName: 'Folder/[Group] Episode 03 (1080p).mkv',
      );

      expect(uri.path, startsWith('/stream/'));
      expect(uri.path, endsWith('.mkv'));
      expect(uri.queryParameters['link'], equals('deadbeef'));
      expect(uri.queryParameters['index'], equals('3'));
      expect(uri.queryParameters.containsKey('play'), isTrue);
    });

    test('TorrServerControllerRust reports clean initial state and safe availability check', () {
      expect(TorrServerControllerRust.isAvailable, isA<bool>());
      final controller = TorrServerControllerRust();
      expect(controller.isRunning, isFalse);
      expect(controller.baseUrl, isNull);
      expect(controller.port, isNull);
    });
  });
}
