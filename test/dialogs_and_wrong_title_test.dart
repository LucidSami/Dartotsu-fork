import 'package:dartotsu/DataClass/Anime.dart';
import 'package:dartotsu/DataClass/Media.dart';
import 'package:dartotsu/Screens/Detail/Tabs/Watch/Widgets/WrongTitle.dart';
import 'package:dartotsu/Theme/ThemeProvider.dart';
import 'package:dartotsu/Widgets/AlertDialogBuilder.dart';
import 'package:dartotsu/Widgets/CustomBottomDialog.dart';
import 'package:dartotsu_extension_bridge/dartotsu_extension_bridge.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakeThemeNotifier extends ChangeNotifier implements ThemeNotifier {
  @override
  bool get isDarkMode => true;

  @override
  bool get isOled => false;

  @override
  String get theme => 'purple';

  @override
  bool get useMaterialYou => false;

  @override
  bool get useCustomColor => false;

  @override
  int get customColor => 4280391411;

  @override
  bool get useGlassMode => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSource extends Source implements SourceMethods {
  final Future<Pages> Function(String query, int page) onSearch;

  _FakeSource(String sourceName, this.onSearch)
    : super(
        id: sourceName.toLowerCase(),
        name: sourceName,
        baseUrl: 'https://anizone.to',
        lang: 'en',
        itemType: ItemType.anime,
      );

  @override
  Source get source => this;

  @override
  Future<Pages> search(String query, int page, List filters) =>
      onSearch(query, page);

  @override
  Future<DMedia> getDetail(DMedia media) => throw UnimplementedError();

  @override
  Future<Pages> getLatestUpdates(int page) => throw UnimplementedError();

  @override
  Future<String?> getNovelContent(DEpisode episode) =>
      throw UnimplementedError();

  @override
  Future<List<PageUrl>> getPageList(DEpisode episode) =>
      throw UnimplementedError();

  @override
  Future<Pages> getPopular(int page) => throw UnimplementedError();

  @override
  Future<List<SourcePreference>> getPreference() async => const [];

  @override
  Future<List<Video>> getVideoList(DEpisode episode) async => const [];

  @override
  Future<bool> setPreference(SourcePreference pref, value) async => false;

  @override
  void cancelRequest(String token) {}

  @override
  Future<List<dynamic>> getFilterList() async => const [];

  @override
  Stream<List<Video>> getVideoListStream(DEpisode episode) =>
      const Stream.empty();
}

Widget _wrapApp(Widget home) {
  return ChangeNotifierProvider<ThemeNotifier>.value(
    value: _FakeThemeNotifier(),
    child: MaterialApp(home: Scaffold(body: home)),
  );
}

void main() {
  testWidgets(
    'AlertDialogBuilder stays visible above keyboard without double bottom inset',
    (WidgetTester tester) async {
      const keyboardHeight = 340.0;
      const screenSize = Size(400, 800);
      tester.view.physicalSize = screenSize;
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewInsets = const FakeViewPadding(bottom: keyboardHeight);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.view.resetViewInsets();
      });

      var positiveClicked = false;

      await tester.pumpWidget(
        _wrapApp(
          Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () {
                  AlertDialogBuilder(context)
                    ..setTitle('Add Anime Repository')
                    ..setCustomView(const TextField())
                    ..setPositiveButton('OK', () {
                      positiveClicked = true;
                    })
                    ..setNegativeButton('Cancel', null)
                    ..show();
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      final titleRect = tester.getRect(find.text('Add Anime Repository'));
      final inputRect = tester.getRect(find.byType(TextField));
      final okRect = tester.getRect(find.text('OK'));
      // Title, input, and action button must remain strictly within the visible
      // viewport above the 340px keyboard (no double-inset push off top!).
      expect(titleRect.top, greaterThanOrEqualTo(0.0));
      expect(inputRect.top, greaterThanOrEqualTo(0.0));
      expect(okRect.bottom, lessThanOrEqualTo(screenSize.height - keyboardHeight));

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(positiveClicked, isTrue);
    },
  );

  testWidgets(
    'WrongTitleDialog cleans stack traces, retries on tap, and has clickable search/clear',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.view.resetViewInsets();
      });

      var attempts = 0;
      final queries = <String>[];
      final source = _FakeSource('AniZone', (query, page) async {
        attempts++;
        queries.add(query);
        if (attempts == 1) {
          throw PlatformException(
            code: 'BRIDGE_ERROR',
            message: 'Livewire error: {"message": "CSRF token mismatch."}',
            details:
                'Method: CloudStream.search\njava.lang.reflect.InvocationTargetException\nat com.ycngmn.AnizoneProvider.liveWireBuilder(AnizoneProvider.kt:121)',
          );
        }
        return Pages(
          list: [
            DMedia(
              title: 'Frieren Beyond Journey End',
              url: 'https://anizone.to/anime/frieren',
            ),
          ],
          hasNextPage: false,
        );
      });

      final media = Media(
        id: 182255,
        name: "Frieren: Beyond Journey's End (2026)",
        nameRomaji: 'Sousou no Frieren',
        userPreferredName: "Frieren: Beyond Journey's End (2026)",
        anime: Anime(),
      );

      await tester.pumpWidget(
        _wrapApp(
          Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () {
                  showCustomBottomDialog(
                    context,
                    WrongTitleDialog(source: source, mediaData: media),
                  );
                },
                child: const Text('WrongTitle'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('WrongTitle'));
      await tester.pumpAndSettle();

      expect(attempts, 1);
      expect(find.text('Failed to load results'), findsOneWidget);
      expect(find.textContaining('CSRF token mismatch'), findsOneWidget);
      expect(find.textContaining('InvocationTargetException'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(attempts, 2);
      expect(find.text('Failed to load results'), findsNothing);

      // Clear icon empties text field cleanly.
      await tester.tap(find.byIcon(Icons.clear_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Enter a title to search'), findsOneWidget);

      // Suggestion chip triggers search immediately.
      await tester.tap(find.widgetWithText(ActionChip, 'Sousou no Frieren'));
      await tester.pumpAndSettle();
      expect(queries.last, 'Sousou no Frieren');
    },
  );

  test('WrongTitleDialog.formatErrorMessage extracts concise error summary', () {
    final err = PlatformException(
      code: 'BRIDGE_ERROR',
      message: 'Livewire error: {"message": "CSRF token mismatch."}',
    );
    expect(
      WrongTitleDialog.formatErrorMessage(err),
      'Livewire error: {"message": "CSRF token mismatch."}',
    );

    final rawStringErr =
        'PlatformException(BRIDGE_ERROR, Livewire error: {"message": "CSRF token mismatch."}, Method: CloudStream.search\njava.lang.reflect.InvocationTargetException\nat Foo.bar(Foo.kt:1), null)';
    final formatted = WrongTitleDialog.formatErrorMessage(rawStringErr);
    expect(formatted, contains('CSRF token mismatch'));
    expect(formatted, isNot(contains('InvocationTargetException')));
  });
}
