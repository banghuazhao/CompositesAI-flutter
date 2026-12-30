import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/tools/model/DescriptionModels.dart';
import 'package:swiftcomp/presentation/tools/page/laminate_failure_page.dart';

void main() {
  final phrases = {
    const Locale('en'): [
      'stress and strain in an orthotropic lamina',
      'different fiber angles',
      'solve for the resultants',
      'ABD matrix',
      'effective 3D stiffness matrix',
      'Reuss assumes uniform stress',
      'strength ratio',
    ],
    const Locale('zh'): [
      '单层板的应力和应变',
      '不同纤维角度',
      '反向求解',
      'ABD 矩阵',
      '等效三维刚度矩阵',
      'Reuss 定则',
      '强度比',
    ],
    const Locale('zh', 'HK'): [
      '單層板的應力和應變',
      '不同纖維角度',
      '反向求解',
      'ABD 矩陣',
      '等效三維剛度矩陣',
      'Reuss 定則',
      '強度比',
    ],
  };

  for (final entry in phrases.entries) {
    testWidgets('${entry.key} calculator explanations fit a narrow dialog',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        locale: entry.key,
        supportedLocales: S.delegate.supportedLocales,
        localizationsDelegates: const [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: SizedBox(
            width: 240,
            child: SingleChildScrollView(
              child: Builder(
                builder: (context) => Column(
                  children: [
                    for (final type in DescriptionType.values)
                      DescriptionModels.getDescription(type, context),
                    laminateFailureDescription(context),
                  ],
                ),
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      for (final phrase in entry.value) {
        expect(find.textContaining(phrase), findsOneWidget);
      }
      expect(find.textContaining('F12 = -½√(F11·F22)'), findsOneWidget);
      expect(
        find.byWidgetPredicate((widget) =>
            widget is SingleChildScrollView &&
            widget.scrollDirection == Axis.horizontal),
        findsNWidgets(5),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
