enum SubDubType { sub, dub, none }

/// Port of Dantotsu's `MediaNameAdapter.kt` with title normalization helpers
/// for accurate anime/manga/novel matching across Aniyomi, CloudStream,
/// Mangayomi, and LNReader sources.
class MediaNameAdapter {
  static final RegExp _subDubRegex = RegExp(
    r'^(soft)?[\s-]*(sub|dub|mixed)(bed|s)?\s*$',
    caseSensitive: false,
  );
  static final RegExp _seasonRegex = RegExp(
    r'(?:season|s)[\s:.\-]*(\d+)[\s:.\-]*',
    caseSensitive: false,
  );
  static final RegExp _tagRegex = RegExp(
    r'^\[[^\]]+\]|\[[^\]]+\]\s*$|^\([^\)]+\)|\([^\)]+\)\s*$',
  );
  static final RegExp _unwantedTagsRegex = RegExp(
    r'\b(?:sub|subbed|dub|dubbed|raw|softsub|hardsub|multi|dual|audio|v\d+|ver\d+|version\d+|season\s*\d+|s\d+|\d+p|hi10|hevc|x264|x265|aac)\b',
    caseSensitive: false,
  );
  static final RegExp _basicEpRegex = RegExp(
    r'(?<=\be\.|\be\s|episode|\bep)[\s:.\-]*([0-9]+(?:\.[0-9]+)?)',
    caseSensitive: false,
  );
  static final RegExp _numberRegex = RegExp(r'\b([0-9]+(?:\.[0-9]+)?)\b');

  static SubDubType getSubDub(String text) {
    final m = _subDubRegex.firstMatch(text);
    if (m == null) return SubDubType.none;
    switch (m.group(2)?.toLowerCase()) {
      case 'sub':
        return SubDubType.sub;
      case 'dub':
        return SubDubType.dub;
      default:
        return SubDubType.none;
    }
  }

  static String? setSubDub(String text, SubDubType target) {
    final m = _subDubRegex.firstMatch(text);
    if (m == null) return null;

    final soft = m.group(1);
    final subdub = m.group(2);
    final bed = m.group(3) ?? '';

    final toggled = switch (target) {
      SubDubType.sub => 'sub',
      SubDubType.dub => 'dub',
      SubDubType.none => '',
    };

    var toggledCased = toggled;
    if (toggled.isNotEmpty &&
        ((subdub != null &&
                subdub.isNotEmpty &&
                subdub[0].toUpperCase() == subdub[0]) ||
            (soft != null &&
                soft.isNotEmpty &&
                soft[0].toUpperCase() == soft[0]))) {
      toggledCased = toggled[0].toUpperCase() + toggled.substring(1);
    }

    return text.replaceRange(m.start, m.end, '$toggledCased$bed');
  }

  static int? findSeasonNumber(String text) {
    final m = _seasonRegex.firstMatch(text);
    if (m != null) {
      return int.tryParse(m.group(1) ?? '');
    }
    final ordinal = RegExp(
      r'\b(\d+)(?:st|nd|rd|th)\s+season\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (ordinal != null) {
      return int.tryParse(ordinal.group(1) ?? '');
    }
    return int.tryParse(text.trim());
  }

  static double? findEpisodeNumber(String text) {
    if (text.trim().isEmpty) return null;
    final direct = double.tryParse(text.trim());
    if (direct != null) return direct;

    final basic = _basicEpRegex.firstMatch(text);
    if (basic != null) {
      final parsed = double.tryParse(basic.group(1) ?? '');
      if (parsed != null) return parsed;
    }

    var clean = text;
    while (_tagRegex.hasMatch(clean)) {
      clean = clean.replaceAll(_tagRegex, '').trim();
    }
    clean = clean.replaceAll(_unwantedTagsRegex, ' ');

    final matches = _numberRegex
        .allMatches(clean)
        .map((m) => double.tryParse(m.group(1) ?? ''))
        .whereType<double>()
        .where((n) => n < 2000 || n > 2099)
        .toList();

    return matches.isNotEmpty ? matches.last : null;
  }

  /// Strips bracketed tags, format markers (`(TV)`, `(Dub)`), punctuation,
  /// and collapses whitespace for resilient extension search comparisons.
  static String normalizeTitle(String title) {
    var clean = title.trim();
    if (clean.isEmpty) return '';
    clean = clean.replaceAll(RegExp(r'\[[^\]]*\]'), ' ');
    clean = clean.replaceAll(RegExp(r'\([^\)]*\)'), ' ');
    clean = clean.replaceAll(
      RegExp(
        r'\b(?:sub|dub|subbed|dubbed|uncensored|tv|ona|ova|special)\b',
        caseSensitive: false,
      ),
      ' ',
    );
    clean = clean.replaceAll(RegExp(r'[^\w\s]'), ' ');
    return clean.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();
  }

  /// Removes trailing subtitles after `:` or ` - ` when a primary search term
  /// is too specific for an extension's search engine.
  static String stripSubtitle(String title) {
    final normalized = title
        .replaceAll(RegExp(r'\[[^\]]*\]'), ' ')
        .replaceAll(RegExp(r'\([^\)]*\)'), ' ')
        .trim();
    final colonIdx = normalized.indexOf(':');
    if (colonIdx > 3) {
      return normalized.substring(0, colonIdx).trim();
    }
    final dashIdx = normalized.indexOf(' - ');
    if (dashIdx > 3) {
      return normalized.substring(0, dashIdx).trim();
    }
    return normalized;
  }

  /// Computes a [0..100] match score between [candidate] and [query], accounting
  /// for normalized titles and season-number alignment.
  static int scoreMatch(
    String? candidate,
    String query,
    int Function(String a, String b) fuzzyRatio,
  ) {
    if (candidate == null || candidate.trim().isEmpty || query.trim().isEmpty) {
      return 0;
    }
    final rawCand = candidate.trim().toLowerCase();
    final rawQuery = query.trim().toLowerCase();
    var score = fuzzyRatio(rawCand, rawQuery);

    final normCand = normalizeTitle(candidate);
    final normQuery = normalizeTitle(query);
    if (normCand.isNotEmpty && normQuery.isNotEmpty) {
      if (normCand == normQuery) {
        score = 100;
      } else {
        final normScore = fuzzyRatio(normCand, normQuery);
        if (normScore > score) score = normScore;
      }
    }

    final querySeason = findSeasonNumber(query);
    final candSeason = findSeasonNumber(candidate);
    if (querySeason != null && candSeason != null && querySeason != candSeason) {
      score = (score - 25).clamp(0, 100);
    }
    return score;
  }
}
