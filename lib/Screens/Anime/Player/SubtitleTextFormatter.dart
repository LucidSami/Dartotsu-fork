import 'package:flutter/material.dart';

class ParsedSubtitleCues {
  final List<String> bottomLines;
  final List<String> topLines;

  const ParsedSubtitleCues({
    this.bottomLines = const [],
    this.topLines = const [],
  });
}

class SubtitleTextFormatter {
  SubtitleTextFormatter._();

  static final RegExp _topAlignTagRegex = RegExp(r'\{[^}]*\\an[789](?=[\\}])');
  static final RegExp _assDrawingSpanRegex = RegExp(
    r'\{[^}]*\\p[1-9]\d*[^}]*\}.*?(?:\{[^}]*\\p0[^}]*\}|$)',
    dotAll: true,
  );
  static final RegExp _assTagRegex = RegExp(r'\{[^}]*\}');
  static final RegExp _htmlTagRegex = RegExp(r'<[^>]*>');
  static final RegExp _escapedNewlineRegex = RegExp(r'\\[nN]');
  static final RegExp _escapedHardSpaceRegex = RegExp(r'\\h');
  static final RegExp _bareAssDrawingLineRegex = RegExp(
    r'^\s*m\s+-?\d+(?:\.\d+)?\s+-?\d+(?:\.\d+)?(?:\s+[nmlbspc](?:\s+-?\d+(?:\.\d+)?)*)+\s*$',
    caseSensitive: false,
  );

  static String _decodeHtmlEntities(String input) {
    if (!input.contains('&')) return input;
    return input
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&#160;', ' ')
        .replaceAll('&quot;', '"')
        .replaceAll('&#34;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&amp;', '&');
  }

  static List<String> _cleanEntry(String raw) {
    if (raw.trim().isEmpty) return const [];
    final cleaned = _decodeHtmlEntities(
      raw
          .replaceAll(_assDrawingSpanRegex, ' ')
          .replaceAll(_assTagRegex, '')
          .replaceAll(_htmlTagRegex, '')
          .replaceAll(_escapedNewlineRegex, '\n')
          .replaceAll(_escapedHardSpaceRegex, ' '),
    );

    final out = <String>[];
    for (final part in cleaned.split(RegExp(r'\r?\n'))) {
      final trimmed = part.trim();
      if (trimmed.isEmpty) continue;
      if (_bareAssDrawingLineRegex.hasMatch(trimmed)) continue;
      out.add(trimmed);
    }
    return out;
  }

  static ParsedSubtitleCues parseLines(
    Iterable<String> rawLines, {
    Iterable<String> rawTopLines = const [],
  }) {
    final bottomSet = <String>{};
    final topSet = <String>{};

    for (final raw in rawTopLines) {
      topSet.addAll(_cleanEntry(raw));
    }

    for (final raw in rawLines) {
      final isTopAligned = _topAlignTagRegex.hasMatch(raw);
      final target = isTopAligned ? topSet : bottomSet;
      target.addAll(_cleanEntry(raw));
    }

    if (topSet.isNotEmpty && bottomSet.isNotEmpty) {
      bottomSet.removeWhere(topSet.contains);
    }

    return ParsedSubtitleCues(
      bottomLines: List<String>.unmodifiable(bottomSet),
      topLines: List<String>.unmodifiable(topSet),
    );
  }
}

bool subtitleLinesEqual(List<String> a, List<String> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

class SubtitleOutlinedText extends StatelessWidget {
  final String text;
  final double fontSize;
  final FontWeight fontWeight;
  final String fontFamily;
  final Color textColor;
  final Color outlineColor;
  final double? maxWidth;

  const SubtitleOutlinedText({
    super.key,
    required this.text,
    required this.fontSize,
    required this.fontWeight,
    required this.fontFamily,
    required this.textColor,
    required this.outlineColor,
    this.maxWidth,
  });

  @override
  Widget build(BuildContext context) {
    final double strokeWidth = (fontSize * 0.14).clamp(2.2, 4.5);
    final outlineStyle = TextStyle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      fontFamily: fontFamily,
      height: 1.25,
      inherit: false,
      foreground: Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = outlineColor,
      shadows: [
        Shadow(
          offset: const Offset(0, 1.5),
          blurRadius: 3.0,
          color: Colors.black.withValues(alpha: 0.72),
        ),
      ],
    );

    final fillStyle = TextStyle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      fontFamily: fontFamily,
      height: 1.25,
      inherit: false,
      color: textColor,
    );

    final Widget stack = Stack(
      alignment: Alignment.center,
      children: [
        Text(text, textAlign: TextAlign.center, style: outlineStyle),
        Text(text, textAlign: TextAlign.center, style: fillStyle),
      ],
    );

    if (maxWidth != null) {
      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth!),
        child: stack,
      );
    }
    return stack;
  }
}
