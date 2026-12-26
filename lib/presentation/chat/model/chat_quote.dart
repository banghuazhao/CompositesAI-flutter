/// Plain Markdown keeps the quote readable in the composer, history, exports
/// and the prompt sent to the model, including on other clients.
String chatBlockquote(String text) => text
    .replaceAll(RegExp(r'\r\n?'), '\n')
    .split('\n')
    .map((line) => line.isEmpty ? '>' : '> $line')
    .join('\n');

/// Only style leading quote blocks separated from the reply by a blank line.
({String quote, String reply})? splitChatReply(String text) {
  final quotes = <String>[];
  var start = 0;
  while (text.startsWith('> ', start)) {
    final end = text.indexOf('\n\n', start);
    if (end < 0) break;
    final lines = text.substring(start, end).split('\n');
    if (lines.any((line) => line != '>' && !line.startsWith('> '))) break;
    quotes.add(
        lines.map((line) => line == '>' ? '' : line.substring(2)).join('\n'));
    start = end + 2;
  }
  if (quotes.isEmpty || start == text.length) return null;
  return (quote: quotes.join('\n\n'), reply: text.substring(start));
}
