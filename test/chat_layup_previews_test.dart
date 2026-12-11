import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftcomp/presentation/chat/model/chat_layup.dart';
import 'package:swiftcomp/presentation/chat/views/chat_layup_previews.dart';
import 'package:swiftcomp/presentation/tools/model/unit_system.dart';
import 'package:provider/provider.dart';

void main() {
  test('expands balanced and symmetric notation in the written order', () {
    final layup = findChatLayups('Use the layup [0/±45/90]s.').single;

    expect(layup.notation, '[0/±45/90]s');
    expect(layup.angles, [0, 45, -45, 90, 90, -45, 45, 0]);
    expect(layup.thickness, isNull);
    expect(findChatLayups('Use [∓45°/0°] s.').single.angles,
        [-45, 45, 0, 0, 45, -45]);
    expect(findChatLayups('Use the layup [0/90]₂ₛ.').single.angles,
        [0, 90, 0, 90, 90, 0, 90, 0]);
    for (final notation in ['[0/90]2 s', '[0/90] 2s', '[0/90]_{2 s}']) {
      expect(findChatLayups('Layup $notation (symmetric).').single.angles,
          [0, 90, 0, 90, 90, 0, 90, 0]);
    }
    expect(
        findChatLayups('Layup [0/90] 2 seconds later.').single.angles, [0, 90]);
    expect(
        findChatLayups('Layup [0/90] *recommended*.').single.angles, [0, 90]);
  });

  test('preserves explicit degree symbols, signs, repeats, and decimal angles',
      () {
    expect(findChatLayups(r'Use $[0/\pm22.5/90]_{s}$.').single.angles,
        [0, 22.5, -22.5, 90, 90, -22.5, 22.5, 0]);
    expect(findChatLayups('Layup [-.5°/−90°]2.').single.angles,
        [-.5, -90, -.5, -90]);
    expect(findChatLayups('The stacking sequence is [0/90].').single.angles,
        [0, 90]);

    final latex =
        findChatLayups(r'Layup $\left[0/\pm45^\circ\right]_{s}$.').single;
    expect(latex.notation, '[0/±45°]_{s}');
    expect(latex.angles, [0, 45, -45, -45, 45, 0]);
  });

  test('does not interpret code, quotations, URLs or bare bracketed fractions',
      () {
    final layups = findChatLayups('''
Compare the following values [1/2] and [12/10/2026].
Signed fractions like [-1/2] are also used in the equation.
This is code: `[0/90]s`.
This is multiline code: `echo
[0/90]s`.

```text
Layup [30/60]s
```

> Sourced material lists layup [0/30]s.
    Layup [90/90]s

A link to https://example.test/data/[30/60]s and [0/90]s(https://example.test).
Layup [0/90](https://example.test/reference) is a Markdown link.
Layup [0/90] × 2 is a multiplication expression.
The recommendation is [15/-15]s.
''');

    expect(layups.map((layup) => layup.notation), ['[15/-15]s']);
  });

  test('recognizes a complete inline-code layup with an explicit prose cue',
      () {
    final layup = findChatLayups('Layup: `[0/90]s`').single;
    expect(layup.notation, '[0/90]s');
    expect(layup.angles, [0, 90, 90, 0]);
    expect(findChatLayups('Layup: `[0/90]s` (symmetric)').single.angles,
        layup.angles);

    final balanced = findChatLayups(
      '**Stacking sequence:** `` [0/±45]s `` with 0.005 in per ply.',
    ).single;
    expect(balanced.angles, [0, 45, -45, -45, 45, 0]);
    expect(balanced.thickness, (value: '0.005', unit: 'in'));

    for (final unrelated in [
      'Layup: `echo [0/90]s`',
      'Layup: `[0/90]s && echo done`',
      'Run `[0/90]s` from the command line.',
      'Layup: `[0/90]s``',
      r'Layup: \`[0/90]s\`',
    ]) {
      expect(findChatLayups(unrelated), isEmpty, reason: unrelated);
    }
  });

  test('ignores invalid or oversized expansions and limits repeated cards', () {
    final layups = findChatLayups('''
Layup [1/2]999. Layup [0/90]999s. Layup [0/90] 1000s. Layup [0/90]s0. Layup [0/90]q.
Layup [0/500]s. Layup [0/90]^2. Layup [0/±0]s.
Layup [0/90] _{n}. Layup [0/90]2–4. Layup [0/90]2 to 4.
Use [10/90]s and [10/90]s. Also [20/90]s, [30/90]s, [40/90]s.
''');

    expect(layups.map((layup) => layup.notation),
        ['[10/90]s', '[20/90]s', '[30/90]s']);

    final thickerStack = findChatLayups('Layup [0/90]100.').single;
    expect(thickerStack.angles, hasLength(200));
    expect(thickerStack.angles.take(4), [0, 90, 0, 90]);
  });

  test('uses only an explicit positive uniform per-ply thickness and unit', () {
    ChatLayup parse(String suffix) =>
        findChatLayups('Layup [0/90]s $suffix').single;

    expect(parse('with a uniform ply thickness of 0.125 mm.').thickness,
        (value: '0.125', unit: 'mm'));
    expect(
        parse('with .005 in per ply.').thickness, (value: '.005', unit: 'in'));
    for (final suffix in [
      'with a total thickness of 0.5 mm.',
      'with a ply thickness of 0.125.',
      'with a ply thickness of 0.125 mm or 0.25 mm.',
      'with a ply thickness of 0.125 mm, or 0.25 mm.',
      'with a ply thickness of 0.125 mm ± 0.02 mm.',
      'with a ply thickness of 0.125 mm, plus or minus 0.02 mm.',
      'with a ply thickness of 0.125 mm, ± 0.02 mm.',
      'with a ply thickness of 0 mm.',
      'with a ply thickness of 0.125 mm/ply.',
    ]) {
      expect(parse(suffix).thickness, isNull, reason: suffix);
    }
  });

  testWidgets('a large layup fits in dark mode and summarizes omitted plies',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark(),
      home: const Scaffold(
        body: ChatLayupPreviews(content: 'Layup [0/90]100.'),
      ),
    ));

    final preview = find.byKey(const ValueKey('chat-layup-preview-0'));
    expect(tester.getSize(preview).width, 360);
    expect(find.text('200 plies'), findsOneWidget);
    expect(find.textContaining('+188 more'), findsOneWidget);
    final diagram =
        find.descendant(of: preview, matching: find.byType(CustomPaint));
    expect(tester.getSize(diagram).height, 144);
    expect(tester.takeException(), isNull);
  });

  testWidgets('draws the oriented stack and keeps the stated thickness unit',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(240, 480);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ChangeNotifierProvider(
          create: (_) => UnitSettings(),
          child: const ChatLayupPreviews(
            content: 'Try [0/±45/90]s with 0.005 in per ply.',
          ),
        ),
      ),
    ));

    final preview = find.byKey(const ValueKey('chat-layup-preview-0'));
    expect(preview, findsOneWidget);
    expect(find.descendant(of: preview, matching: find.byType(CustomPaint)),
        findsOneWidget);
    expect(find.text('8 plies'), findsOneWidget);
    expect(find.text('Angles: 0° / 45° / -45° / 90° / 90° / -45° / 45° / 0°'),
        findsOneWidget);
    expect(find.text('Ply thickness: 0.005 in'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('leaves no space when there is no recognized layup',
      (tester) async {
    const key = ValueKey('chat-layup');
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: ChatLayupPreviews(key: key, content: 'A comparison of [1/2].'),
      ),
    ));

    expect(find.text('Layup preview'), findsNothing);
    expect(tester.getSize(find.byKey(key)), Size.zero);
  });
}
