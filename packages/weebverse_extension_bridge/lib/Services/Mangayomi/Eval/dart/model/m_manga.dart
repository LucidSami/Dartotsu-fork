import '../../../Util/string_extensions.dart';
import 'm_chapter.dart';

class MManga {
  String? name;

  String? link;

  String? imageUrl;

  String? description;

  String? author;

  String? artist;

  Status? status;

  List<String>? genre;

  List<MChapter>? chapters;

  MManga({
    this.author,
    this.artist,
    this.genre,
    this.imageUrl,
    this.link,
    this.name,
    this.status = Status.unknown,
    this.description,
    this.chapters,
  });

  factory MManga.fromJson(Map<String, dynamic> json) {
    final rawStatus = (json['status'] as num?)?.toInt() ??
        int.tryParse(json['status']?.toString() ?? '');
    return MManga(
      name: json['name']?.toString(),
      link: json['link']?.toString(),
      imageUrl: json['imageUrl']?.toString(),
      description: json['description']?.toString(),
      author: json['author']?.toString(),
      artist: json['artist']?.toString(),
      status: switch (rawStatus) {
        0 => Status.ongoing,
        1 => Status.completed,
        2 => Status.onHiatus,
        3 => Status.canceled,
        4 => Status.publishingFinished,
        _ => Status.unknown,
      },
      genre: (json['genre'] as List?)?.map((e) => e.toString()).toList() ?? [],
      chapters: json['chapters'] is List
          ? (json['chapters'] as List)
                .whereType<Map>()
                .map((e) => MChapter.fromJson(Map<String, dynamic>.from(e)))
                .toList()
          : json['episodes'] is List
          ? (json['episodes'] as List)
                .whereType<Map>()
                .map((e) => MChapter.fromJson(Map<String, dynamic>.from(e)))
                .toList()
          : [],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'link': link,
      'imageUrl': imageUrl,
      'description': description,
      'author': author,
      'artist': artist,
      'status': status.toString().substringAfter("."),
      'genre': genre,
      'chapters': chapters!.map((e) => e.toJson()).toList(),
    };
  }
}

enum Status {
  ongoing,
  completed,
  canceled,
  unknown,
  onHiatus,
  publishingFinished,
}
