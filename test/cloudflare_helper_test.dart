import 'package:weebverse/Screens/Detail/Tabs/Watch/Functions/CloudflareHelper.dart';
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

    test('isChallengeTitle identifies challenge pages vs real website titles', () {
      expect(CloudflareHelper.isChallengeTitle(null), isTrue);
      expect(CloudflareHelper.isChallengeTitle(''), isTrue);
      expect(CloudflareHelper.isChallengeTitle('   '), isTrue);
      expect(CloudflareHelper.isChallengeTitle('Just a moment...'), isTrue);
      expect(
        CloudflareHelper.isChallengeTitle('Attention Required! | Cloudflare'),
        isTrue,
      );
      expect(
        CloudflareHelper.isChallengeTitle('Security Verification'),
        isTrue,
      );
      expect(
        CloudflareHelper.isChallengeTitle('Verifying you are human'),
        isTrue,
      );
      expect(CloudflareHelper.isChallengeTitle('DDoS-Guard check'), isTrue);

      expect(CloudflareHelper.isChallengeTitle('AnimePahe :: Home'), isFalse);
      expect(CloudflareHelper.isChallengeTitle('HiAnime'), isFalse);
    });

    test('hasFreshClearanceCookie requires non-empty changed cf_clearance', () {
      expect(
        CloudflareHelper.hasFreshClearanceCookie([
          const MapEntry('session', 'abc'),
        ]),
        isFalse,
      );
      expect(
        CloudflareHelper.hasFreshClearanceCookie([
          const MapEntry('cf_clearance', ''),
        ]),
        isFalse,
      );
      expect(
        CloudflareHelper.hasFreshClearanceCookie(
          [const MapEntry('cf_clearance', 'old_token')],
          initialClearance: 'old_token',
        ),
        isFalse,
      );
      expect(
        CloudflareHelper.hasFreshClearanceCookie(
          [const MapEntry('cf_clearance', 'new_token')],
          initialClearance: 'old_token',
        ),
        isTrue,
      );
      expect(
        CloudflareHelper.hasFreshClearanceCookie([
          const MapEntry('cf_clearance', 'fresh_token'),
        ]),
        isTrue,
      );
    });

    test('shouldAutoCompleteVerification requires finished load, clearance cookie, and non-challenge title', () {
      expect(
        CloudflareHelper.shouldAutoCompleteVerification(
          pageFinished: false,
          title: 'AnimePahe :: Home',
          hasFreshClearance: true,
        ),
        isFalse,
      );
      expect(
        CloudflareHelper.shouldAutoCompleteVerification(
          pageFinished: true,
          title: 'Just a moment...',
          hasFreshClearance: true,
        ),
        isFalse,
      );
      expect(
        CloudflareHelper.shouldAutoCompleteVerification(
          pageFinished: true,
          title: 'AnimePahe :: Home',
          hasFreshClearance: false,
        ),
        isFalse,
      );
      expect(
        CloudflareHelper.shouldAutoCompleteVerification(
          pageFinished: true,
          title: 'AnimePahe :: Home',
          hasFreshClearance: true,
        ),
        isTrue,
      );
    });
  });
}
