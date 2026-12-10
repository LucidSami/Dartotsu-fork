import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:weebverse_extension_bridge/Extensions/Extensions.dart';
import 'package:weebverse_extension_bridge/Extensions/SourceMethods.dart';
import 'package:weebverse_extension_bridge/Models/Source.dart';
import 'package:weebverse_extension_bridge/Services/Aniyomi/AniyomiAndroid/Models/Source.dart';
import 'package:weebverse_extension_bridge/Services/Shared/PackagedSource.dart';
import 'package:weebverse_extension_bridge/Services/Shared/TachiyomiRepo.dart';
import 'package:flutter_test/flutter_test.dart';

List<int> _encodeVarint(int value) {
  final out = <int>[];
  var v = value;
  while (true) {
    final byte = v & 0x7f;
    v >>= 7;
    if (v == 0) {
      out.add(byte);
      break;
    }
    out.add(byte | 0x80);
  }
  return out;
}

List<int> _encodeLenField(int field, List<int> payload) {
  return [
    ..._encodeVarint((field << 3) | 2),
    ..._encodeVarint(payload.length),
    ...payload,
  ];
}

List<int> _encodeStringField(int field, String value) =>
    _encodeLenField(field, utf8.encode(value));

List<int> _encodeVarintField(int field, int value) => [
  ..._encodeVarint((field << 3) | 0),
  ..._encodeVarint(value),
];

Uint8List _buildStorePb(List<List<int>> encodedExtensions) {
  final listPayload = <int>[
    for (final ext in encodedExtensions) ..._encodeLenField(1, ext),
  ];
  final storePayload = _encodeLenField(101, listPayload);
  return Uint8List.fromList(gzip.encode(storePayload));
}

class _FakeExtension extends Extension {
  final List<Source> _fakeRepoSources;

  _FakeExtension(this._fakeRepoSources);

  @override
  String get id => 'fake';

  @override
  String get name => 'Fake';

  @override
  String get icon => '';

  @override
  (Type, SourceMethods Function(Source)) get sourceMethodFactories =>
      throw UnimplementedError();

  @override
  Future<List<Source>> fetchRepo(Repo repo, ItemType type) async =>
      _fakeRepoSources;

  @override
  Stream<double> addRepo(String repoUrl, ItemType type) =>
      const Stream.empty();

  @override
  void detectUpdates(List<Source> available, ItemType type) {}

  @override
  Stream<double> installSource(Source source) => const Stream.empty();

  @override
  Future<void> uninstallSource(Source source) async {}

  @override
  Stream<double> updateSource(Source source) => const Stream.empty();
}

void main() {
  group('Tachiyomi index.pb parsing & multi-repo dedupe', () {
    test('parses Aniyomi animeSources in field 9 when field 8 is hasTorrent varint', () {
      final sourceMsg1 = <int>[
        ..._encodeVarintField(1, 1001),
        ..._encodeStringField(2, 'AnimePahe'),
        ..._encodeStringField(3, 'en'),
      ];
      final ext1 = <int>[
        ..._encodeStringField(1, 'AnimePahe'),
        ..._encodeStringField(2, 'eu.kanade.tachiyomi.animeextension.en.animepahe'),
        ..._encodeLenField(
          3,
          [
            ..._encodeStringField(1, 'https://example.com/animepahe.apk'),
            ..._encodeStringField(2, 'https://example.com/animepahe.png'),
          ],
        ),
        ..._encodeVarintField(5, 42),
        ..._encodeStringField(6, '14.42'),
        ..._encodeVarintField(7, 1),
        ..._encodeVarintField(8, 0), // hasTorrent = false
        ..._encodeLenField(9, sourceMsg1), // animeSources
      ];

      final sourceMsg2 = <int>[
        ..._encodeVarintField(1, 2002),
        ..._encodeStringField(2, 'AllAnime'),
        ..._encodeStringField(3, 'en'),
      ];
      final ext2 = <int>[
        ..._encodeStringField(1, 'AllAnime'),
        ..._encodeStringField(2, 'eu.kanade.tachiyomi.animeextension.en.allanime'),
        ..._encodeLenField(
          3,
          [
            ..._encodeStringField(1, 'https://example.com/allanime.apk'),
            ..._encodeStringField(2, 'https://example.com/allanime.png'),
          ],
        ),
        ..._encodeVarintField(5, 19),
        ..._encodeStringField(6, '14.19'),
        ..._encodeVarintField(7, 1),
        ..._encodeVarintField(8, 1), // hasTorrent = true
        ..._encodeLenField(9, sourceMsg2), // animeSources
      ];

      // Entry with no sources block falls back to non-empty pkgName as id.
      final ext3 = <int>[
        ..._encodeStringField(1, 'NoSourceMeta'),
        ..._encodeStringField(2, 'eu.kanade.tachiyomi.animeextension.fr.nosource'),
        ..._encodeLenField(
          3,
          [
            ..._encodeStringField(1, 'https://example.com/nosource.apk'),
          ],
        ),
        ..._encodeStringField(6, '1.0'),
      ];

      final bytes = _buildStorePb([ext1, ext2, ext3]);
      final parsed = parseTachiyomiPbIndex<ASource>(
        body: bytes,
        repoUrl: 'https://raw.githubusercontent.com/yuzono/anime-repo/repo/index.pb',
        targetType: ItemType.anime,
        factory: (e) => ASource(
          id: e.id,
          name: e.name,
          pkgName: e.pkgName,
          apkName: e.apkName,
          lang: e.lang,
          version: e.version,
          isNsfw: e.isNsfw,
          itemType: e.itemType,
          repo: e.repo,
          iconUrl: e.iconUrl,
          apkUrlOverride: e.apkUrl,
          jarUrl: e.jarUrl,
        ),
      );

      expect(parsed.length, 3);
      expect(parsed[0].id, '1001');
      expect(parsed[0].name, 'AnimePahe');
      expect(parsed[0].lang, 'en');
      expect(parsed[0].isNsfw, isFalse);

      expect(parsed[1].id, '2002');
      expect(parsed[1].name, 'AllAnime');
      expect(parsed[1].lang, 'en');

      expect(parsed[2].id, 'eu.kanade.tachiyomi.animeextension.fr.nosource');
      expect(parsed[2].lang, 'fr');
    });

    test('parses Mihon manga sources in field 8 cleanly', () {
      final mangaSource = <int>[
        ..._encodeVarintField(1, 55501),
        ..._encodeStringField(2, 'MangaDex'),
        ..._encodeStringField(3, 'en'),
      ];
      final ext = <int>[
        ..._encodeStringField(1, 'MangaDex'),
        ..._encodeStringField(2, 'eu.kanade.tachiyomi.extension.en.mangadex'),
        ..._encodeLenField(
          3,
          [
            ..._encodeStringField(1, 'https://example.com/mangadex.apk'),
          ],
        ),
        ..._encodeStringField(6, '1.4.200'),
        ..._encodeVarintField(7, 2), // mixed -> NSFW
        ..._encodeLenField(8, mangaSource), // sources in field 8
      ];

      final parsed = parseTachiyomiPbIndex<ASource>(
        body: _buildStorePb([ext]),
        repoUrl: 'https://raw.githubusercontent.com/keiyoushi/extensions/repo/index.pb',
        targetType: ItemType.manga,
        factory: (e) => ASource(
          id: e.id,
          name: e.name,
          pkgName: e.pkgName,
          lang: e.lang,
          version: e.version,
          isNsfw: e.isNsfw,
          itemType: e.itemType,
        ),
      );

      expect(parsed.length, 1);
      expect(parsed.single.id, '55501');
      expect(parsed.single.lang, 'en');
      expect(parsed.single.isNsfw, isTrue);
    });
  });

  group('Extension.normalizeRepoUrl & version / filtering helpers', () {
    test('normalizes GitHub /raw/, /raw/refs/heads/, /blob/, /tree/, and cloudstreamrepo://', () {
      expect(
        Extension.normalizeRepoUrl(
          'https://github.com/yuzono/manga-repo/raw/repo/index.min.json',
        ),
        'https://raw.githubusercontent.com/yuzono/manga-repo/repo/index.min.json',
      );
      expect(
        Extension.normalizeRepoUrl(
          'https://github.com/yuzono/anime-repo/raw/refs/heads/repo/index.pb',
        ),
        'https://raw.githubusercontent.com/yuzono/anime-repo/repo/index.pb',
      );
      expect(
        Extension.normalizeRepoUrl(
          'https://github.com/owner/repo/blob/main/repo.json',
        ),
        'https://raw.githubusercontent.com/owner/repo/main/repo.json',
      );
      expect(
        Extension.normalizeRepoUrl(
          'https://github.com/owner/repo/tree/repo',
        ),
        'https://raw.githubusercontent.com/owner/repo/repo',
      );
      expect(
        Extension.normalizeRepoUrl(
          'cloudstreamrepo://shortslug',
          allowCuttlyShortcode: true,
        ),
        'https://cutt.ly/shortslug',
      );
    });

    test('compareVersions handles v-prefixes, prereleases, and differing segment counts', () {
      final ext = _FakeExtension(const []);
      expect(ext.compareVersions('v16.12', '16.11'), greaterThan(0));
      expect(ext.compareVersions('1.4.2-beta', '1.4.2'), equals(0));
      expect(ext.compareVersions('2.0.1+5', '2.0.1+2'), greaterThan(0));
      expect(ext.compareVersions('1.0', '1.0.0'), equals(0));
      expect(ext.compareVersions('1.2.3', '1.10.0'), lessThan(0));
    });

    test('filterAvailableAgainstInstalled matches by both id and pkgName for multi-source APKs', () {
      final raw = [
        ASource(
          id: '101',
          name: 'MultiSource',
          pkgName: 'eu.kanade.tachiyomi.animeextension.all.multi',
        ),
        ASource(
          id: '102',
          name: 'OtherSource',
          pkgName: 'eu.kanade.tachiyomi.animeextension.en.other',
        ),
      ];
      // Natively loaded multi-source entry has a sibling source id ('999') but same pkgName.
      final installed = [
        ASource(
          id: '999',
          name: 'MultiSource (EN)',
          pkgName: 'eu.kanade.tachiyomi.animeextension.all.multi',
        ),
      ];

      final filtered = Extension.filterAvailableAgainstInstalled(raw, installed);
      expect(filtered.map((s) => s.id), ['102']);
    });

    test('detectTachiyomiUpdates propagates repo, apkUrlOverride, and versionLast cleanly', () {
      final ext = _FakeExtension(const []);
      final installedSource = ASource(
        id: '777',
        name: 'Gogo',
        pkgName: 'eu.kanade.tachiyomi.animeextension.en.gogo',
        version: '14.1',
        itemType: ItemType.anime,
      );
      ext.anime.installed.value = [installedSource];

      final repoSource = ASource(
        id: '777',
        name: 'Gogo',
        pkgName: 'eu.kanade.tachiyomi.animeextension.en.gogo',
        version: '14.5',
        apkName: 'gogo-14.5.apk',
        apkUrlOverride: 'https://cdn.example.com/gogo-14.5.apk',
        repo: 'https://raw.githubusercontent.com/yuzono/anime-repo/repo/index.pb',
        iconUrl: 'https://cdn.example.com/gogo.png',
        itemType: ItemType.anime,
      );

      detectTachiyomiUpdates(ext, [repoSource], ItemType.anime);

      final updated = ext.anime.installed.value.single as PackagedSource;
      expect(updated.hasUpdate, isTrue);
      expect(updated.versionLast, '14.5');
      expect(updated.apkUrl, 'https://cdn.example.com/gogo-14.5.apk');
      expect(
        updated.repo,
        'https://raw.githubusercontent.com/yuzono/anime-repo/repo/index.pb',
      );
    });
  });
}
