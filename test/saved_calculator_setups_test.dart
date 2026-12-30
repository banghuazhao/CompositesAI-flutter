import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/tools/model/calculator_setup.dart';
import 'package:swiftcomp/presentation/tools/model/unit_system.dart';
import 'package:swiftcomp/presentation/tools/page/saved_calculator_setups_page.dart';
import 'package:swiftcomp/util/app_theme.dart';

const _key = 'Calculator_Saved_Setups';

CalculatorSetup _setup(String name, {bool plate = true}) =>
    CalculatorSetup.capture(
      name: name,
      calculator: plate
          ? CalculatorKind.laminatePlateProperties
          : CalculatorKind.laminaStressStrain,
      unitSystem: plate ? UnitSystem.us : UnitSystem.si,
      inputs: const {
        'e1': 18.275421234567,
        'layup': '[0/45/-45/90]s',
        'draft': ['1', '', '2.34'],
      },
    );

Future<S> _open(
  WidgetTester tester, {
  Locale locale = const Locale('en'),
  CalculatorKind? calculator,
  double scale = 1,
}) async {
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    locale: locale,
    supportedLocales: S.delegate.supportedLocales,
    localizationsDelegates: const [
      S.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    builder: (context, child) => MediaQuery(
      data:
          MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: SavedCalculatorSetupsPage(
      calculator: calculator,
      buildEditor: (setup) => Scaffold(body: Text('Opened ${setup.name}')),
    ),
  ));
  await tester.pumpAndSettle();
  return S.of(tester.element(find.byType(SavedCalculatorSetupsPage)));
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('queued edits preserve other records, original units, inputs and dates',
      () async {
    final original = _setup('Panel');
    final duplicateName = _setup('Panel', plate: false);
    final added = _setup('Newer');
    final damaged = jsonEncode({...original.toJson(), 'version': 9});
    SharedPreferences.setMockInitialValues({
      _key: [
        damaged,
        jsonEncode(original.toJson()),
        '{invalid',
        jsonEncode(duplicateName.toJson()),
      ],
    });
    await Future.wait([
      CalculatorSetupStore.rename(original.id, '  Panel A  '),
      CalculatorSetupStore.save(added),
      CalculatorSetupStore.delete(duplicateName.id),
    ]);

    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    expect(prefs.getStringList(_key), [
      jsonEncode(added.toJson()),
      damaged,
      jsonEncode({...original.toJson(), 'name': 'Panel A'}),
      '{invalid',
    ]);
    final result = await CalculatorSetupStore.read();
    expect(result.unreadable, 2);
    expect(result.setups.map((entry) => entry.name), ['Newer', 'Panel A']);
    await expectLater(
        CalculatorSetupStore.rename(original.id, '   '), throwsArgumentError);
    await expectLater(
        CalculatorSetupStore.delete(duplicateName.id), throwsStateError);
    await CalculatorSetupStore.delete(added.id);
    expect((await CalculatorSetupStore.read()).setups.single.name, 'Panel A');
  });

  test('an ambiguous record ID cannot change another setup', () async {
    final original = _setup('Panel');
    final records = [
      jsonEncode(original.toJson()),
      jsonEncode({...original.toJson(), 'name': 'Duplicate ID'}),
    ];
    SharedPreferences.setMockInitialValues({_key: records});
    await expectLater(
        CalculatorSetupStore.delete(original.id), throwsStateError);
    await expectLater(
        CalculatorSetupStore.rename(original.id, 'Changed'), throwsStateError);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList(_key), records);
  });

  for (final locale in [
    const Locale('en'),
    const Locale('zh'),
    const Locale('zh', 'HK')
  ]) {
    testWidgets('search combines name, calculator and units in $locale',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        _key: [
          jsonEncode(_setup('Panel A design').toJson()),
          jsonEncode(_setup('Panel B', plate: false).toJson()),
          '{invalid'
        ],
      });
      final strings = await _open(tester, locale: locale);
      final search = find.byType(TextField);
      await tester.enterText(
          search, '  pANel   ${strings.Laminate_plate_properties}  ');
      await tester.pumpAndSettle();
      expect(find.text('Panel A design'), findsOneWidget);
      expect(find.text('Panel B'), findsNothing);

      await tester.enterText(search, strings.Calculator_si_name);
      await tester.pumpAndSettle();
      expect(find.text('Panel A design'), findsNothing);
      expect(find.text('Panel B'), findsOneWidget);
      await _tap(tester, find.text('Panel B'));
      expect(find.text('Opened Panel B'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Panel A design'), findsNothing);

      await tester.enterText(search, 'KSI');
      await tester.pumpAndSettle();
      expect(find.text('Panel A design'), findsOneWidget);
      expect(find.text('Panel B'), findsNothing);

      await tester.enterText(search, 'unknown');
      await tester.pumpAndSettle();
      expect(find.text(strings.Calculator_no_setup_matches), findsOneWidget);
      expect(
          find.text(strings.Calculator_some_setups_unreadable), findsOneWidget);
      await _tap(tester, find.byTooltip(strings.Chat_clear_search));
      expect(find.text('Panel A design'), findsOneWidget);
      expect(find.text('Panel B'), findsOneWidget);
    });
  }

  testWidgets('rename validates, delete needs confirmation and respects filter',
      (tester) async {
    final outside = _setup('Panel', plate: false);
    final inside = _setup('Panel');
    SharedPreferences.setMockInitialValues({
      _key: [jsonEncode(outside.toJson()), jsonEncode(inside.toJson())],
    });
    final strings = await _open(tester, calculator: inside.calculator);
    expect(find.text('Panel'), findsOneWidget);
    await _tap(tester, find.byTooltip('${strings.Chat_more_actions} · Panel'));
    await _tap(tester, find.text(strings.Chat_rename));
    final field = find.byType(TextFormField);
    expect(find.descendant(of: field, matching: find.text('Panel')),
        findsOneWidget);
    await tester.enterText(field, ' ');
    await _tap(tester, find.text(strings.Chat_save));
    expect(find.text(strings.Calculator_setup_name_required), findsOneWidget);
    await tester.enterText(field, '  Deck  ');
    await _tap(tester, find.text(strings.Chat_save));
    expect(find.text('Deck'), findsOneWidget);

    for (final confirm in [false, true]) {
      await _tap(tester, find.byTooltip('${strings.Chat_more_actions} · Deck'));
      await _tap(tester, find.text(strings.Chat_delete));
      expect(find.text(strings.Calculator_delete_setup_message('Deck')),
          findsOneWidget);
      await _tap(tester,
          find.text(confirm ? strings.Chat_delete : strings.Chat_cancel));
      expect(find.text('Deck'), confirm ? findsNothing : findsOneWidget);
    }
    expect(find.text(strings.Calculator_no_saved_setups), findsOneWidget);
    expect((await CalculatorSetupStore.read()).setups.single.id, outside.id);
  });

  testWidgets('narrow layouts allow searching and managing with large text',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 620);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      _key: [jsonEncode(_setup('Panel').toJson())],
    });
    final strings = await _open(tester, scale: 2);
    await tester.enterText(find.byType(TextField), 'us');
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('${strings.Chat_more_actions} · Panel'));
    await _tap(tester, find.text(strings.Chat_delete));
    await _tap(tester, find.text(strings.Chat_cancel));
    expect(tester.takeException(), isNull);
  });
}
