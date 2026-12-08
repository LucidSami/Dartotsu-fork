class Video {
  String? title;
  String url;
  String quality;
  Map<String, String>? headers;
  List<Track>? subtitles;
  List<Track>? audios;
  List<TimeStamp>? timeStamps;
  Map<String, dynamic>? extraData;
  Video(
    this.title,
    this.url,
    this.quality, {
    this.headers,
    this.subtitles,
    this.audios,
    this.timeStamps,
    this.extraData,
  });

  factory Video.fromJson(Map<String, dynamic> json) {
    // A video without a url is unusable - fail clearly here rather than
    // letting `null.toString()` silently produce the 4-character string
    // "null" as the url, which then fails much later (an HTTP request to a
    // bogus path) instead of at the point the bad data was actually seen.
    // Callers building a list from several of these (parseVideos) catch
    // this and skip just the one malformed entry.
    final url = json['url'];
    if (url == null) {
      throw FormatException('Video JSON is missing a "url" field: $json');
    }

    final title = json['title']?.toString().trim();
    final rawQuality = json['quality']?.toString().trim();
    final validTitle =
        (title != null && title != 'null' && title.isNotEmpty) ? title : null;
    final validQuality =
        (rawQuality != null && rawQuality != 'null' && rawQuality.isNotEmpty)
            ? rawQuality
            : null;

    var quality = validQuality ?? validTitle ?? 'Default';
    final videoTitle = validTitle ?? validQuality ?? 'Default';

    if (validTitle != null) {
      final titleLower = validTitle.toLowerCase();
      final qualityLower = quality.toLowerCase();
      if ((titleLower.contains('dub') && !qualityLower.contains('dub')) ||
          (titleLower.contains('sub') && !qualityLower.contains('sub'))) {
        quality = validTitle;
      }
    }

    return Video(
      videoTitle,
      url.toString().trim(),
      quality,
      headers: normalizeHeaders(
        (json['headers'] as Map?)
            ?.map((k, v) => MapEntry(k.toString(), v.toString())),
      ),
      subtitles: _parseTracks(json['subtitles']),
      audios: _parseTracks(json['audios'] ?? json['audioTracks']),
      timeStamps: _parseTimeStamps(json['timeStamps'] ?? json['timestamps']),
      extraData: json,
    );
  }

  /// Parses CloudStream video payloads whose headers often reside under
  /// `extraData['allHeaders']`.
  factory Video.fromCs(Map<String, dynamic> json) {
    final url = json['url'];
    if (url == null || url.toString().trim().isEmpty) {
      throw FormatException('CloudStream Video JSON is missing "url": $json');
    }

    final title = json['title']?.toString().trim();
    final rawQuality = json['quality']?.toString().trim();
    final validTitle =
        (title != null && title != 'null' && title.isNotEmpty) ? title : null;
    final validQuality =
        (rawQuality != null && rawQuality != 'null' && rawQuality.isNotEmpty)
            ? rawQuality
            : null;

    var quality = validQuality ?? validTitle ?? 'Default';
    final videoTitle = validTitle ?? validQuality ?? 'Default';

    if (validTitle != null) {
      final titleLower = validTitle.toLowerCase();
      final qualityLower = quality.toLowerCase();
      if ((titleLower.contains('dub') && !qualityLower.contains('dub')) ||
          (titleLower.contains('sub') && !qualityLower.contains('sub'))) {
        quality = validTitle;
      }
    }

    final extraAllHeaders = (json['extraData'] is Map)
        ? (json['extraData'] as Map)['allHeaders']
        : null;
    final mergedHeaders = <String, String>{};
    void putHeader(dynamic rawKey, dynamic rawVal) {
      if (rawKey == null || rawVal == null) return;
      final key = rawKey.toString().trim();
      final val = rawVal.toString().trim();
      if (key.isEmpty || val.isEmpty) return;
      final existingKey = mergedHeaders.keys.firstWhere(
        (k) => k.toLowerCase() == key.toLowerCase(),
        orElse: () => '',
      );
      if (existingKey.isNotEmpty) {
        mergedHeaders.remove(existingKey);
      }
      mergedHeaders[key] = val;
    }

    if (json['headers'] is Map) {
      (json['headers'] as Map).forEach(putHeader);
    }
    if (extraAllHeaders is Map) {
      extraAllHeaders.forEach(putHeader);
    }
    if (!mergedHeaders.keys.any((k) => k.toLowerCase() == 'referer')) {
      final topReferer = json['referer']?.toString().trim();
      if (topReferer != null && topReferer.isNotEmpty) {
        mergedHeaders['Referer'] = topReferer;
      }
    }

    return Video(
      videoTitle,
      url.toString().trim(),
      quality,
      headers: mergedHeaders.isEmpty ? null : normalizeHeaders(mergedHeaders),
      subtitles: _parseTracks(json['subtitles']),
      audios: _parseTracks(json['audios'] ?? json['audioTracks']),
      timeStamps: _parseTimeStamps(json['timeStamps'] ?? json['timestamps']),
      extraData: json,
    );
  }

  static List<Track> _parseTracks(dynamic value) {
    if (value is! List) return [];

    final tracks = <Track>[];
    for (final e in value) {
      if (e == null) continue;
      try {
        tracks.add(Track.fromJson(Map<String, dynamic>.from(e)));
      } catch (_) {
        // One malformed subtitle/audio track entry should not drop the
        // whole video.
      }
    }
    return tracks;
  }

  static List<TimeStamp> _parseTimeStamps(dynamic value) {
    if (value is! List) return [];

    final stamps = <TimeStamp>[];
    for (final e in value) {
      if (e == null) continue;
      try {
        stamps.add(TimeStamp.fromJson(Map<String, dynamic>.from(e)));
      } catch (_) {
        // One malformed timestamp (e.g. a non-numeric startTime) should not
        // drop the whole video - this used to throw straight out of
        // Video.fromJson and take the entire video list down with it.
      }
    }
    return stamps;
  }

  Map<String, dynamic> toJson() => {
    'title': title,
    'url': url,
    'quality': quality,
    'headers': normalizeHeaders(headers),
    'subtitles': subtitles?.map((e) => e.toJson()).toList(),
    'audios': audios?.map((e) => e.toJson()).toList(),
    'timeStamps': timeStamps?.map((e) => e.toJson()).toList(),
    if (extraData != null) 'extraData': extraData,
  };
}

/// Ensures HTTP headers (notably `Referer`) follow standard trailing-slash rules.
Map<String, String>? normalizeHeaders(Map<String, String>? headers) {
  if (headers == null) return null;

  final updated = Map<String, String>.from(headers);

  final refererKey = updated.keys.firstWhere(
    (k) => k.toLowerCase() == 'referer',
    orElse: () => '',
  );

  if (refererKey.isNotEmpty) {
    final value = updated[refererKey];
    if (value != null && value.isNotEmpty && !value.endsWith('/')) {
      final uri = Uri.tryParse(value);
      if (uri != null && uri.path.isEmpty && !uri.hasQuery && !uri.hasFragment) {
        updated[refererKey] = '$value/';
      }
    }
  }

  return updated;
}

class TimeStamp {
  String? name;
  double startTime;
  double endTime;

  TimeStamp({this.name, required this.startTime, required this.endTime});

  factory TimeStamp.fromJson(Map<String, dynamic> json) {
    final start = json['startTime'] ?? json['start'];
    final end = json['endTime'] ?? json['end'];
    return TimeStamp(
      name: json['name']?.toString(),
      startTime: (start as num?)?.toDouble() ?? 0.0,
      endTime: (end as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'startTime': startTime,
    'endTime': endTime,
  };
}

class Track {
  String? file;
  String? label;

  Track({this.file, this.label});

  Track.fromJson(Map<String, dynamic> json) {
    file = (json['file'] ?? json['url'])?.toString().trim();
    label = (json['label'] ?? json['lang'] ?? json['language'])?.toString().trim();
  }

  Map<String, dynamic> toJson() => {'file': file, 'label': label};
}
