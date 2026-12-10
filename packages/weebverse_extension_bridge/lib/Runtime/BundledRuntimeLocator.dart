import 'dart:io';

import 'package:path/path.dart' as p;

import '../Engines/JavaEngine/Bridge/EmbeddedJvmBridge.dart';
import '../Logger.dart';

class BundledRuntimeLocator {
  BundledRuntimeLocator._();

  static String? _cachedIosResourceDir;

  static Future<void> init({
    String? iosRuntimeResourcePathOverride,
    String? executablePathOverride,
  }) async {
    if (iosRuntimeResourcePathOverride != null) {
      _cachedIosResourceDir = iosRuntimeResourcePathOverride;
      return;
    }

    if (Platform.isIOS) {
      try {
        _cachedIosResourceDir = await EmbeddedJvmBridge.getRuntimeResourcePath();
      } catch (e) {
        Logger.log('Failed to resolve iOS runtime resource path: $e');
      }
    }
  }

  static List<String> candidateRuntimeRoots({
    String? executablePath,
    String? iosResourceDir,
    String? operatingSystem,
  }) {
    final os = (operatingSystem ?? Platform.operatingSystem).toLowerCase();
    if (os == 'android') return const [];

    if (os == 'ios') {
      final resDir = iosResourceDir ?? _cachedIosResourceDir;
      if (resDir == null || resDir.isEmpty) return const [];
      return [
        resDir,
        p.join(resDir, 'runtime'),
      ];
    }

    final exePath = executablePath ?? Platform.resolvedExecutable;
    if (exePath.isEmpty) return const [];
    final exeDir = p.dirname(exePath);

    if (os == 'macos') {
      final contentsDir = p.normalize(p.join(exeDir, '..'));
      return [
        p.join(contentsDir, 'Resources', 'runtime'),
        p.join(contentsDir, 'Frameworks', 'runtime'),
        p.join(exeDir, 'data', 'runtime'),
      ];
    }

    // Linux & Windows
    return [
      p.join(exeDir, 'data', 'runtime'),
      p.join(exeDir, 'runtime'),
    ];
  }

  static String? resolvePluginPath(
    String fileName, {
    String? executablePath,
    String? iosResourceDir,
    String? operatingSystem,
  }) {
    for (final root in candidateRuntimeRoots(
      executablePath: executablePath,
      iosResourceDir: iosResourceDir,
      operatingSystem: operatingSystem,
    )) {
      final inPluginsDir = p.join(root, 'plugins', fileName);
      if (File(inPluginsDir).existsSync()) {
        return inPluginsDir;
      }
      final direct = p.join(root, fileName);
      if (File(direct).existsSync()) {
        return direct;
      }
    }
    return null;
  }

  static String? resolveBundledJavaPath({
    String? executablePath,
    String? operatingSystem,
  }) {
    final os = (operatingSystem ?? Platform.operatingSystem).toLowerCase();
    if (os == 'android' || os == 'ios') return null;

    final exeName = os == 'windows' ? 'java.exe' : 'java';
    for (final root in candidateRuntimeRoots(
      executablePath: executablePath,
      operatingSystem: os,
    )) {
      final candidates = <String>[
        p.join(root, 'jre-21', 'bin', exeName),
        if (os == 'macos') p.join(root, 'jre-21', 'Contents', 'Home', 'bin', exeName),
        p.join(root, 'jre', 'bin', exeName),
        if (os == 'macos') p.join(root, 'jre', 'Contents', 'Home', 'bin', exeName),
      ];
      for (final candidate in candidates) {
        if (File(candidate).existsSync()) {
          return candidate;
        }
      }
    }
    return null;
  }

  static bool hasBundledPlugin(String fileName) =>
      resolvePluginPath(fileName) != null;

  static bool get hasAnyBundledPlugin =>
      hasBundledPlugin('aniyomiDesktop-plugin.jar') ||
      hasBundledPlugin('cloudStreamDesktop-plugin.jar');
}
