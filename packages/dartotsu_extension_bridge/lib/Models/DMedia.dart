import 'dart:convert';

import 'DEpisode.dart';

class DMedia {
  String? title;
  String? url;
  String? cover;
  String? description;
  String? author;
  String? artist;
  List<String>? genre;
  List<DEpisode>? episodes;
  String? memo;

  DMedia({
    this.title,
    this.url,
    this.cover,
    this.description,
    this.author,
    this.artist,
    this.genre,
    this.episodes,
    this.memo,
  });

  static String? _sanitizeCover(dynamic raw) {
    if (raw == null) return null;
    var s = raw.toString().trim();
    if (s.isEmpty) return null;
    if (s.startsWith('//')) {
      s = 'https:$s';
    }
    return s;
  }

  factory DMedia.fromJson(Map<String, dynamic> json) {
    final rawCover = json['cover'] ??
        json['thumbnail_url'] ??
        json['thumbnailUrl'] ??
        json['posterUrl'] ??
        json['poster'] ??
        json['thumbnail'] ??
        json['image'] ??
        json['imageUrl'] ??
        json['coverImage'];

    return DMedia(
      title: json['title'] ?? json['name'],
      url: json['url'],
      cover: _sanitizeCover(rawCover),
      description: json['description'],
      artist: json['artist'],
      author: json['author'],
      genre: json['genre'] is List
          ? List<String>.from(json['genre'])
          : const [],
      episodes: _parseEpisodes(json['episodes']),
      memo: json['memo']?.toString(),
    );
  }

  factory DMedia.fromCs(Map<String, dynamic> json) {
    final String? mediaTitle = (json['title'] ?? json['name'])?.toString();
    final parsedEpisodes = <DEpisode>[];
    if (json['episodes'] is List) {
      for (final e in (json['episodes'] as List)) {
        if (e == null) continue;
        try {
          final epJson = Map<String, dynamic>.from(e as Map);
          if (mediaTitle != null && mediaTitle.isNotEmpty) {
            final urlData =
                (epJson['dataUrl'] ?? epJson['url'] ?? epJson['data'])
                    ?.toString();
            if (urlData != null && urlData.trim().startsWith('{')) {
              try {
                final decoded = jsonDecode(urlData);
                if (decoded is Map<String, dynamic> &&
                    !decoded.containsKey('title')) {
                  decoded['title'] = mediaTitle;
                  final injected = jsonEncode(decoded);
                  epJson['url'] = injected;
                  if (epJson.containsKey('dataUrl')) {
                    epJson['dataUrl'] = injected;
                  }
                  if (epJson.containsKey('data')) {
                    epJson['data'] = injected;
                  }
                }
              } catch (_) {}
            }
          }
          parsedEpisodes.add(DEpisode.fromCs(epJson));
        } catch (_) {}
      }
    }

    var finalEpisodes = parsedEpisodes;
    if (finalEpisodes.length > 1) {
      final firstNum = double.tryParse(finalEpisodes.first.episodeNumber) ?? 0;
      final lastNum = double.tryParse(finalEpisodes.last.episodeNumber) ?? 0;
      if (firstNum > lastNum) {
        finalEpisodes = finalEpisodes.reversed.toList();
      }
    }

    final rawCover = json['cover'] ??
        json['thumbnail_url'] ??
        json['thumbnailUrl'] ??
        json['posterUrl'] ??
        json['poster'];

    return DMedia(
      title: mediaTitle,
      url: json['url']?.toString(),
      cover: _sanitizeCover(rawCover),
      description: json['description']?.toString(),
      artist: json['artist']?.toString(),
      author: json['author']?.toString(),
      genre: json['genre'] is List
          ? List<String>.from((json['genre'] as List).map((e) => e.toString()))
          : const [],
      episodes: finalEpisodes,
    );
  }

  static List<DEpisode> _parseEpisodes(dynamic value) {
    if (value is! List) return [];

    final episodes = <DEpisode>[];
    for (final e in value) {
      if (e == null) continue;
      try {
        episodes.add(DEpisode.fromJson(Map<String, dynamic>.from(e)));
      } catch (_) {
        // One malformed chapter entry should not take down the whole
        // media's episode list.
      }
    }
    return episodes;
  }

  factory DMedia.withUrl(String url) {
    return DMedia(
      title: '',
      url: url,
      cover: '',
      description: '',
      artist: '',
      author: '',
      genre: [],
      episodes: [],
    );
  }

  Map<String, dynamic> toJson() => {
    'title': title,
    'url': url,
    'cover': cover,
    'thumbnail_url': cover,
    'description': description,
    'author': author,
    'artist': artist,
    'genre': genre,
    'episodes': episodes?.map((e) => e.toJson()).toList(),
    'memo': memo,
  };
}
