import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_math_fork/flutter_math.dart' show Math;
import 'package:flutter_test/flutter_test.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:swiftcomp/presentation/chat/views/ai_markdown_message.dart';
import 'package:swiftcomp/presentation/chat/views/chat_markdown_table.dart';

final _table = find.byKey(const Key('chat-markdown-table'));
final _scroll = find.byKey(const Key('chat-markdown-table-scroll'));
final _leading = find.byKey(const Key('chat-table-start-edge'));
final _trailing = find.byKey(const Key('chat-table-end-edge'));

const _properties = '''
| Material | Unit | E |
| :--- | :---: | ---: |
| **Carbon** | GPa | 175.3 |
| Glass | GPa | 72.5 |
''';

Finder _cell(String value) => find.descendant(
      of: _table,
      matching: find.byWidgetPredicate((widget) =>
          widget is Text && widget.textSpan?.toPlainText() == value),
    );

Finder _paragraph(String value) => find.descendant(
      of: _cell(value),
      matching: find.byType(RichText),
    );

Future<void> _mount(
  WidgetTester tester, {
  String text = _properties,
  double width = 600,
  double scale = 1,
  Brightness brightness = Brightness.light,
  Widget? child,
}) async {
  await tester.pumpWidget(MaterialApp(
    theme: ThemeData(brightness: brightness),
    home: Scaffold(
      body: SingleChildScrollView(
        child: SizedBox(
          width: width,
          child: MediaQuery(
            data: MediaQueryData(
              textScaler: TextScaler.linear(scale),
              size: Size(width, 600),
            ),
            child: child ??
                SelectionArea(
                  child:
                      GptMarkdown(text, tableBuilder: buildChatMarkdownTable),
                ),
          ),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
      'a fitting table uses its full width, alignment and styled headers',
      (tester) async {
    await _mount(tester);
    expect(tester.getSize(_table).width, closeTo(600, .01));
    expect(_scroll, findsNothing);
    expect(_leading, findsNothing);
    expect(_trailing, findsNothing);
    expect(tester.widget<Text>(_cell('Carbon')).textAlign, TextAlign.left);
    expect(tester.widget<Text>(_cell('Unit')).textAlign, TextAlign.center);
    expect(tester.widget<Text>(_cell('175.3')).textAlign, TextAlign.right);
    expect(tester.widget<Text>(_cell('Material')).textSpan!.style!.fontWeight,
        FontWeight.w600);
    expect(tester.widget<Table>(_table).children, hasLength(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow columns trim padding before making short values scroll',
      (tester) async {
    await _mount(tester, width: 200, text: '''
| GPa | MPa | psi |
| --- | --- | --- |
| 120 | 250 | 345 |
''');
    expect(_scroll, findsNothing);
    expect(tester.getSize(_table).width, closeTo(200, .01));
    expect(tester.getSize(_cell('345')).height,
        closeTo(tester.getSize(_cell('GPa')).height, 1));
  });

  testWidgets('a narrow table scrolls and hints follow each visible edge',
      (tester) async {
    await _mount(tester, width: 240);
    expect(tester.getSize(_scroll).width, 240);
    expect(tester.getSize(_table).width, greaterThan(240));
    expect(_leading, findsNothing);
    expect(_trailing, findsOneWidget);
    final bar = tester.widget<Scrollbar>(find.byType(Scrollbar));
    expect(bar.thumbVisibility, isTrue);
    await tester.drag(_scroll, const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(_leading, findsOneWidget);
    expect(_trailing, findsNothing);
    expect(tester.getRect(_cell('175.3')).right,
        lessThanOrEqualTo(tester.getRect(_scroll).right));
    await _mount(tester, width: 740);
    expect(_scroll, findsNothing);
    expect(_leading, findsNothing);
    expect(_trailing, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('prose wraps while short values remain readable at 320px and 2x',
      (tester) async {
    const prose = '层间剪切强度与树脂特性和纤维体积分数相关。结合试样的铺层顺序比较结果。';
    await _mount(
      tester,
      width: 320,
      scale: 2,
      brightness: Brightness.dark,
      text: '''
| 参数 | 数值 | 说明 |
| :--- | ---: | :--- |
| 强度 | 43.7 | $prose |
''',
    );
    final paragraph = tester.renderObject<RenderParagraph>(_paragraph(prose));
    expect(tester.getRect(_paragraph(prose)).width, inInclusiveRange(200, 320));
    expect(tester.getRect(_paragraph(prose)).height, greaterThan(100));
    expect(paragraph.didExceedMaxLines, isFalse);
    // The outer WidgetSpan scales the table once. A second pass on cell
    // text would make 2x text render at 4x instead.
    expect(tester.getRect(_paragraph('43.7')).height, inInclusiveRange(38, 52));
    final theme = Theme.of(tester.element(_table));
    expect(tester.widget<Text>(_cell(prose)).textSpan!.style!.color,
        theme.colorScheme.onSurface);
    expect(_scroll, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cells preserve inline markup, links and custom math rendering',
      (tester) async {
    String? opened;
    await _mount(
      tester,
      child: SelectionArea(
        child: GptMarkdown(
          r'''
| Material | Rule | Info |
| --- | --- | --- |
| **Carbon** | $E_1$ | [Guide](https://example.test) |
''',
          useDollarSignsForLatex: true,
          tableBuilder: buildChatMarkdownTable,
          latexBuilder: (_, tex, __, ___) => Text('formula: $tex'),
          onLinkTap: (url, _) => opened = url,
        ),
      ),
    );
    final carbon = tester.widget<Text>(_cell('Carbon')).textSpan! as TextSpan;
    expect(carbon.children!.single.style!.fontWeight, FontWeight.bold);
    expect(find.text('formula: E_1'), findsOneWidget);
    await tester.tap(find.text('Guide', findRichText: true));
    await tester.pumpAndSettle();
    expect(opened, 'https://example.test');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'AI answer supports math and quoting a word from a scrollable table',
      (tester) async {
    var selected = '';
    await _mount(tester,
        width: 300,
        child: AiMarkdownMessage(
          markdown: r'''
### Properties

| Material | Stiffness | Symbol |
| :--- | ---: | :---: |
| **Carbon** | 175 GPa | $E_{1}$ |
''',
          onQuoteReply: (text) => selected = text,
        ));
    expect(_scroll, findsOneWidget);
    expect(find.byType(Math), findsOneWidget);
    final cell = tester.renderObject<RenderParagraph>(_paragraph('Carbon'));
    final caret = cell.getOffsetForCaret(
      const TextPosition(offset: 2),
      const Rect.fromLTWH(0, 0, 2, 20),
    );
    await tester.longPressAt(cell.localToGlobal(caret + const Offset(0, 8)));
    await tester.pumpAndSettle();
    expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
    await tester.tap(find.text('Quote and reply'));
    await tester.pumpAndSettle();
    expect(selected, 'Carbon');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
