import 'dart:async';

import 'package:weebverse_extension_bridge/AddonManager.dart';
import 'package:weebverse_extension_bridge/Engines/TorrentEngine/LibTorrentAddon.dart';
import 'package:weebverse_extension_bridge/Models/Video.dart' as v;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:media_kit/media_kit.dart';

import '../SubtitleTextFormatter.dart';

class Chapter {
  final String title;
  final double startTime;

  Chapter({required this.title, required this.startTime});
}

/// Shared abstraction for video player engines (`ExoVideoPlayer` on Android
/// with Media3 pure HW + LTPO VRR, and `MediaKitPlayer` for MPV / desktop / Hi10p fallback).
abstract class BaseVideoPlayer extends GetxController {
  Rx<BoxFit> resizeMode;
  dynamic settings;

  BaseVideoPlayer(this.resizeMode, this.settings);

  Rx<Duration> currentTime = Duration.zero.obs;
  Rx<Duration> maxTime = Duration.zero.obs;
  Rx<Duration> bufferingTime = Duration.zero.obs;
  RxBool isBuffering = true.obs;
  RxBool isPlaying = false.obs;
  RxBool isCompleted = false.obs;
  RxList<SubtitleTrack> subtitles = <SubtitleTrack>[].obs;
  RxList<AudioTrack> audios = <AudioTrack>[].obs;
  RxList<String> subtitle = <String>[].obs;
  RxList<String> topSubtitle = <String>[].obs;
  RxList<Chapter> chapters = <Chapter>[].obs;

  void updateSubtitleCues(
    List<String> rawBottom, {
    List<String> rawTop = const [],
  }) {
    final parsed = SubtitleTextFormatter.parseLines(
      rawBottom,
      rawTopLines: rawTop,
    );
    if (!subtitleLinesEqual(subtitle, parsed.bottomLines)) {
      subtitle.value = List<String>.from(parsed.bottomLines);
    }
    if (!subtitleLinesEqual(topSubtitle, parsed.topLines)) {
      topSubtitle.value = List<String>.from(parsed.topLines);
    }
  }

  void clearSubtitles() {
    if (subtitle.isNotEmpty) {
      subtitle.clear();
    }
    if (topSubtitle.isNotEmpty) {
      topSubtitle.clear();
    }
  }
  Rx<double> currentSpeed = 1.0.obs;
  Rx<String?> currentSubtitleLanguage = Rx<String?>(null);
  Rx<String?> currentSubtitleUri = Rx<String?>(null);
  Rx<double> videoFps = 0.0.obs;
  RxBool isResolvingTorrent = false.obs;

  Future<void> open(
    v.Video video,
    Duration duration, {
    String? episodeNumber,
  });

  void listenToPlayerStream();

  Widget playerWidget();

  Future<void> play();

  Future<void> pause();

  Future<void> playOrPause();

  Future<void> seek(Duration duration);

  Future<void> seekFast(Duration duration) => seek(duration);

  Future<void> stepFrame(bool forward) async {}

  Future<void> setRate(double rate);

  Future<void> setVolume(double volume);

  Future<void> setSubtitle(String subtitleUri, String language, bool isUri);

  Future<void> resetSubtitle();

  Future<void> setAudio(String audioUri, String language, bool isUri);

  /// Switches the active file in a currently streaming multi-file torrent.
  Future<void> switchTorrentFile(int fileId) async {}

  bool isTorrentUrl(String url) {
    final lower = url.toLowerCase();
    return lower.startsWith('magnet:') ||
        lower.endsWith('.torrent') ||
        lower.contains('.torrent?');
  }

  bool isTorrServerStreamUrl(String url) {
    return url.contains(':8090/stream') ||
        url.contains(':41001/stream') ||
        url.contains('/stream/');
  }

  Future<String> resolvePlaybackUrl(
    v.Video video, {
    String? episodeNumber,
  }) async {
    var url = video.url;
    if (isTorrentUrl(url)) {
      isResolvingTorrent.value = true;
      try {
        final addon = Get.find<AddonManager>().get<LibtorrentAddon>();
        final fileIndex = int.tryParse(
          video.headers?['fileId'] ?? video.headers?['file_index'] ?? '',
        );
        url = await addon.startStream(
          url: url,
          fileIndex: fileIndex,
          episodeNumber: episodeNumber,
        );
      } finally {
        isResolvingTorrent.value = false;
      }
    } else if (isTorrServerStreamUrl(url)) {
      try {
        final addon = Get.find<AddonManager>().get<LibtorrentAddon>();
        await addon.ensureStarted();
      } catch (_) {}
    } else {
      unawaited(stopTorrentImmediately());
    }
    return url;
  }

  Future<void> stopTorrentImmediately() async {
    if (!Get.isRegistered<AddonManager>()) return;
    try {
      final addon = Get.find<AddonManager>().get<LibtorrentAddon>();
      if (addon.activeHash != null || addon.isRunning) {
        await addon.stop();
      }
    } catch (_) {}
  }

  void scheduleTorrentCleanup() {
    unawaited(stopTorrentImmediately());
  }
}
