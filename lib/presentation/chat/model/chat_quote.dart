/// Plain Markdown keeps the quote readable in the composer, history, exports
/// and the prompt sent to the model, including on other clients.
String chatBlockquote(String text) => text
    .replaceAll(RegExp(r'\r\n?'), '\n')
    .split('\n')
    .map((line) => line.isEmpty ? '>' : '> $line')
    .join('\n');

final _quoteLine = RegExp(r'>(?: [^\r\n]*)?\r?\n');

/// Keep short blocks editable inline. Four or more lines, or a long
/// paragraph, would otherwise push the actual reply out of the editor.
bool isLongChatQuote(String text) =>
    text.length > 120 || '\n'.allMatches(text.trimRight()).length >= 3;

/// Length of complete leading blocks inserted by quoteAnswer. A draft may
/// contain only the quote while the user is still composing their reply.
int chatDraftQuoteLength(String text) => _readQuotePrefix(text);

/// UTF-16 offsets in the original editor text, including the blank line
/// separating each complete block from the next block or the reply.
List<({int start, int end})> chatQuoteRanges(String text) {
  final ranges = <({int start, int end})>[];
  _readQuotePrefix(text, ranges: ranges);
  return ranges;
}

/// Keep separate sources distinct from paragraphs inside a single quote.
({List<String> blocks, String reply}) splitChatQuoteBlocks(String text) {
  final ranges = chatQuoteRanges(text);
  return (
    blocks: [
      for (final range in ranges)
        chatQuoteBody(text.substring(range.start, range.end)),
    ],
    reply: text.substring(ranges.lastOrNull?.end ?? 0),
  );
}

// The editor also needs just the prefix length on every keystroke.
int _readQuotePrefix(String text, {List<({int start, int end})>? ranges}) {
  var start = 0;
  while (text.startsWith('>', start)) {
    var end = start;
    var hasText = false;
    while (true) {
      final line = _quoteLine.matchAsPrefix(text, end);
      if (line == null) break;
      if (text.startsWith('> ', end)) hasText = true;
      end = line.end;
    }
    // Never remove a partial block, a comparison or an adjacent line of prose.
    if (!hasText) break;
    if (text.startsWith('\n', end)) {
      end += 1;
    } else if (text.startsWith('\r\n', end)) {
      end += 2;
    } else {
      break;
    }
    ranges?.add((start: start, end: end));
    start = end;
  }
  return start;
}

/// Remove a single Markdown quote level for display only. Leave whitespace
/// inside the source (including indentation in code) untouched.
String chatQuoteBody(String prefix) => prefix
    .replaceAll('\r\n', '\n')
    .replaceFirst(RegExp(r'\n\n$'), '')
    .replaceAll(RegExp(r'^> ?', multiLine: true), '');

/// Only style leading quote blocks separated from the reply by a blank line.
({String quote, String reply})? splitChatReply(String text) {
  final end = chatDraftQuoteLength(text);
  if (end == 0 || end == text.length) return null;
  return (
    quote: chatQuoteBody(text.substring(0, end)),
    reply: text.substring(end)
  );
}
