import 'package:domain/chat/entities/chat_calculator_quantity.dart';
import 'package:domain/chat/entities/chat_source.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftcomp/presentation/chat/model/chat_answer_audit.dart';
import 'package:swiftcomp/presentation/chat/model/chat_citation.dart';
import 'package:swiftcomp/presentation/chat/views/chat_answer_audit_sheet.dart';

const _coupon = ChatCitation(
  number: 1,
  label: 'Coupon tensile tests',
  excerpts: ['The coupon tensile strength reached 450.0 MPa.'],
);
const _dataSheet = ChatCitation(
  number: 2,
  label: 'Material data sheet',
  excerpts: ['Ultimate tensile stress was 450 MPa.'],
);
const _ref = ChatCitation(
  number: 3,
  label: 'Laminate handbook',
  excerpts: ['Measured glass fiber strength was 600 MPa.'],
);

void main() {
  test('only matches the same value and unit in locally cited excerpts', () {
    final audit = ChatAnswerAudit.analyze(
      markdown: 'Tensile strength is 450 MPa [1]. '
          'Modulus is 450 GPa [2]. The plate thickness is 2 mm. '
          'Shear strength is 600 MPa [99].',
      citations: [_coupon, _dataSheet, _ref],
    );

    expect(
      audit.quantities.map((quantity) => quantity.sourceMatch),
      [
        ChatAuditSourceMatch.foundInExcerpt,
        ChatAuditSourceMatch.absentFromExcerpts,
        ChatAuditSourceMatch.noLinkedSource,
        ChatAuditSourceMatch.noLinkedSource,
      ],
    );
    expect(audit.quantities[0].matchingSources, [_coupon]);
    expect(audit.quantities[1].statement.sources, [_dataSheet]);
    expect(audit.quantities[3].matchingSources, isEmpty);
  });

  test('keeps nearby citation markers attached to the right quantities', () {
    final audit = ChatAnswerAudit.analyze(
      markdown: 'Strength is 450 MPa 【1†Coupon tests】[2], '
          'shear strength is 600 MPa. [3] The thickness is 4 mm.',
      citations: [_coupon, _dataSheet, _ref],
    );

    expect(audit.quantities, hasLength(3));
    expect(audit.quantities[0].statement.sources, [_coupon, _dataSheet]);
    expect(audit.quantities[1].statement.sources, [_ref]);
    expect(audit.quantities[2].statement.sources, isEmpty);
  });

  test('ignores links, code, source lists, and unrelated plain numbers', () {
    final audit = ChatAnswerAudit.analyze(
      markdown: '1. We tried 3 in the experiment.\n'
          '2. [Read the 45 MPa example](https://example.test/240mm).\n'
          '3. \x60stress = 30 MPa\x60.\n'
          '> Original question: Is 800 MPa accurate?\n'
          '\x60\x60\x60text\nDo not treat 700 MPa [1] as an answer.\n\x60\x60\x60\n'
          'The transverse strength is 450 MPa [1].\n'
          '## References\n- A study named 900 MPa [1].',
      citations: [_coupon],
    );

    expect(audit.quantities, hasLength(1));
    expect(audit.quantities.single.value, '450');
    expect(audit.quantities.single.statement.sources, [_coupon]);
  });

  test('flags explicit assumptions and cited qualitative claims separately',
      () {
    final audit = ChatAnswerAudit.analyze(
      markdown: '## Assumptions\n- Temperature is uniform.\n'
          '## Results\nWe assume a perfect bond. '
          'The laminate is balanced [1].\nThe plate is rectangular.',
      citations: [_coupon],
    );

    expect(audit.assumptions.map((item) => item.text), [
      'Temperature is uniform.',
      'We assume a perfect bond.',
    ]);
    expect(audit.assertions.single.text, 'The laminate is balanced.');
    expect(audit.assertions.single.sources, [_coupon]);
  });

  test('compares named dimensionless quantities and structured solver values',
      () {
    const solver = ChatCalculatorQuantity(
      label: 'Laminate failure · Tsai–Wu · Failure index',
      value: '0.95',
      unit: '',
    );
    const paper = ChatCitation(
      number: 4,
      label: 'Failure report',
      excerpts: ['Failure index was 9.5e-1. Strength ratio was 1.05.'],
    );
    final audit = ChatAnswerAudit.analyze(
      markdown: 'FI=0.95 [4]; strength ratio R = 0.95 [4].',
      citations: [paper],
      solverQuantities: [solver],
    );

    expect(audit.quantities.map((item) => item.value), ['0.95', '0.95']);
    expect(audit.quantities.first.calculatorQuantity, solver);
    expect(audit.quantities.first.matchingSources, [paper]);
    expect(audit.quantities.last.calculatorQuantity, isNull);
    expect(audit.quantities.last.matchingSources, isEmpty);
  });

  test('supports engineering notation while keeping scales and ranges exact',
      () {
    const source = ChatCitation(
      number: 5,
      label: 'Measured values',
      excerpts: ['Modulus was 6e-1 GPa at 85 °C; stress was 100–120 MPa.'],
    );
    final audit = ChatAnswerAudit.analyze(
      markdown: r'Modulus is $0.600 \,\mathrm{GPa}$ [5]. '
          'Applied stress is 120 MPa [5]. Stress range is 100–120 MPa [5].',
      citations: [source],
    );

    expect(audit.quantities.map((item) => item.sourceMatch), [
      ChatAuditSourceMatch.foundInExcerpt,
      ChatAuditSourceMatch.absentFromExcerpts,
      ChatAuditSourceMatch.foundInExcerpt,
    ]);
  });

  test(
      'matches complete fractions and scientific quantities without truncating',
      () {
    const source = ChatCitation(
      number: 6,
      label: 'Recorded test',
      excerpts: [
        'The ply thickness was 0.375 in. Failure index was 1.5. '
            'Modulus was 0.015 GPa. Applied stress was 45 MPa/s.',
      ],
    );
    final audit = ChatAnswerAudit.analyze(
      markdown: 'The ply thickness is 3/8 in [6]. FI is 1 1/2 [6]. '
          r'Modulus is $1.5 \times 10^{-2}\,\mathrm{GPa}$ [6]. '
          'Stress is 45 MPa [6]. Failure index: 1 / 0. '
          'The loading rate is 45 MPa / s [6]. '
          'A different compound value was 12 MPa / kg [6].',
      citations: [source],
    );

    expect(audit.quantities.map((item) => item.value),
        ['3/8', '1 1/2', '1.5 × 10^-2', '45', '45']);
    expect(audit.quantities.map((item) => item.sourceMatch), [
      ChatAuditSourceMatch.foundInExcerpt,
      ChatAuditSourceMatch.foundInExcerpt,
      ChatAuditSourceMatch.foundInExcerpt,
      ChatAuditSourceMatch.absentFromExcerpts,
      ChatAuditSourceMatch.foundInExcerpt,
    ]);
  });

  test('ignores numeric layup brackets and links contrast clauses separately',
      () {
    final audit = ChatAnswerAudit.analyze(
      markdown: 'Layup [1] has a tensile strength of 450 MPa. '
          'The strength is 450 MPa, but the laminate is balanced [2]. '
          'Layup [1](https://example.test/coupons) reached 450 MPa.',
      citations: [_coupon, _dataSheet],
    );

    expect(audit.quantities.map((item) => item.sourceMatch), [
      ChatAuditSourceMatch.noLinkedSource,
      ChatAuditSourceMatch.noLinkedSource,
      ChatAuditSourceMatch.foundInExcerpt,
    ]);
    expect(audit.quantities.first.statement.text, contains('Layup [1]'));
    expect(audit.assertions.single.sources, [_dataSheet]);
  });

  test('ends unformatted assumption sections at the results heading', () {
    final audit = ChatAnswerAudit.analyze(
      markdown: 'Assumptions:\n- The bond is perfect.\n\n'
          '**Results:**\nThe measured strength was 450 MPa [1].',
      citations: [_coupon],
    );

    expect(
        audit.assumptions.map((item) => item.text), ['The bond is perfect.']);
    expect(audit.quantities.single.matchingSources, [_coupon]);
  });

  test('does not turn range endpoints into separate evidence', () {
    const source = ChatCitation(
      number: 6,
      label: 'Recorded range',
      excerpts: ['Stress varied from 100 MPa to 120 MPa.'],
    );
    final audit = ChatAnswerAudit.analyze(
      markdown: 'Peak stress is 120 MPa [6]. '
          'Reported stress range was 100–120 MPa [6]. '
          'Another range went from 100 MPa to 120 MPa [6].',
      citations: [source],
    );

    expect(audit.quantities, hasLength(3));
    expect(audit.quantities.first.matchingSources, isEmpty);
    expect(audit.quantities[1].matchingSources, [source]);
    expect(audit.quantities[2].matchingSources, [source]);
  });

  test('binds a reporting citation forward and keeps a trailing citation', () {
    final audit = ChatAnswerAudit.analyze(
      markdown: 'Tensile strength is 350 MPa and [2] reports 450 MPa. '
          'Another strength result is 450 MPa according to [1].',
      citations: [_coupon, _dataSheet],
    );

    expect(audit.quantities, hasLength(3));
    expect(audit.quantities[0].statement.sources, isEmpty);
    expect(audit.quantities[1].matchingSources, [_dataSheet]);
    expect(audit.quantities[2].matchingSources, [_coupon]);
  });

  testWidgets('shows the source excerpt and clears stale audit content',
      (tester) async {
    final current = ValueNotifier(true);
    addTearDown(current.dispose);
    await tester.pumpWidget(_host((context) => showChatAnswerAuditSheet(
          context,
          markdown: 'Tensile strength was 450 MPa [1].',
          citations: [_coupon],
          isCurrent: () => current.value,
          changes: current,
        )));
    await tester.tap(find.text('Open audit'));
    await tester.pumpAndSettle();

    expect(find.text('Audit answer'), findsOneWidget);
    expect(find.text('Value and unit found in source excerpt'), findsOneWidget);
    expect(find.text('Check the source context before using a matched value.'),
        findsOneWidget);

    await tester.tap(find.text('View source 1'));
    await tester.pumpAndSettle();
    expect(find.text('The coupon tensile strength reached 450.0 MPa.'),
        findsOneWidget);
    current.value = false;
    await tester.pumpAndSettle();
    expect(find.text('The coupon tensile strength reached 450.0 MPa.'),
        findsNothing);
    expect(find.text('Audit answer'), findsNothing);
    current.value = true;
    await tester.tap(find.text('Open audit'));
    await tester.pumpAndSettle();
    expect(find.text('Audit answer'), findsOneWidget);
  });

  testWidgets('can inspect calculator output without an exact answer match',
      (tester) async {
    await tester.pumpWidget(_host((context) => showChatAnswerAuditSheet(
          context,
          markdown: 'Shear stress is 11 MPa.',
          citations: [],
          solverQuantities: const [
            ChatCalculatorQuantity(
              label: 'Ply 1 shear stress',
              value: '10.66666667',
              unit: 'MPa',
            ),
          ],
        )));
    await tester.tap(find.text('Open audit'));
    await tester.pumpAndSettle();

    expect(
        find.text('Value and unit match the calculator result'), findsNothing);
    expect(find.text('10.66666667 MPa'), findsNothing);
    await tester.tap(find.text('Calculator results'));
    await tester.pumpAndSettle();
    expect(find.text('Ply 1 shear stress'), findsOneWidget);
    expect(find.text('10.66666667 MPa'), findsOneWidget);
  });

  testWidgets('view source puts the matching passage and its page first',
      (tester) async {
    const first = 'Shear modulus in this test was 9 GPa.';
    const second = 'The coupon tensile strength reached 450 MPa.';
    const source = ChatCitation(
      number: 1,
      label: 'Coupon tensile tests',
      excerpts: [first, second],
      excerptLocations: [
        ChatSourceLocation(page: '2'),
        ChatSourceLocation(page: '8'),
      ],
    );
    await tester.pumpWidget(_host((context) => showChatAnswerAuditSheet(
          context,
          markdown: 'Tensile strength was 450 MPa [1].',
          citations: [source],
        )));
    await tester.tap(find.text('Open audit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View source 1'));
    await tester.pumpAndSettle();

    expect(find.text('Page 8'), findsOneWidget);
    expect(find.text('Page 2'), findsOneWidget);
    expect(tester.getTopLeft(find.text('EXCERPT 2')).dy,
        lessThan(tester.getTopLeft(find.text('EXCERPT 1')).dy));
    expect(tester.getTopLeft(find.text(second)).dy,
        lessThan(tester.getTopLeft(find.text(first)).dy));
  });
}

Widget _host(Future<void> Function(BuildContext) open) => MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => open(context),
            child: const Text('Open audit'),
          ),
        ),
      ),
    );
