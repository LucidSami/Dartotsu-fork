import 'package:dartotsu/Preferences/PrefManager.dart';
import 'package:dartotsu/Screens/Home/Widgets/LoadingWidget.dart';
import 'package:dartotsu/Screens/Home/Widgets/ServiceSwitcherBar.dart';
import 'package:dartotsu/Screens/Login/LoginScreen.dart';
import 'package:dartotsu/Services/MediaService.dart';
import 'package:dartotsu/Services/ServiceSwitcher.dart';
import 'package:dartotsu/Theme/ThemeProvider.dart';
import 'package:dartotsu/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

Widget _wrapWithApp(Widget child) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => ThemeNotifier()),
      ChangeNotifierProvider(create: (_) => MediaServiceProvider()),
    ],
    child: GetMaterialApp(
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  setUpAll(() {
    PrefManager.cache[PrefName.source.key] = 'AnilistService';
    if (MediaService.allServices.isEmpty) {
      MediaService.init();
    }
  });

  testWidgets('LoadingWidget renders tappable AL/MAL service switcher', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_wrapWithApp(const LoadingWidget()));
    await tester.pump();

    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    final svgFinder = find.descendant(
      of: find.byType(LoadingWidget),
      matching: find.byType(SvgPicture),
    );
    expect(svgFinder, findsOneWidget);

    await tester.tap(svgFinder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('AniList'), findsOneWidget);
    expect(find.text('MyAnimeList'), findsOneWidget);
  });

  testWidgets('LoginScreen renders ServiceSwitcherBar with AL/MAL switcher', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_wrapWithApp(const LoginScreen()));
    await tester.pumpAndSettle();

    expect(find.byType(ServiceSwitcherBar), findsOneWidget);
    final svgFinder = find.descendant(
      of: find.byType(ServiceSwitcherBar),
      matching: find.byType(SvgPicture),
    );
    expect(svgFinder, findsOneWidget);

    await tester.tap(svgFinder);
    await tester.pumpAndSettle();

    expect(find.text('AniList'), findsOneWidget);
    expect(find.text('MyAnimeList'), findsOneWidget);
  });
}
