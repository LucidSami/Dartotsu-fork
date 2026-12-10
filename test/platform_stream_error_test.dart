import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weebverse/Screens/Error/ErrorScreen.dart';

void main() {
  group('Platform Stream Teardown Error Handling', () {
    test('isBenignPlatformError identifies "No active stream to cancel"', () {
      final exc = PlatformException(
        code: 'error',
        message: 'No active stream to cancel',
      );
      expect(isBenignPlatformError(exc), isTrue);
      expect(isBenignPlatformError(exc.toString()), isTrue);
    });

    test('isBenignPlatformError identifies "while de-activating platform stream"', () {
      const err = 'FlutterError: while de-activating platform stream on channel flutter_media_session_events';
      expect(isBenignPlatformError(err), isTrue);
    });

    test('isBenignPlatformError returns false for real errors', () {
      final exc = PlatformException(code: '404', message: 'Not found');
      expect(isBenignPlatformError(exc), isFalse);
      expect(isBenignPlatformError('Exception: crash in database'), isFalse);
    });

    test('handleError safely drops benign stream teardown errors without throwing', () {
      final exc = PlatformException(
        code: 'error',
        message: 'No active stream to cancel',
      );
      expect(() => handleError(exc, null), returnsNormally);
    });
  });
}
