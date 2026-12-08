class MChapter {
  String? name;

  String? url;

  String? dateUpload;

  String? scanlator;

  bool? isFiller;

  String? thumbnailUrl;

  String? description;

  /// video size
  String? downloadSize;

  /// video duration
  String? duration;

  MChapter({
    this.name,
    this.url,
    this.dateUpload,
    this.scanlator,
    this.isFiller = false,
    this.thumbnailUrl,
    this.description,
    this.downloadSize,
    this.duration,
  });
  factory MChapter.fromJson(Map<String, dynamic> json) {
    return MChapter(
      name: json['name']?.toString(),
      url: json['url']?.toString(),
      dateUpload: json['dateUpload']?.toString(),
      scanlator: json['scanlator']?.toString(),
      isFiller: json['isFiller'] == true,
      thumbnailUrl: json['thumbnailUrl']?.toString(),
      description: json['description']?.toString(),
      downloadSize: json['downloadSize']?.toString(),
      duration: json['duration']?.toString(),
    );
  }
  Map<String, dynamic> toJson() => {
    'name': name,
    'url': url,
    'dateUpload': dateUpload,
    'scanlator': scanlator,
    'isFiller': isFiller,
    'thumbnailUrl': thumbnailUrl,
    'description': description,
    'downloadSize': downloadSize,
    'duration': duration,
  };
}
