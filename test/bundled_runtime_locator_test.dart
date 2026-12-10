import 'dart:io';

import 'package:weebverse_extension_bridge/Runtime/BundledRuntimeLocator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  group('BundledRuntimeLocator', () {
    late Directory tempRoot;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('weebverse_rt_test_');
    });

    tearDown(() async {
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('resolves bundled desktop plugins and JRE 21 on Linux layout', () async {
      final exeDir = Directory(p.join(tempRoot.path, 'linux_bundle'))
        ..createSync(recursive: true);
      final exePath = p.join(exeDir.path, 'weebverse');
      final pluginsDir = Directory(p.join(exeDir.path, 'data', 'runtime', 'plugins'))
        ..createSync(recursive: true);
      final jreBinDir = Directory(p.join(exeDir.path, 'data', 'runtime', 'jre-21', 'bin'))
        ..createSync(recursive: true);

      final aniyomiJar = File(p.join(pluginsDir.path, 'aniyomiDesktop-plugin.jar'))
        ..writeAsStringSync('jar');
      final cloudStreamJar = File(p.join(pluginsDir.path, 'cloudStreamDesktop-plugin.jar'))
        ..writeAsStringSync('jar');
      final javaBin = File(p.join(jreBinDir.path, 'java'))..writeAsStringSync('java');

      expect(
        BundledRuntimeLocator.resolvePluginPath(
          'aniyomiDesktop-plugin.jar',
          executablePath: exePath,
          operatingSystem: 'linux',
        ),
        aniyomiJar.path,
      );
      expect(
        BundledRuntimeLocator.resolvePluginPath(
          'cloudStreamDesktop-plugin.jar',
          executablePath: exePath,
          operatingSystem: 'linux',
        ),
        cloudStreamJar.path,
      );
      expect(
        BundledRuntimeLocator.resolveBundledJavaPath(
          executablePath: exePath,
          operatingSystem: 'linux',
        ),
        javaBin.path,
      );
    });

    test('resolves bundled plugins and java.exe on Windows layout', () async {
      final exeDir = Directory(p.join(tempRoot.path, 'win_bundle'))
        ..createSync(recursive: true);
      final exePath = p.join(exeDir.path, 'weebverse.exe');
      final pluginsDir = Directory(p.join(exeDir.path, 'data', 'runtime', 'plugins'))
        ..createSync(recursive: true);
      final jreBinDir = Directory(p.join(exeDir.path, 'data', 'runtime', 'jre-21', 'bin'))
        ..createSync(recursive: true);

      final cloudStreamJar = File(p.join(pluginsDir.path, 'cloudStreamDesktop-plugin.jar'))
        ..writeAsStringSync('jar');
      final javaExe = File(p.join(jreBinDir.path, 'java.exe'))..writeAsStringSync('java');

      expect(
        BundledRuntimeLocator.resolvePluginPath(
          'cloudStreamDesktop-plugin.jar',
          executablePath: exePath,
          operatingSystem: 'windows',
        ),
        cloudStreamJar.path,
      );
      expect(
        BundledRuntimeLocator.resolveBundledJavaPath(
          executablePath: exePath,
          operatingSystem: 'windows',
        ),
        javaExe.path,
      );
    });

    test('resolves bundled plugins and JRE inside macOS .app Contents/Resources', () async {
      final macosDir = Directory(p.join(tempRoot.path, 'WeebVerse.app', 'Contents', 'MacOS'))
        ..createSync(recursive: true);
      final exePath = p.join(macosDir.path, 'WeebVerse');
      final resPluginsDir = Directory(
        p.join(tempRoot.path, 'WeebVerse.app', 'Contents', 'Resources', 'runtime', 'plugins'),
      )..createSync(recursive: true);
      final jreBinDir = Directory(
        p.join(
          tempRoot.path,
          'WeebVerse.app',
          'Contents',
          'Resources',
          'runtime',
          'jre-21',
          'Contents',
          'Home',
          'bin',
        ),
      )..createSync(recursive: true);

      final aniyomiJar = File(p.join(resPluginsDir.path, 'aniyomiDesktop-plugin.jar'))
        ..writeAsStringSync('jar');
      final javaBin = File(p.join(jreBinDir.path, 'java'))..writeAsStringSync('java');

      expect(
        BundledRuntimeLocator.resolvePluginPath(
          'aniyomiDesktop-plugin.jar',
          executablePath: exePath,
          operatingSystem: 'macos',
        ),
        aniyomiJar.path,
      );
      expect(
        BundledRuntimeLocator.resolveBundledJavaPath(
          executablePath: exePath,
          operatingSystem: 'macos',
        ),
        javaBin.path,
      );
    });

    test('resolves bundled iOS plugin JARs from resource bundle directory', () async {
      final iosRtDir = Directory(p.join(tempRoot.path, 'ios_runtime_bundle'))
        ..createSync(recursive: true);
      final pluginsDir = Directory(p.join(iosRtDir.path, 'plugins'))
        ..createSync(recursive: true);
      final aniyomiJar = File(p.join(pluginsDir.path, 'aniyomiDesktop-plugin.jar'))
        ..writeAsStringSync('jar');

      expect(
        BundledRuntimeLocator.resolvePluginPath(
          'aniyomiDesktop-plugin.jar',
          iosResourceDir: iosRtDir.path,
          operatingSystem: 'ios',
        ),
        aniyomiJar.path,
      );
      expect(
        BundledRuntimeLocator.resolveBundledJavaPath(
          operatingSystem: 'ios',
        ),
        isNull,
      );
    });

    test('returns null cleanly when no bundled runtime exists', () {
      expect(
        BundledRuntimeLocator.resolvePluginPath(
          'cloudStreamDesktop-plugin.jar',
          executablePath: p.join(tempRoot.path, 'missing', 'weebverse'),
          operatingSystem: 'linux',
        ),
        isNull,
      );
      expect(
        BundledRuntimeLocator.resolveBundledJavaPath(
          executablePath: p.join(tempRoot.path, 'missing', 'weebverse'),
          operatingSystem: 'linux',
        ),
        isNull,
      );
    });
  });
}
