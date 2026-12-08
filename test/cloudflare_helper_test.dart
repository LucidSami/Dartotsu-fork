import 'package:dartotsu/Screens/Detail/Tabs/Watch/Functions/CloudflareHelper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CloudflareHelper', () {
    test('isCloudflareError detects Cloudflare signals and ignores unrelated errors', () {
      expect(
        CloudflareHelper.isCloudflareError(
          Exception('CLOUDFLARE_CHALLENGE:https://animepahe.ru/api'),
        ),
        isTrue,
      );
      expect(
        CloudflareHelper.isCloudflareError(
          'Cloudflare challenge required. Please solve Cloudflare in WebView',
        ),
        isTrue,
      );
      expect(
        CloudflareHelper.isCloudflareError('Failed with HTTP error 403'),
        isTrue,
      );
      expect(
        CloudflareHelper.isCloudflareError('HTTP 503 Service Unavailable'),
        isTrue,
      );

      expect(CloudflareHelper.isCloudflareError('SocketException: Failed host lookup'), isFalse);
      expect(CloudflareHelper.isCloudflareError('Media id=4035 not found'), isFalse);
      expect(CloudflareHelper.isCloudflareError(null), isFalse);
    });

    test('extractChallengeUrl parses CLOUDFLARE_CHALLENGE prefix or normalizes fallback', () {
      expect(
        CloudflareHelper.extractChallengeUrl(
          'IOException: CLOUDFLARE_CHALLENGE:https://example.com/watch/ep-1)',
          fallbackUrl: 'https://fallback.example',
        ),
        equals('https://example.com/watch/ep-1'),
      );

      expect(
        CloudflareHelper.extractChallengeUrl(
          'HTTP 403 Forbidden',
          fallbackUrl: 'example.com',
        ),
        equals('https://example.com'),
      );

      expect(
        CloudflareHelper.extractChallengeUrl('HTTP 403', fallbackUrl: '   '),
        isNull,
      );
    });
  });
}
