import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:weebverse/Preferences/IsarDataClasses/MediaSettings/MediaSettings.dart';
import 'package:weebverse/Preferences/IsarDataClasses/ShowResponse/ShowResponse.dart';
import 'package:weebverse_extension_bridge/weebverse_extension_bridge.dart'
    hide isar;
import 'package:flutter/material.dart';
import 'package:isar_community/isar.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../Theme/LanguageSwitcher.dart';
import '../logger.dart';
import '../main.dart';
import 'IsarDataClasses/DefaultPlayerSettings/DefaultPlayerSettings.dart';
import 'IsarDataClasses/DefaultReaderSettings/DafaultReaderSettings.dart';
import 'IsarDataClasses/KeyValue/KeyValues.dart';
import 'IsarDataClasses/MalToken/MalToken.dart';

part 'Preferences.dart';

T loadData<T>(Pref<T> pref) => PrefManager.getVal<T>(pref);

T? loadCustomData<T>(String key, {T? defaultValue}) =>
    PrefManager.getCustomVal<T>(key, defaultValue: defaultValue);

void saveData<T>(Pref<T> pref, T value) => PrefManager.setVal<T>(pref, value);

void saveCustomData<T>(String key, T value) =>
    PrefManager.setCustomVal<T>(key, value);

void removeData<T>(Pref<dynamic> pref) => PrefManager.removeVal<T>(pref);

void removeCustomData<T>(String key) => PrefManager.removeCustomVal<T>(key);

class Pref<T> {
  final String key;
  final T defaultValue;
  final PrefLocation location;

  const Pref(this.key, this.defaultValue, this.location);
}

enum PrefLocation {
  THEME,
  COMMON,
  PLAYER,
  READER,
  PROTECTED,
  OTHER;

  String label(BuildContext context) {
    final s = getString;
    switch (this) {
      case PrefLocation.THEME:
        return s.theme;
      case PrefLocation.COMMON:
        return s.common;
      case PrefLocation.PLAYER:
        return s.playerSettingsTitle;
      case PrefLocation.READER:
        return s.readerSettings;
      case PrefLocation.PROTECTED:
        return "Protected";
      case PrefLocation.OTHER:
        return "Other";
    }
  }
}

class PrefManager {
  static late Isar weebversePreferences;

  static final Map<String, dynamic> cache = {};

  static Future<void> init() async {
    try {
      final path = await getDirectory(subPath: 'settings');
      weebversePreferences = _open('WeebVerseSettings', path!.path);
      await _populateCache();
    } catch (e) {
      debugPrint('Error initializing preferences: $e');
    }
  }

  static Isar _open(String name, String directory) {
    isar = Isar.openSync(
      [
        KeyValueSchema,
        ResponseTokenSchema,
        MediaSettingsSchema,
        ShowResponseSchema,
        ...WeebVerseExtensionBridge.isarSchema,
      ],
      directory: directory,
      name: name,
      inspector: false,
    );

    return isar;
  }

  static void setVal<T>(Pref<T> pref, T value) {
    cache[pref.key] = value;
    _writeToIsar<T>(pref.key, value, pref.location);
  }

  static T getVal<T>(Pref<T> pref) {
    if (cache.containsKey(pref.key) == true) {
      if (T == Map<String, String>) {
        return (cache[pref.key] as Map<dynamic, dynamic>).cast<String, String>()
            as T;
      }
      return cache[pref.key] as T;
    }
    return pref.defaultValue;
  }

  static void setCustomVal<T>(
    String key,
    T value, {
    PrefLocation location = PrefLocation.OTHER,
  }) {
    cache[key] = value;
    _writeToIsar(key, value, location);
  }

  static T? getCustomVal<T>(
    String key, {
    T? defaultValue,
    PrefLocation location = PrefLocation.OTHER,
  }) => cache.containsKey(key) ? cache[key] as T? : defaultValue;

  static void removeVal<T>(Pref<dynamic> pref) async {
    cache.remove(pref.key);
    _removeFromIsar<T>(pref.key);
  }

  static void removeCustomVal<T>(String key) async {
    if (cache.containsKey(key)) {
      cache.remove(key);
    }
    _removeFromIsar<T>(key);
  }

  static Future<void> _writeToIsar<T>(
    String key,
    T value,
    PrefLocation loc,
  ) async {
    try {
      await weebversePreferences.writeTxn(() async {
        if (value is MediaSettings) {
          value.key = key;
          value.location = loc;
          await weebversePreferences.mediaSettings.put(value);
        } else if (value is ShowResponse) {
          value.key = key;
          value.location = loc;
          await weebversePreferences.showResponses.put(value);
        } else if (value is ResponseToken) {
          value.key = key;
          value.location = loc;
          await weebversePreferences.responseTokens.put(value);
        } else {
          final obj = KeyValue()
            ..key = key
            ..value = value
            ..location = loc;

          await weebversePreferences.keyValues.put(obj);
        }
      });
    } catch (e) {
      debugPrint("PrefManager _writeToIsar ignored error: $e");
    }
  }

  static Future<void> _removeFromIsar<T>(String key) async {
    try {
      await weebversePreferences.writeTxn(() async {
        if (T == MediaSettings) {
          await weebversePreferences.mediaSettings.deleteByKey(key);
        } else if (T == ResponseToken) {
          await weebversePreferences.responseTokens.deleteByKey(key);
        } else if (T == ShowResponse) {
          await weebversePreferences.showResponses.deleteByKey(key);
        } else {
          await weebversePreferences.keyValues.deleteByKey(key);
        }
      });
    } catch (e) {
      debugPrint("PrefManager _removeFromIsar ignored error: $e");
    }
  }

  static Future<void> _populateCache() async {
    final isar = weebversePreferences;
    final keyValues = await isar.keyValues.where().findAll();
    for (var item in keyValues) {
      cache[item.key] = item.value;
    }
    final selected = await isar.mediaSettings.where().findAll();
    for (var item in selected) {
      cache[item.key] = item;
    }
    final responseToken = await isar.responseTokens.where().findAll();
    for (var item in responseToken) {
      cache[item.key] = item;
    }
    final showResponse = await isar.showResponses.where().findAll();
    for (var item in showResponse) {
      cache[item.key] = item;
    }
  }

  static Future<PrefLocation> getLocationForKey(String key) async {
    final m = await weebversePreferences.mediaSettings.getByKey(key);

    if (m != null) return m.location;

    final s = await weebversePreferences.showResponses.getByKey(key);

    if (s != null) return s.location;

    final r = await weebversePreferences.responseTokens.getByKey(key);
    if (r != null) return r.location;

    final k = await weebversePreferences.keyValues.getByKey(key);
    if (k != null) return k.location;

    return PrefLocation.OTHER;
  }

  static dynamic parsePrefObject({
    required String key,
    required PrefLocation location,
    required dynamic value,
  }) {
    if (value is! Map<String, dynamic>) return value;

    try {
      return MediaSettings.fromJson(value);
    } catch (_) {}

    try {
      return ShowResponse.fromJson(value);
    } catch (_) {}

    try {
      return ResponseToken.fromJson(value);
    } catch (_) {}

    return value;
  }

  static Future<Directory?> getTmpDirectory() async {
    final defaultDirectory = await getDirectory();
    String dbDir = path.join(defaultDirectory!.path, 'tmp');
    await Directory(dbDir).create(recursive: true);
    return Directory(dbDir);
  }

  static Future<Directory?> getDirectory({
    String? subPath,
    bool useCustomPath = false,
    bool useSystemPath = true,
  }) async {
    try {
      final appDir = await getApplicationDocumentsDirectory();

      Future<Directory> ensureDir(String pathStr) async {
        final dir = Directory(pathStr.fixSeparator);
        if (!await dir.exists()) {
          await dir.create(recursive: true);
        }
        return dir;
      }

      String withAppRoot(String base) =>
          base.endsWith('WeebVerse') ? base : path.join(base, 'WeebVerse');

      final base = withAppRoot(appDir.path);
      return await ensureDir(path.join(base, subPath ?? ''));
    } catch (e) {
      logger('Error getting directory: $e');
      return await getApplicationDocumentsDirectory();
    }
  }

  static Future<bool> videoPermission() async {
    if (!Platform.isAndroid) return true;
    if (await Permission.videos.isDenied ||
        await Permission.videos.isPermanentlyDenied) {
      final state = await Permission.videos.request();
      return state.isGranted;
    }
    return true;
  }
}

extension StringPathExtension on String {
  String get fixSeparator {
    if (Platform.isWindows) {
      return replaceAll("/", path.separator);
    } else {
      return replaceAll("\\", "/");
    }
  }
}
