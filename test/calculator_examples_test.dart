import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/tools/model/calculator_setup.dart';
import 'package:swiftcomp/presentation/tools/model/unit_system.dart';
import 'package:swiftcomp/presentation/tools/page/UDFRC_rules_of_mixture_page.dart';
import 'package:swiftcomp/presentation/tools/page/UDFRC_rules_of_mixture_result_page.dart';
import 'package:swiftcomp/presentation/tools/page/lamina_engineering_constants_page.dart';
import 'package:swiftcomp/presentation/tools/page/lamina_engineering_constants_result_page.dart';
import 'package:swiftcomp/presentation/tools/page/lamina_stress_strain_page.dart';
import 'package:swiftcomp/presentation/tools/page/lamina_stress_strain_result_page.dart';
import 'package:swiftcomp/presentation/tools/page/laminate_3d_properties_page.dart';
import 'package:swiftcomp/presentation/tools/page/laminate_3d_properties_result_page.dart';
import 'package:swiftcomp/presentation/tools/page/laminate_failure_page.dart';
import 'package:swiftcomp/presentation/tools/page/laminate_failure_result_page.dart';
import 'package:swiftcomp/presentation/tools/page/laminate_plate_properties_page.dart';
import 'package:swiftcomp/presentation/tools/page/laminate_plate_properties_result_page.dart';
import 'package:swiftcomp/presentation/tools/page/laminate_stress_strain_page.dart';
import 'package:swiftcomp/presentation/tools/page/laminate_stress_strain_result_page.dart';
import 'package:swiftcomp/presentation/tools/page/tool_page.dart';
import 'package:swiftcomp/util/NumberPrecisionHelper.dart';
import 'package:swiftcomp/util/others.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPreferencesHelper.init();
  });

  final calculators = <(Widget, Type)>[
    (LaminaStressStrainPage(), LaminaStressStrainResult),
    (
      const LaminaEngineeringConstantsPage(),
      LaminaEngineeringConstantsResultPage
    ),
    (const LaminateStressStrainPage(), LaminateStressStrainResultPage),
    (const LaminatePlatePropertiesPage(), LaminatePlatePropertiesResultPage),
    (const Laminate3DPropertiesPage(), Laminate3DPropertiesResultPage),
    (const LaminateFailurePage(), LaminateFailureResultPage),
    (const RulesOfMixturePage(), RulesOfMixtureResultPage),
  ];

  for (final (page, result) in calculators) {
    for (final system in UnitSystem.values) {
      testWidgets('${page.runtimeType} example calculates in ${system.name}',
          (tester) async {
        await _open(tester, page, system);
        await _tap(tester, find.text('Load example'));
        expect(find.byType(AlertDialog), findsNothing);
        await _tap(tester, find.text('Calculate'));
        expect(find.byType(result), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('catalog reopens plate setup with precise values and saved units',
      (tester) async {
    final settings = await _open(tester, const ToolPage(), UnitSystem.us);
    await _tap(tester, find.text('Laminate Plate Properties'));
    await _tap(tester, find.text('Load example'));

    final e1 = _field('E1 (Msi)');
    await tester.ensureVisible(e1);
    await tester.enterText(e1, '18.275421234567');
    await tester.pumpAndSettle();

    await _tap(tester, find.text('Save setup'));
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextFormField),
      ),
      'Panel design',
    );
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));

    final saved = await CalculatorSetupStore.read();
    expect(saved.setups.single.unitSystem, UnitSystem.us);
    expect(saved.setups.single.inputs['e1'], 18.275421234567);
    expect(saved.setups.single.inputs['layup'], '[0/45/-45/90]s');

    await tester.pageBack();
    await tester.pumpAndSettle();
    await settings.setSystem(UnitSystem.si);
    await tester.pumpAndSettle();

    await _tap(tester, find.byTooltip('Saved setups'));
    await _tap(tester, find.text('Panel design'));
    expect(tester.widget<TextField>(_field('E1 (Msi)')).controller!.text,
        '18.275421234567');
    await _tap(tester, find.text('Calculate'));
    final result =
        tester.element(find.byType(LaminatePlatePropertiesResultPage));
    expect(result.read<UnitSettings>().system, UnitSystem.us);
    expect(settings.system, UnitSystem.si);
    expect(tester.takeException(), isNull);
  });
}

Future<UnitSettings> _open(
    WidgetTester tester, Widget page, UnitSystem system) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(402, 852);
  addTearDown(tester.view.reset);

  final settings = UnitSettings();
  addTearDown(settings.dispose);
  await settings.setSystem(system);

  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: settings),
      ChangeNotifierProvider(create: (_) => NumberPrecisionHelper()),
    ],
    child: MaterialApp(
      supportedLocales: S.delegate.supportedLocales,
      localizationsDelegates: const [
        S.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: page,
    ),
  ));
  await tester.pumpAndSettle();
  return settings;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.labelText == label,
    );
