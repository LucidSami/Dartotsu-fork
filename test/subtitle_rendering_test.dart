import 'package:weebverse/Screens/Anime/Player/SubtitleTextFormatter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

void main() {
  group('SubtitleTextFormatter.parseLines', () {
    test('strips ASS tags, converts newlines/hard spaces, decodes HTML', () {
      final parsed = SubtitleTextFormatter.parseLines([
        r'{\fad(150,150)\pos(320,400)}<i>&quot;Wait\h&amp;\hsee&quot;</i>\NLet&#39;s go!',
        '<b>&lt;Next&gt;</b>',
      ]);

      expect(parsed.topLines, isEmpty);
      expect(parsed.bottomLines, [
        '"Wait & see"',
        "Let's go!",
        '<Next>',
      ]);
    });

    test('removes ASS vector drawing spans and bare vector path lines cleanly', () {
      final parsed = SubtitleTextFormatter.parseLines([
        r'{\p1}m 0 0 l 100 0 100 100 0 100{\p0}Actual dialogue',
        'm 0 0 l 120 0 120 40 0 40 c',
        'm -12.5 40 b 10 20 30 40 50 60',
        'My friend m 0 0 makes ramen',
      ]);

      expect(parsed.bottomLines, [
        'Actual dialogue',
        'My friend m 0 0 makes ramen',
      ]);
    });

    test('deduplicates stacked ASS sign/border layers while preserving order', () {
      final parsed = SubtitleTextFormatter.parseLines([
        r'{\bord4\shad0}Episode 1',
        r'{\bord2\3c&HFFFFFF&}Episode 1',
        r'{\1c&H000000&}Episode 1',
        'The Beginning',
        'Episode 1',
      ]);

      expect(parsed.bottomLines, ['Episode 1', 'The Beginning']);
    });

    test('routes an7/an8/an9 and rawTopLines to topLines without duplicating bottom', () {
      final parsed = SubtitleTextFormatter.parseLines(
        [
          r'{\an8}Chapter Title',
          r'{\pos(10,10)\an9}TL Note: Honorifics',
          'Bottom dialogue',
          'Chapter Title',
        ],
        rawTopLines: const ['Top Cue Sign'],
      );

      expect(parsed.topLines, [
        'Top Cue Sign',
        'Chapter Title',
        'TL Note: Honorifics',
      ]);
      expect(parsed.bottomLines, ['Bottom dialogue']);
    });

    test('handles media_kit empty dual-slot arrays safely', () {
      final emptyParsed = SubtitleTextFormatter.parseLines(['', '']);
      expect(emptyParsed.bottomLines, isEmpty);
      expect(emptyParsed.topLines, isEmpty);

      final singleSlotParsed = SubtitleTextFormatter.parseLines(['', 'Hello there']);
      expect(singleSlotParsed.bottomLines, ['Hello there']);
    });

    test('subtitleLinesEqual accurately suppresses identical cue emissions', () {
      expect(subtitleLinesEqual(['A', 'B'], ['A', 'B']), isTrue);
      expect(subtitleLinesEqual(['A', 'B'], ['A']), isFalse);
      expect(subtitleLinesEqual(['A', 'B'], ['B', 'A']), isFalse);
    });
  });

  group('SubtitleOutlinedText & Overlay Stability', () {
    testWidgets('SubtitleOutlinedText renders fill and stroke layers safely', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SubtitleOutlinedText(
                text: 'Test subtitle line',
                fontSize: 18,
                fontWeight: FontWeight.w600,
                fontFamily: 'Poppins',
                textColor: Colors.white,
                outlineColor: Colors.black,
                maxWidth: 320,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Test subtitle line'), findsNWidgets(2));
    });

    testWidgets(
      'permanent Positioned.fill overlay avoids AnimatedPositioned/AnimatedContainer churn',
      (tester) async {
        final bottom = <String>[].obs;
        final top = <String>[].obs;
        final showControls = false.obs;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Stack(
                children: [
                  Positioned.fill(
                    key: const ValueKey('subtitle_overlay_layer'),
                    child: IgnorePointer(
                      ignoring: true,
                      child: Stack(
                        children: [
                          Obx(
                            () => AnimatedPadding(
                              duration: const Duration(milliseconds: 180),
                              padding: EdgeInsets.only(
                                left: 24,
                                right: 24,
                                bottom: showControls.value ? 100 : 24,
                              ),
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: Obx(() {
                                  final lines = bottom.toList();
                                  if (lines.isEmpty) {
                                    return const SizedBox.shrink();
                                  }
                                  return SubtitleOutlinedText(
                                    text: lines.join('\n'),
                                    fontSize: 16,
                                    fontWeight: FontWeight.w500,
                                    fontFamily: 'Poppins',
                                    textColor: Colors.white,
                                    outlineColor: Colors.black,
                                  );
                                }),
                              ),
                            ),
                          ),
                          Obx(
                            () => AnimatedPadding(
                              duration: const Duration(milliseconds: 180),
                              padding: EdgeInsets.only(
                                left: 24,
                                right: 24,
                                top: showControls.value ? 64 : 18,
                              ),
                              child: Align(
                                alignment: Alignment.topCenter,
                                child: Obx(() {
                                  final lines = top.toList();
                                  if (lines.isEmpty) {
                                    return const SizedBox.shrink();
                                  }
                                  return SubtitleOutlinedText(
                                    text: lines.join('\n'),
                                    fontSize: 16,
                                    fontWeight: FontWeight.w500,
                                    fontFamily: 'Poppins',
                                    textColor: Colors.white,
                                    outlineColor: Colors.black,
                                  );
                                }),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

        final overlayElement =
            tester.element(find.byKey(const ValueKey('subtitle_overlay_layer')));
        expect(find.byType(AnimatedPositioned), findsNothing);
        expect(find.byType(AnimatedContainer), findsNothing);
        expect(find.byType(SubtitleOutlinedText), findsNothing);

        bottom.value = ['Line 1'];
        top.value = ['Top Sign'];
        await tester.pump();

        expect(find.text('Line 1'), findsNWidgets(2));
        expect(find.text('Top Sign'), findsNWidgets(2));
        expect(
          tester.element(find.byKey(const ValueKey('subtitle_overlay_layer'))),
          same(overlayElement),
        );

        bottom.clear();
        top.clear();
        await tester.pump();
        expect(find.byType(SubtitleOutlinedText), findsNothing);
        expect(
          tester.element(find.byKey(const ValueKey('subtitle_overlay_layer'))),
          same(overlayElement),
        );
      },
    );
  });
}
