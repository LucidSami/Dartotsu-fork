import 'weebverse_extension_bridge.dart';

class Logger {
  static void log(String message, {bool show = false}) {
    WeebVerseExtensionBridge.context.onLog(message, show);
  }
}
