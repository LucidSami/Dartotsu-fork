import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../Extensions/BridgeSourceMethods.dart';
import '../../weebverse_extension_bridge.dart';

List<Video> _parseCloudStreamVideos(List<dynamic> list) {
  final videos = <Video>[];
  for (final e in list) {
    if (e == null) continue;
    try {
      videos.add(Video.fromCs(Map<String, dynamic>.from(e as Map)));
    } catch (err) {
      debugPrint('Skipping malformed CloudStream video entry: $err');
    }
  }
  return videos;
}

class CloudStreamSourceMethods<T extends Source>
    extends BridgeSourceMethods<T> {
  CloudStreamSourceMethods(super.source, super.bridge);

  static bool _isCloudflareError(Object error) {
    final msg = error.toString();
    final lower = msg.toLowerCase();
    return msg.contains('CLOUDFLARE_CHALLENGE:') ||
        lower.contains('cloudflare') ||
        lower.contains('cf_clearance') ||
        lower.contains('just a moment') ||
        RegExp(r'\b(403|503)\b').hasMatch(lower);
  }

  static const _runtimeBridgeChannel = MethodChannel('weebverseRuntimeBridge');
  static const videoStreamChannel =
      EventChannel('cloudstreamExtensionBridge/videoStream');

  @override
  Future<Pages> search(String query, int page, List<dynamic> filters) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) {
      return Pages(list: [], hasNextPage: false);
    }
    final result = await bridge.call<Map<String, dynamic>>('search', {
      'apiName': source.id,
      'sourceId': source.id,
      'isAnime': isAnime,
      'query': cleanQuery,
      'page': page,
    });
    return compute(Pages.fromJson, result);
  }

  @override
  Future<Pages> getPopular(int page) async {
    if (Platform.isAndroid) {
      return Pages(list: [], hasNextPage: false);
    }
    return super.getPopular(page);
  }

  @override
  Future<Pages> getLatestUpdates(int page) async {
    if (Platform.isAndroid) {
      return Pages(list: [], hasNextPage: false);
    }
    return super.getLatestUpdates(page);
  }

  @override
  Future<DMedia> getDetail(DMedia media) async {
    final result = await bridge.call<Map<String, dynamic>>('getDetail', {
      'apiName': source.id,
      'sourceId': source.id,
      'isAnime': isAnime,
      'url': media.url,
      'media': jsonEncode({
        'title': media.title,
        'url': media.url,
        'thumbnail_url': media.cover,
        'description': media.description,
        'author': media.author,
        'artist': media.artist,
        'genre': media.genre,
      }),
    });
    return compute(DMedia.fromCs, result);
  }

  @override
  Future<List<Video>> getVideoList(DEpisode episode) async {
    try {
      final result = await bridge.call<List<dynamic>>('getVideoList', {
        'apiName': source.id,
        'sourceId': source.id,
        'isAnime': isAnime,
        'url': episode.url,
        'episode': jsonEncode({
          'name': episode.originalName ?? episode.name,
          'url': episode.url,
          'episode_number':
              episode.originalEpisodeNumber ?? episode.episodeNumber,
        }),
      });
      return compute(_parseCloudStreamVideos, result);
    } catch (e) {
      if (_isCloudflareError(e)) {
        rethrow;
      }
      debugPrint('CloudStream getVideoList error: $e');
      return [];
    }
  }

  @override
  Stream<List<Video>> getVideoListStream(DEpisode episode) {
    if (!Platform.isAndroid) {
      return Stream.fromFuture(getVideoList(episode));
    }
    final token = 'cs_${DateTime.now().microsecondsSinceEpoch}';
    final controller = StreamController<List<Video>>();

    final subscription = videoStreamChannel.receiveBroadcastStream({
      'apiName': source.id,
      'url': episode.url,
      'parameters': {'token': token},
    }).listen(
      (event) {
        try {
          final Map<String, dynamic> data =
              Map<String, dynamic>.from(event as Map);
          final video = Video.fromCs(data);
          if (!controller.isClosed) {
            controller.add([video]);
          }
        } catch (e) {
          debugPrint('Error parsing CloudStream video stream event: $e');
        }
      },
      onError: (error) {
        if (!controller.isClosed) {
          controller.addError(error);
        }
      },
      onDone: () {
        if (!controller.isClosed) {
          controller.close();
        }
      },
      cancelOnError: false,
    );

    controller.onCancel = () {
      subscription.cancel();
      unawaited(cancelRequest(token));
    };

    return controller.stream;
  }

  @override
  Future<List<PageUrl>> getPageList(DEpisode episode) {
    throw UnimplementedError();
  }

  @override
  Future<String?> getNovelContent(DEpisode episode) async {
    throw UnimplementedError();
  }

  @override
  Future<List<SourcePreference>> getPreference() async => const [];

  @override
  Future<bool> setPreference(SourcePreference pref, dynamic value) async =>
      false;

  Future<bool> openNativeSettings() async {
    if (!Platform.isAndroid) return false;
    try {
      final result = await const MethodChannel('cloudstreamExtensionBridge').invokeMethod<bool>('openSettings', {
        'pluginName': source.name ?? source.id ?? '',
      });
      return result ?? false;
    } catch (e) {
      return false;
    }
  }

  @override
  Future<void> cancelRequest(String token) async {
    if (!Platform.isAndroid) return;
    try {
      await _runtimeBridgeChannel.invokeMethod('cancelRequest', {'token': token});
    } catch (_) {}
  }
}
