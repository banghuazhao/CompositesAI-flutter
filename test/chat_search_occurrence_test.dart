import 'package:domain/chat/entities/message.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftcomp/presentation/chat/model/chat_message_search.dart';

Message _answer(String text) => Message(role: 'assistant', content: text);

List<String> _highlights(ChatMessageSearchMatch match) => [
      for (final hit in match.highlights) hit.textInside(match.excerpt),
    ];

void main() {
  test('one result can move between distant literal hits in a frozen answer',
      () {
    final content = 'İ [a]+ ${'x' * 350} 😀 [A]+ ${'y' * 360} [a]+ end';
    final answer = _answer(content);
    final first = ChatMessageSearch.find([answer], ' [a]+ ').single;
    expect(first.occurrenceIndex, 0);
    expect(first.pattern.isCaseSensitive, isFalse);
    expect(first.pattern.isUnicode, isTrue);
    expect(first.pattern.hasMatch('aaa'), isFalse);
    expect(first.excerpt, startsWith('İ [a]+'));
    answer.content = 'A different answer';

    expect(first.occurrenceCount, 3);
    final middle = first.atOccurrence(1);
    expect(middle.messageId, answer.id);
    expect(middle.occurrenceIndex, 1);
    expect(middle.occurrenceCount, 3);
    expect(middle.text, content);
    expect(middle.matchStart, content.indexOf('[A]+'));
    expect(middle.matchEnd, middle.matchStart + 4);
    expect(middle.excerpt, startsWith('…'));
    expect(middle.excerpt, endsWith('…'));
    expect(middle.excerpt.length, ChatMessageSearch.maximumExcerptLength + 2);
    expect(_highlights(middle), ['[A]+']);
    expect(middle.isCurrent([answer]), isFalse);
    final last = middle.atOccurrence(2);
    expect(last.excerpt, endsWith('[a]+ end'));
    expect(last.atOccurrence(2), same(last));
    expect(last.atOccurrence(0), same(first));
    expect(first.occurrenceIndex, 0);
    expect(() => first.atOccurrence(-1), throwsRangeError);
    expect(() => first.atOccurrence(3), throwsRangeError);
    expect(() => last.highlights.clear(), throwsUnsupportedError);
  });

  test('joined emoji and combining marks count once per visible highlight', () {
    const family = '👩‍👩‍👧‍👦';
    final text = 'İ $family e\u0301 $family E\u0301';
    final women = ChatMessageSearch.find([_answer(text)], '👩').single;
    expect(women.occurrenceCount, 2);
    final second = women.atOccurrence(1);
    expect(second.matchStart, text.lastIndexOf(family));
    expect(second.matchEnd, second.matchStart + '👩'.length);
    expect(_highlights(second), [family, family]);

    final accents = ChatMessageSearch.find([_answer(text)], 'e').single;
    expect(accents.occurrenceCount, 2);
    expect(_highlights(accents.atOccurrence(1)), ['e\u0301', 'E\u0301']);
  });

  test('repeated hits retain alignment across clipped excerpt boundaries', () {
    final match = ChatMessageSearch.find([_answer('x' * 700)], 'xxxxxxx')
        .single
        .atOccurrence(20);
    expect(match.matchStart, 140);
    // A leading ellipsis and 60 units of context precede the selected hit.
    expect(match.highlights.map((range) => range.start), contains(61));
    expect(_highlights(match), everyElement('xxxxxxx'));
    final dots = ChatMessageSearch.find(
      [_answer('…${'x' * 300}…${'x' * 300}')],
      '…',
    ).single.atOccurrence(1);
    expect(_highlights(dots), ['…']);
  });

  test('long queries prioritize the selected hit within a bounded excerpt', () {
    for (final length in [220, 300]) {
      final query = 'q' * length;
      final match = ChatMessageSearch.find(
        [_answer('$query ${'x' * 300} $query end')],
        query,
      ).single.atOccurrence(1);
      expect(match.matchEnd - match.matchStart, length);
      expect(match.excerpt.length, lessThanOrEqualTo(242));
      expect(_highlights(match), ['q' * (length > 240 ? 240 : length)]);
    }
  });

  test('assistant search hides tool calls and uses normalized citation offsets',
      () {
    const hidden = '<details type="tool_calls">hidden-tool</details>';
    const raw = '$hidden【1†source】\r\nNeedle [2](https://example.org) Needle';
    const visible = '[1]\nNeedle [2] Needle';
    final answer = _answer(raw);
    final question = Message(role: 'user', content: raw);
    expect(chatSearchText(answer), visible);
    expect(chatSearchText(question), raw);
    expect(chatSearchText(_answer('  plain text  ')), '  plain text  ');
    expect(chatSearchText(_answer('`[2](https://example.org)`')),
        '`[2](https://example.org)`');
    for (final query in ['hidden-tool', 'source', 'example.org']) {
      final match = ChatMessageSearch.find([answer, question], query).single;
      expect(match.messageIndex, 1);
      expect(match.text, raw);
    }
    final match =
        ChatMessageSearch.find([answer], 'needle').single.atOccurrence(1);
    expect(match.text, visible);
    expect(match.excerpt, visible);
    expect(match.matchStart, visible.lastIndexOf('Needle'));
    expect(match.matchEnd, visible.length);
    expect(_highlights(match), ['Needle', 'Needle']);
    expect(answer.content, raw);
    answer.content = raw.replaceFirst('hidden-tool', 'updated');
    expect(chatSearchText(answer), visible);
    expect(match.isCurrent([answer]), isFalse);
  });

  test('sheet cache reuses only unchanged messages, including during streaming',
      () {
    final cache = ChatMessageSearchCache();
    final question = Message(role: 'user', content: 'Needle?');
    final answer = _answer('Streaming');
    final messages = [question, answer];
    final initial = cache.find(messages, 'needle');
    expect(() => initial.clear(), throwsUnsupportedError);
    answer.content += ' needle';
    final next = cache.find(messages, 'needle');
    expect(next.first, same(initial.single));
    expect(next.last.messageIndex, 1);
    answer.content += ' needle';
    final streamed = cache.find(messages.toList(), 'needle');
    expect(streamed.first, same(initial.single));
    expect(streamed.last, isNot(same(next.last)));
    expect(streamed.last.occurrenceCount, 2);
    expect(next.last.occurrenceCount, 1);
    expect(next.last.isCurrent(messages), isFalse);
    messages[1] = Message.fromJson(answer.toJson());
    final reloaded = cache.find(messages, 'needle');
    expect(reloaded.last, isNot(same(streamed.last)));
    expect(streamed.last.isCurrent(messages), isFalse);
    final shifted = cache.find(messages.reversed, 'needle');
    expect(shifted.last, isNot(same(initial.single)));
    expect(shifted.last.messageIndex, 1);
    expect(shifted.first.messageIndex, 0);
    expect(cache.find([question], 'needle'), hasLength(1));
    expect(cache.find([], 'needle'), isEmpty);
  });

  test('filter and query changes retire cache entries without reordering', () {
    final messages = [
      Message(role: 'user', content: 'Needle?'),
      _answer('Needle answer'),
    ];
    final cache = ChatMessageSearchCache();
    final initial = cache.find(messages, 'needle');
    final filtered =
        cache.find(messages, 'needle', filter: ChatMessageSearchFilter.answers);
    expect(filtered.single.messageIndex, 1);
    expect(filtered.single, isNot(same(initial.last)));
    expect(cache.find(messages, 'answer').single.matchStart, 7);
    expect(cache.find(messages, '  '), isEmpty);
    final restored = cache.find(messages, 'needle');
    expect(restored.first, isNot(same(initial.first)));
    expect(restored.map((match) => match.messageIndex), [0, 1]);
    final selection = ChatSearchSelection(
        query: 'needle',
        filter: ChatMessageSearchFilter.all,
        match: restored.first);
    expect(selection.newestFirst, isFalse);
    final reverse = ChatSearchSelection(
        query: 'needle',
        filter: ChatMessageSearchFilter.all,
        match: restored.last,
        newestFirst: true);
    expect(reverse.newestFirst, isTrue);
  });
}
