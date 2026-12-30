import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/tools/model/unit_system.dart';
import 'package:swiftcomp/presentation/tools/page/laminate_failure_page.dart';
import 'package:swiftcomp/presentation/tools/page/laminate_plate_properties_page.dart';
import 'package:swiftcomp/presentation/tools/page/saved_laminate_failure_runs_page.dart';
import 'package:swiftcomp/presentation/tools/page/tool_page.dart';
import 'package:swiftcomp/util/NumberPrecisionHelper.dart';
import 'package:swiftcomp/util/app_theme.dart';
import 'package:swiftcomp/util/others.dart';

final _search = find.byKey(const Key('tool-search'));
final _details = find.byIcon(Icons.info_outline_rounded);

Future<S> _open(
  WidgetTester tester, {
  Locale locale = const Locale('en'),
  Size size = const Size(390, 844),
  double scale = 1,
  bool dark = false,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => UnitSettings()),
      ChangeNotifierProvider(create: (_) => NumberPrecisionHelper()),
    ],
    child: MaterialApp(
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      locale: locale,
      supportedLocales: S.delegate.supportedLocales,
      localizationsDelegates: const [
        S.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: const ToolPage(),
    ),
  ));
  await tester.pumpAndSettle();
  return S.of(tester.element(_search));
}

Future<void> _query(WidgetTester tester, String text) async {
  await tester.enterText(_search, text);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPreferencesHelper.init();
  });

  for (final locale in const [Locale('en'), Locale('zh'), Locale('zh', 'HK')]) {
    testWidgets('matches engineering terms across languages in $locale',
        (tester) async {
      final strings = await _open(tester, locale: locale);
      for (final entry in {
        '  aBd   刚度  ': strings.Laminate_plate_properties,
        'ABD矩阵': strings.Laminate_plate_properties,
        '3D剛度': strings.Laminate_3D_properties,
        'Tsai–Wu 失效': strings.Calculator_laminate_failure,
        'Tsai Wu': strings.Calculator_laminate_failure,
        '纖維 Voigt': strings.UDFRC_Properties,
        '单层板 模量': strings.Lamina_engineering_constants,
      }.entries) {
        await _query(tester, entry.key);
        expect(_details, findsOneWidget, reason: entry.key);
        expect(find.text(entry.value), findsOneWidget);
      }
      await _query(tester, 'Voigt ABD');
      expect(_details, findsNothing);
      expect(find.text(strings.Calculator_no_tool_matches), findsOneWidget);
      await tester.tap(find.text(strings.Chat_clear_search));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(_search).controller!.text, isEmpty);
      expect(_details, findsNWidgets(7));
    });
  }

  testWidgets(
      'submitting opens only a unique match and retains the query on return',
      (tester) async {
    final strings = await _open(tester);
    await _query(tester, 'stiffness');
    expect(_details, findsNWidgets(2));
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(_search, findsOneWidget);
    await _query(tester, 'ABD');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.byType(LaminatePlatePropertiesPage), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(_search).controller!.text, 'ABD');
    expect(
        find.text(strings.Calculator_summary_laminate_plate), findsOneWidget);
    await tester.tap(find.byTooltip(strings.Chat_clear_search));
    await tester.pumpAndSettle();
    expect(_details, findsNWidgets(7));
  });

  testWidgets('calculator details open the matching form directly',
      (tester) async {
    final strings = await _open(tester, locale: const Locale('zh'));
    await _query(tester, 'Hashin');
    await tester.tap(find.byTooltip(
        '${strings.Description} · ${strings.Calculator_laminate_failure}'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text(strings.Calculator_open_tool));
    await tester.pumpAndSettle();
    expect(find.byType(LaminateFailurePage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(_details, findsOneWidget);
  });

  testWidgets(
      'failure runs are reachable on a narrow dark display with large text',
      (tester) async {
    final strings = await _open(tester,
        locale: const Locale('zh', 'HK'),
        size: const Size(320, 640),
        scale: 2,
        dark: true);
    expect(_details, findsNWidgets(7));
    final runs = find.text(strings.Calculator_failure_history);
    await tester.ensureVisible(runs);
    await tester.pumpAndSettle();
    await tester.tap(runs);
    await tester.pumpAndSettle();
    expect(find.byType(SavedLaminateFailureRunsPage), findsOneWidget);
    expect(find.text(strings.Calculator_no_saved_failure_runs), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide columns reflow and keyboard shortcuts select the query',
      (tester) async {
    final strings = await _open(tester, size: const Size(1200, 800));
    final lamina = find.text(strings.Calculator_group_lamina);
    final laminate = find.text(strings.Calculator_group_laminate);
    expect(tester.getTopLeft(lamina).dy, tester.getTopLeft(laminate).dy);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(laminate).dy,
        greaterThan(tester.getTopLeft(lamina).dy));
    await _query(tester, 'lamina');
    expect(_details, findsNWidgets(2));
    await _query(tester, 'ABD');
    for (final modifier in [
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.metaLeft
    ]) {
      final field = tester.widget<TextField>(_search);
      if (modifier == LogicalKeyboardKey.controlLeft) {
        field.focusNode!.unfocus();
      } else {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      }
      await tester.pumpAndSettle();
      expect(field.focusNode!.hasFocus, isFalse);
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(modifier);
      await tester.pumpAndSettle();
      expect(field.focusNode!.hasFocus, isTrue);
      expect(field.controller!.selection,
          const TextSelection(baseOffset: 0, extentOffset: 3));
    }
    expect(tester.takeException(), isNull);
  });
}
