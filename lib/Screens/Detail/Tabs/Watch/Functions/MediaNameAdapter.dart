import 'package:fuzzywuzzy/fuzzywuzzy.dart' as fw;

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

  static final RegExp _romanSeasonRegex = RegExp(
    r'\s+(II|III|IV|V|VI|VII|VIII)(?:\s*(?:\(|\[|$))',
  );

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
    final roman = _romanSeasonRegex.firstMatch(text);
    if (roman != null) {
      switch (roman.group(1)) {
        case 'II':
          return 2;
        case 'III':
          return 3;
        case 'IV':
          return 4;
        case 'V':
          return 5;
        case 'VI':
          return 6;
        case 'VII':
          return 7;
        case 'VIII':
          return 8;
      }
    }
    return int.tryParse(text.trim());
  }

  /// Strips bracketed tags and punctuation while preserving readable words/numbers
  /// for fallback queries against strict site search engines.
  static String heavyNormalizeQuery(String title) {
    var clean = title.trim();
    if (clean.isEmpty) return '';
    clean = clean.replaceAll(RegExp(r'\[[^\]]*\]'), ' ');
    clean = clean.replaceAll(RegExp(r'\([^\)]*\)'), ' ');
    clean = clean.replaceAll(RegExp(r'\bseason\s*', caseSensitive: false), '');
    clean = clean.replaceAll(RegExp(r'[:;\-!?\x27",./\\×☆~]+'), ' ');
    return clean.replaceAll(RegExp(r'\s+'), ' ').trim();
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

  static int _hybridSimilarity(
    String a,
    String b,
    int Function(String x, String y) ratioFn,
  ) {
    if (a.isEmpty || b.isEmpty) return 0;
    if (a == b) return 100;
    final r = ratioFn(a, b);
    final ts = fw.tokenSortRatio(a, b);
    final bestDirect = r > ts ? r : ts;
    final tset = fw.tokenSetRatio(a, b);
    final pr = fw.partialRatio(a, b);
    final blended = ((tset * 0.40) + (pr * 0.25) + (bestDirect * 0.35)).round();
    var sim = bestDirect > blended ? bestDirect : blended;

    // Guard against short-prefix inflation (e.g. "One Piece" matching
    // "One Piece: Episode of East Blue" at 100).
    final maxLen = a.length > b.length ? a.length : b.length;
    final minLen = a.length < b.length ? a.length : b.length;
    final lenRatio = maxLen > 0 ? minLen / maxLen : 1.0;
    if (lenRatio < 0.65 && bestDirect < 80) {
      sim = ((bestDirect * 0.65) + (tset * 0.35)).round();
    }
    return sim.clamp(0, 100);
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
    var score = _hybridSimilarity(rawCand, rawQuery, fuzzyRatio);

    final normCand = normalizeTitle(candidate);
    final normQuery = normalizeTitle(query);
    if (normCand.isNotEmpty && normQuery.isNotEmpty) {
      if (normCand == normQuery) {
        score = 100;
      } else {
        final normScore = _hybridSimilarity(normCand, normQuery, fuzzyRatio);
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

  static final RegExp _partCourRegex = RegExp(
    r'\b(?:part|cour)\s*(\d+)\b|\b(\d+)(?:st|nd|rd|th)\s+cour\b',
    caseSensitive: false,
  );
  static final RegExp _specialFormatRegex = RegExp(
    r'\b(?:movie|film|ova|oad|specials?|recap|summary|mini|chibi)\b',
    caseSensitive: false,
  );

  static int? findPartNumber(String text) {
    final m = _partCourRegex.firstMatch(text);
    if (m == null) return null;
    return int.tryParse(m.group(1) ?? m.group(2) ?? '');
  }

  /// Evaluates [candidateTitle] against all non-empty [targetTitles] in `[0.0, 1.0]`,
  /// taking the best hybrid fuzzy match and applying season, part/cour, and format
  /// mismatch penalties.
  static double scoreAgainstTitles(
    String? candidateTitle,
    Iterable<String> targetTitles, [
    int Function(String a, String b)? fuzzyRatio,
    String? mediaFormat,
  ]) {
    if (candidateTitle == null || candidateTitle.trim().isEmpty) {
      return 0.0;
    }
    final ratioFn = fuzzyRatio ?? fw.ratio;
    final candSeason = findSeasonNumber(candidateTitle);
    final candPart = findPartNumber(candidateTitle);
    final candHasSpecialFormat = _specialFormatRegex.hasMatch(candidateTitle);
    final formatHasSpecial =
        mediaFormat != null && _specialFormatRegex.hasMatch(mediaFormat);
    var best = 0.0;

    for (final rawTarget in targetTitles) {
      final target = rawTarget.trim();
      if (target.isEmpty) continue;

      final rawCand = candidateTitle.trim().toLowerCase();
      final lowerTarget = target.toLowerCase();
      var base = _hybridSimilarity(rawCand, lowerTarget, ratioFn);
      final normCand = normalizeTitle(candidateTitle);
      final normTarget = normalizeTitle(target);
      if (normCand.isNotEmpty && normTarget.isNotEmpty) {
        if (normCand == normTarget) {
          base = 100;
        } else {
          final normScore = _hybridSimilarity(normCand, normTarget, ratioFn);
          if (normScore > base) base = normScore;
        }
      }

      var score = base / 100.0;
      final targetSeason = findSeasonNumber(target);

      if (targetSeason != null && candSeason != null) {
        if (targetSeason != candSeason) {
          score -= 0.45;
        }
      } else if (targetSeason != null && targetSeason > 1 && candSeason == null) {
        score -= 0.25;
      } else if ((targetSeason == null || targetSeason == 1) &&
          candSeason != null &&
          candSeason > 1) {
        score -= 0.25;
      }

      final targetPart = findPartNumber(target);
      if (targetPart != null && candPart != null && targetPart != candPart) {
        score -= 0.20;
      } else if (targetPart != null && targetPart > 1 && candPart == null) {
        score -= 0.20;
      } else if ((targetPart == null || targetPart == 1) &&
          candPart != null &&
          candPart > 1) {
        score -= 0.20;
      }

      final targetHasSpecial = _specialFormatRegex.hasMatch(target);
      if (candHasSpecialFormat && !targetHasSpecial && !formatHasSpecial) {
        score -= 0.22;
      }

      score = score.clamp(0.0, 1.0);
      if (score > best) {
        best = score;
      }
    }

    return best;
  }
}
