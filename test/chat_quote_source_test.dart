import 'package:domain/chat/entities/message.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftcomp/presentation/chat/model/chat_quote.dart';
import 'package:swiftcomp/presentation/chat/model/chat_quote_source.dart';

Message _answer(String text) => Message(role: 'assistant', content: text);
Message _question(String text) => Message(role: 'user', content: text);

int? _source(List<Message> path, String quote, {int? before}) =>
    chatQuoteSourceIndex(path,
        beforeIndex: before ?? path.length, quote: quote);

void main() {
  group('Leading quote blocks', () {
    test('preserve original offsets and decode each source separately', () {
      const first = '> 🧪 Test\r\n>\r\n>   code  \r\n\r\n';
      const second = '> > Nested\n\n';
      const prefix = '$first$second';
      const reply = 'Which one?\n\n> Additional note\n\n';
      const text = '$prefix$reply';
      expect(chatQuoteRanges(text), [
        (start: 0, end: first.length),
        (start: first.length, end: prefix.length),
      ]);
      const blocks = ['🧪 Test\n\n  code  ', '> Nested'];
      expect(splitChatQuoteBlocks(text).blocks, blocks);
      expect(splitChatQuoteBlocks(text).reply, reply);
      expect(splitChatQuoteBlocks(prefix).blocks, blocks);
      expect(chatDraftQuoteLength(text), prefix.length);
      expect(splitChatReply(text), (quote: blocks.join('\n\n'), reply: reply));
      expect(splitChatReply(prefix), isNull);
    });

    test('stop at an incomplete block, comparison or ordinary text', () {
      for (final text in [
        '> 0.5 mm',
        '>0.5 mm\n\nWhy?',
        '>\n\n',
        '> Quote\nAdjacent prose\n\n',
        'Note\n\n> Source\n\n',
      ]) {
        expect(splitChatQuoteBlocks(text).blocks, isEmpty, reason: text);
        expect(chatQuoteRanges(text), isEmpty, reason: text);
        expect(splitChatQuoteBlocks('> First\n\n$text').blocks, ['First'],
            reason: text);
      }
    });
  });

  group('Quote source on the current path', () {
    test('uses displayed assistant citations and excludes hidden tools', () {
      const tools = '<details type="tool_calls">internal trace</details>';
      const raw = '$tools\r\nElasticity 【2†paper】 and [3](https://site.test).';
      final path = [_answer(raw)];
      expect(_source(path, 'Elasticity [2] and [3].'), 0);
      expect(_source(path, 'Elasticity [2]'), 0);
      expect(_source(path, raw), 0);
      expect(_source(path, 'internal trace'), isNull);
      expect(_source([_answer(tools)], tools), isNull);
    });

    test('matches a user reply or its entire Markdown, never an echoed excerpt',
        () {
      const original = 'Original observation';
      const reply = 'What happens to the bond?';
      const raw = '> $original\r\n\r\n> Missing source\r\n\r\n$reply';
      final path = [
        _answer(original),
        _question(raw),
        _question('> $original')
      ];
      expect(_source(path, original), 0);
      expect(_source(path, 'Missing source'), isNull);
      expect(_source(path, reply), 1);
      expect(_source(path, 'happens to the bond'), 1);
      expect(_source(path, raw.replaceAll('\r\n', '\n')), 1);
    });

    test('requires a distinctive contiguous selection but allows short answers',
        () {
      final path = [_answer('沿纤维方向加载\nuse 10 MPa ------')];
      expect(_source(path, '纤维方向'), 0);
      expect(_source(path, '方向加载\r\nuse 10 MPa'), 0);
      for (final excerpt in ['方向', 'MPa', '------', '沿纤维加载', 'USE 10 MPa']) {
        expect(_source(path, excerpt), isNull, reason: excerpt);
      }
      expect(_source([_answer(' MPa ')], 'MPa'), 0);
    });

    test('rejects repeated excerpts, full matches and normalized duplicates',
        () {
      const quote = 'Failure strain';
      expect(_source([_answer('$quote or $quote')], quote), isNull);
      expect(_source([_answer(quote), _question(quote)], quote), isNull);
      expect(_source([_answer(quote), _answer('$quote?')], quote), isNull);
      expect(
        _source(
            [_answer('$quote 【1†paper】'), _answer('$quote [1]')], '$quote [1]'),
        isNull,
      );
    });

    test('ignores the quoting message and all later messages', () {
      const quote = 'The same observation';
      final path = [_answer(quote), _question(quote), _answer(quote)];
      expect(_source(path, quote, before: 1), 0);
      expect(_source(path, quote, before: 2), isNull);
      for (final before in [-1, 0, path.length + 1]) {
        expect(_source(path, quote, before: before), isNull);
      }
    });

    test('does not reuse results after edits or include unrelated roles', () {
      const quote = 'Longitudinal modulus';
      final path = [Message(role: 'system', content: quote), _answer(quote)];
      expect(_source(path, quote), 1);
      path.last.content = 'Transverse modulus';
      expect(_source(path, quote), isNull);
      expect(_source(path, ' \t\r\n '), isNull);
    });
  });
}
