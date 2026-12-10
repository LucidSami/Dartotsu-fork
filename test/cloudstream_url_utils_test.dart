import 'package:weebverse_extension_bridge/Services/CloudStream/CloudStreamAndroid/CloudStreamExtensions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CloudStream URL & Filename Utils', () {
    test('normalizeCloudStreamUrl handles cloudstreamrepo scheme, github blobs, shortcodes, and spaces', () {
      expect(
        CloudStreamExtensions.normalizeCloudStreamUrl(
          'cloudstreamrepo://raw.githubusercontent.com/user/repo/main/repo.json',
        ),
        equals('https://raw.githubusercontent.com/user/repo/main/repo.json'),
      );

      expect(
        CloudStreamExtensions.normalizeCloudStreamUrl(
          'https://github.com/user/repo/blob/main/plugins/repo.json',
        ),
        equals('https://raw.githubusercontent.com/user/repo/main/plugins/repo.json'),
      );

      expect(
        CloudStreamExtensions.normalizeCloudStreamUrl('cs3shortcode'),
        equals('https://cutt.ly/cs3shortcode'),
      );

      expect(
        CloudStreamExtensions.normalizeCloudStreamUrl(
          'https://example.com/my plugin/Extension Name.cs3',
        ),
        equals('https://example.com/my%20plugin/Extension%20Name.cs3'),
      );
    });

    test('safeFileBaseName strips colons and illegal filesystem characters', () {
      expect(
        CloudStreamExtensions.safeFileBaseName('Provider: HD/2K?Test*'),
        equals('Provider__HD_2K_Test_'),
      );
      expect(
        CloudStreamExtensions.safeFileBaseName('Valid-Name_1.0'),
        equals('Valid-Name_1.0'),
      );
      expect(
        CloudStreamExtensions.safeFileBaseName('...'),
        equals('extension'),
      );
    });
  });
}
