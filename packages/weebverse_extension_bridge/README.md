# WeebVerse Extension Bridge

`weebverse_extension_bridge` is WeebVerse's unified extension and custom runtime bridge for **Aniyomi**, **CloudStream**, **Mangayomi**, **LNReader**, and **TorrServer / RustTorrent** across Android, Linux, Windows, macOS, and iOS.

## Custom Built-In Runtime Architecture

- **Android**: Loads `assets/runtime/weebverse_runtime_host.apk` (`com.weebverse.runtimehost`) via `WeebVerseExtensionBridgePlugin` (`com.weebverse.extension_bridge`).
- **Linux, Windows, macOS**: Bundles prebuilt `aniyomiDesktop-plugin.jar` and `cloudStreamDesktop-plugin.jar` from `runtimeManager/` alongside a stripped Java 21 JRE via `BundledRuntimeLocator`.
- **iOS**: Embeds an in-process OpenJDK Zero runtime with `embedded-bridge.jar` and `-PiosRuntime=true` plugin JARs.
- **Torrent Engine**: Embedded `librqbit` Rust engine (`weebverse_torrent`) on Android/Linux/Windows and embedded `TorrServerKit` on iOS/macOS.

## Usage

```dart
import 'package:weebverse_extension_bridge/weebverse_extension_bridge.dart';

await WeebVerseExtensionBridge.init(
  isarInstance: prefIsar,
);
```
