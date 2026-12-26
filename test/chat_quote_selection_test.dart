import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftcomp/presentation/chat/views/ai_markdown_message.dart';

const _label = 'Quote and reply';
const _answer = 'Measure **ply thickness** first.';

Future<void> _mount(
  WidgetTester tester, {
  String markdown = _answer,
  ValueChanged<String>? onQuote,
}) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(64),
        child: AiMarkdownMessage(markdown: markdown, onQuoteReply: onQuote),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

Offset _position(WidgetTester tester, String phrase, int offset) {
  final paragraph = tester.renderObject<RenderParagraph>(
    find.byWidgetPredicate((widget) =>
        widget is RichText && widget.text.toPlainText().contains(phrase)),
  );
  final index = paragraph.text.toPlainText().indexOf(phrase) + offset;
  final caret = paragraph.getOffsetForCaret(
    TextPosition(offset: index),
    const Rect.fromLTWH(0, 0, 2, 20),
  );
  return paragraph.localToGlobal(caret + const Offset(0, 8));
}

Future<void> _longPress(WidgetTester tester, String word) async {
  await tester.longPressAt(_position(tester, word, 2));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
      'long press quotes only the selected word and keeps native actions',
      (tester) async {
    final quotes = <String>[];
    await _mount(tester, onQuote: quotes.add);
    await _longPress(tester, 'thickness');

    final toolbar = tester.widget<AdaptiveTextSelectionToolbar>(
        find.byType(AdaptiveTextSelectionToolbar));
    expect(
        toolbar.buttonItems!.map((item) => item.type),
        containsAll(
            [ContextMenuButtonType.copy, ContextMenuButtonType.selectAll]));
    await tester.tap(find.text(_label));
    await tester.pumpAndSettle();
    expect(quotes, ['thickness']);
    expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
  }, variant: TargetPlatformVariant.mobile());

  testWidgets('dragging on desktop offers a shortcut for the selected phrase',
      (tester) async {
    final quotes = <String>[];
    await _mount(tester, onQuote: quotes.add);
    expect(find.text(_label), findsNothing);
    const phrase = 'ply thickness';
    final mouse = await tester.startGesture(
      _position(tester, phrase, 0),
      kind: PointerDeviceKind.mouse,
    );
    addTearDown(mouse.removePointer);
    await tester.pump();
    await mouse.moveTo(_position(tester, phrase, phrase.length));
    await mouse.up();
    await tester.pumpAndSettle();

    await tester.tap(find.text(_label));
    await tester.pumpAndSettle();
    expect(quotes, [phrase]);
    expect(find.text(_label), findsNothing);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('code selection quotes just the chosen part, keeping Copy code',
      (tester) async {
    final quotes = <String>[];
    await _mount(tester,
        markdown: '```dart\nfinal modulus = 42;\n```', onQuote: quotes.add);
    expect(find.byTooltip('Copy code'), findsOneWidget);
    await _longPress(tester, 'modulus');
    await tester.tap(find.text(_label));
    await tester.pumpAndSettle();
    expect(quotes, ['modulus']);
  });

  testWidgets('an old quote action cannot apply to a changed answer',
      (tester) async {
    final quotes = <String>[];
    await _mount(tester, onQuote: quotes.add);
    await _longPress(tester, 'thickness');
    final toolbar = tester.widget<AdaptiveTextSelectionToolbar>(
        find.byType(AdaptiveTextSelectionToolbar));
    final quote = toolbar.buttonItems!
        .singleWhere((action) => action.label == _label)
        .onPressed!;

    await _mount(tester, markdown: 'New answer', onQuote: quotes.add);
    quote();
    await tester.pumpAndSettle();
    expect(quotes, isEmpty);
    expect(find.text(_label), findsNothing);
  });

  testWidgets('without a quote callback the normal toolbar remains available',
      (tester) async {
    await _mount(tester);
    await _longPress(tester, 'thickness');
    expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
    expect(find.text(_label), findsNothing);
  });
}
