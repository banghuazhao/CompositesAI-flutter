import 'package:flutter_test/flutter_test.dart';
import 'package:swiftcomp/presentation/chat/model/chat_answer_document.dart';
import 'package:swiftcomp/presentation/chat/model/chat_stream_markdown.dart';

void main() {
  test('strong text and code get temporary closing marks only at the tail', () {
    const prefix = '## 结果 🧪\n\n**原文** E_1 = 12.2 GPa\n';
    for (final (tail, display) in [
      ('**', ''),
      ('看 **', '看 '),
      ('看 **碳纤维', '看 **碳纤维**'),
      ('看 **碳纤维*', '看 **碳纤维**'),
      ('看 **碳纤维**', '看 **碳纤维**'),
      ('**Carbon fiber ', '**Carbon fiber** '),
      ('参数`E_1', '参数`E_1`'),
      ('Use `', 'Use '),
      ('Use `F = A ** b', 'Use `F = A ** b`'),
      ('**Use `E1', '**Use `E1`**'),
      ('A `done` and `new', 'A `done` and `new`'),
    ]) {
      expect(streamingMarkdown('$prefix$tail'), '$prefix$display');
    }
    const original = '**unfinished\nOnly this `line';
    expect(streamingMarkdown(original), '$original`');
  });

  test('an unfinished URL is not displayed or made into a clickable link', () {
    for (final url in ['', 'ht', 'https:', 'https://example.test/x?q=α#part']) {
      final frame = streamingMarkdown('See [手册 🌍]($url');
      expect(frame, 'See 手册 🌍');
      expect(frame, isNot(contains('](')));
    }
    expect(streamingMarkdown('[12](http://doc'), '[12]');
    expect(streamingMarkdown('**See [guide](https://foo'), '**See guide**');
  });

  test('incomplete TeX waits for its delimiter in the current paragraph', () {
    for (final tail in [
      r'\(E_1 = \frac{a}{',
      r'\[D_{11} = ',
      r'$E_1 = \fr',
      r'$\sigma = 12',
      r'$$E = \frac{F',
      r'$$' '\n' r'E_1 = \frac{x',
      r'\[' '\n' r'K_{12} = \int',
    ]) {
      expect(streamingMarkdown('刚度为\n$tail'), '刚度为\n…', reason: tail);
    }
    expect(streamingMarkdown(r'得 $E_1$ 和 \(E_2 = '), r'得 $E_1$ 和 …');
    expect(streamingMarkdown('Done\n' r'\[unclosed' '\n\nOK'),
        'Done\n' r'\[unclosed' '\n\nOK');
    const completed = r'$$' '\n' r'E_1 = \frac{V_f}{E_f}' '\n' r'$$';
    expect(streamingMarkdown(completed), completed);
    expect(
        ChatAnswerDocument.parse(streamingMarkdown(completed))
            .blocks
            .single
            .kind,
        ChatBlockKind.formula);
  });

  test('only incomplete divider rows of a likely table are held back', () {
    const header = 'Result\n| 名称 | 模量 | 单位 |\n';
    for (final fragment in [
      '|',
      '| :',
      '| :--',
      '| --- |',
      '| :-: | --- | -'
    ]) {
      expect(streamingMarkdown('$header$fragment'), header);
    }
    const divider = '| --- | :---: | ---: |';
    const row = '| Carbon | 140 | GPa |';
    for (final tail in [divider, '$divider\n| 0', '$divider\n$row', '| -45']) {
      expect(streamingMarkdown('$header$tail'), '$header$tail');
    }
  });

  test('preserves complete markup, citations, amounts, symbols and literals',
      () {
    for (final value in [
      '',
      '🧪‍🔬 纤维 [0/45/-45/90]s，[3] 和 [12',
      'Carbon **E₁** / 玻纤**模量**',
      'a**b + E_1 * t**3 + 2 ** 3',
      'E_1 **2',
      '2 **',
      '(A+B) **',
      'V_f = 0.57 ± 3% | -45° | 90°',
      '[0/90](2s) [±45]ₛ',
      r'Cost $10 – $30.00 or US$40 each',
      r'Escaped \$E_1, \**raw and \`tag',
      r'`print("$x **")` and `[link](https://example.test`',
      r'`E = $E`, `$$` and `\frac`',
      r'Literal \[0/90]s',
      r'\(E_1 = 125\) and \[D_{12}\]',
      r'$$\frac{1}{2}$$',
      r'Equation $$' '\n' r'E_1' '\n' r'$$',
      r'$E_1 = \frac{F}{A}$',
      r'See [guide](https://example.test) [1]',
      '***',
      '----',
      '    **literal',
      'A summary\n| -',
    ]) {
      expect(streamingMarkdown(value), value, reason: value);
    }
  });

  test('unfinished fences stay streaming, preserving raw code in the document',
      () {
    for (final marker in ['```', '~~~', '````']) {
      for (final code in [
        '**literal',
        r'`input = $E_1',
        '[site](https://incomplete',
        '| A | B |\n| -',
        r'$$\frac{1',
        'x' * 3000 + '\n**literal',
      ]) {
        final frame = 'Title\n  ${marker}text\n$code';
        final preview = streamingMarkdown(frame);
        expect(preview, frame);
        final block = ChatAnswerDocument.parse(preview).blocks.last;
        expect(block.kind, ChatBlockKind.code);
        expect(block.closed, isFalse);
        expect(block.text, code);
      }
    }
    const longer = '````lang\nfoo\n```\n**literal';
    expect(streamingMarkdown(longer), longer);
    const closed = '```dart\r\n**literal\r\n```\r\n**正文';
    expect(streamingMarkdown(closed), '$closed**');
  });

  test('large or ambiguous input has bounded fallback and preserves the prefix',
      () {
    final longLine = '**${'🌍' * 5000}';
    expect(streamingMarkdown(longLine), same(longLine));
    final longAnswer = '```text\n${'a\n' * 40000}**code';
    expect(streamingMarkdown(longAnswer), same(longAnswer));
    final manyLines = '🔬结果\n' * 1500 + '**末尾';
    expect(streamingMarkdown(manyLines), '$manyLines**');
  });
}
