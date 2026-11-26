import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/tools/model/calculator_setup.dart';
import 'package:swiftcomp/presentation/tools/model/unit_system.dart';
import 'package:swiftcomp/presentation/tools/page/saved_calculator_setups_page.dart';
import 'package:swiftcomp/presentation/tools/widget/calculator_form.dart';
import 'package:swiftcomp/util/others.dart';

const _storageKey = 'Calculator_Saved_Setups';
const _failureRunsKey = 'Calculator_Laminate_Failure_Runs';

CalculatorSetup _setup(
  String name, {
  CalculatorKind calculator = CalculatorKind.laminateStressStrain,
  UnitSystem unitSystem = UnitSystem.us,
  Map<String, Object?> inputs = const {},
}) =>
    CalculatorSetup.capture(
      name: name,
      calculator: calculator,
      unitSystem: unitSystem,
      inputs: inputs,
    );

Widget _app(Widget home, UnitSettings settings) =>
    ChangeNotifierProvider<UnitSettings>.value(
      value: settings,
      child: MaterialApp(
        localizationsDelegates: const [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.delegate.supportedLocales,
        home: home,
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('saves full detached snapshots and filters by calculator', () async {
    SharedPreferences.setMockInitialValues({
      _failureRunsKey: ['existing failure run'],
    });
    final draft = ['0', '', '12.345678912345'];
    final thicknesses = [0.12345678912345, 0.23456789123456];
    final inputs = {
      'draft': draft,
      'layup': {
        'thicknesses': thicknesses,
        'angles': [0, 90],
        'symmetric': false,
      },
      'loadMode': 'strain',
      'unfinished': null,
    };
    final first = _setup('  Stack A ', inputs: inputs);
    final second = _setup(
      'Stack B',
      calculator: CalculatorKind.laminaEngineeringConstants,
      unitSystem: UnitSystem.si,
    );
    draft[0] = 'changed after capture';
    thicknesses[0] = 42;

    await Future.wait([
      CalculatorSetupStore.save(first),
      CalculatorSetupStore.save(second),
    ]);
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();

    final all = await CalculatorSetupStore.read();
    expect(all.setups.map((setup) => setup.id), [second.id, first.id]);
    expect(all.unreadable, 0);
    final selected = await CalculatorSetupStore.read(
        calculator: CalculatorKind.laminateStressStrain);
    final reopened = selected.setups.single;
    expect(reopened.name, 'Stack A');
    expect(reopened.savedAt, first.savedAt);
    expect(reopened.unitSystem, UnitSystem.us);
    expect(reopened.inputs, {
      'draft': ['0', '', '12.345678912345'],
      'layup': {
        'thicknesses': [0.12345678912345, 0.23456789123456],
        'angles': [0, 90],
        'symmetric': false,
      },
      'loadMode': 'strain',
      'unfinished': null,
    });
    expect(() => (reopened.inputs['draft'] as List<Object?>).add('unsafe'),
        throwsUnsupportedError);
    expect(prefs.getStringList(_failureRunsKey), ['existing failure run']);
  });

  test('recovers after a failed save and preserves unreadable records',
      () async {
    const damaged = '{not a valid record';
    const futureVersion = '{"version":2,"name":"Newer format"}';
    SharedPreferences.setMockInitialValues({
      _storageKey: [damaged, futureVersion],
    });
    final invalid = _setup('invalid', inputs: {'unsupported': Object()});
    await expectLater(
        CalculatorSetupStore.save(invalid), throwsA(isA<Error>()));
    final valid = _setup('readable');
    await CalculatorSetupStore.save(valid);
    final result = await CalculatorSetupStore.read();
    expect(result.unreadable, 2);
    expect(result.setups.single.id, valid.id);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList(_storageKey)!.skip(1), [damaged, futureVersion]);
  });

  testWidgets('a reopened setup carries its units into the result route',
      (tester) async {
    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      await SharedPreferencesHelper.init();
      await CalculatorSetupStore.save(_setup('Off-axis stack'));
    });
    final globalSettings = UnitSettings();
    addTearDown(globalSettings.dispose);

    await tester.pumpWidget(_app(
      SavedCalculatorSetupsPage(
        buildEditor: (setup) => Builder(
          builder: (context) => Scaffold(
            body: Column(
              children: [
                Text(context.watch<UnitSettings>().units.summary),
                TextButton(
                  onPressed: () => pushCalculatorResult<void>(
                    context,
                    (context) => Scaffold(
                      body: Text(
                        context.watch<UnitSettings>().units.forceResultant,
                      ),
                    ),
                  ),
                  child: const Text('Calculate'),
                ),
              ],
            ),
          ),
        ),
      ),
      globalSettings,
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Off-axis stack'));
    await tester.pumpAndSettle();
    expect(find.text(Units.us.summary), findsOneWidget);
    await tester.tap(find.text('Calculate'));
    await tester.pumpAndSettle();
    expect(find.text(Units.us.forceResultant), findsOneWidget);
    expect(globalSettings.system, UnitSystem.si);
    expect(
      SharedPreferencesHelper.localStorage.get('Calculator_Unit_System'),
      isNull,
    );
  });

  testWidgets('example loads immediately and protects subsequent edits',
      (tester) async {
    final globalSettings = UnitSettings();
    addTearDown(globalSettings.dispose);
    final input = TextEditingController();
    addTearDown(input.dispose);
    await tester.pumpWidget(_app(
      CalculatorForm(
        title: 'Test calculator',
        sections: [TextField(controller: input)],
        onCalculate: () {},
        onLoadExample: () => input.text = '181',
        captureInputs: () => {'e1': input.text},
      ),
      globalSettings,
    ));
    await tester.pumpAndSettle();
    final loadExample = find.widgetWithText(OutlinedButton, 'Load example');
    await tester.tap(loadExample);
    await tester.pumpAndSettle();
    expect(input.text, '181');
    expect(find.byType(AlertDialog), findsNothing);

    await tester.enterText(find.byType(TextField), '160');
    await tester.tap(loadExample);
    await tester.pumpAndSettle();
    expect(input.text, '160');
    final dialog = find.byType(AlertDialog);
    final cancelLabel =
        MaterialLocalizations.of(tester.element(dialog)).cancelButtonLabel;
    await tester.tap(find.descendant(
      of: dialog,
      matching: find.text(cancelLabel),
    ));
    await tester.pumpAndSettle();
    expect(input.text, '160');

    await tester.tap(loadExample);
    await tester.pumpAndSettle();
    final okLabel =
        MaterialLocalizations.of(tester.element(dialog)).okButtonLabel;
    await tester.tap(find.widgetWithText(FilledButton, okLabel));
    await tester.pumpAndSettle();
    expect(input.text, '181');
  });
}
