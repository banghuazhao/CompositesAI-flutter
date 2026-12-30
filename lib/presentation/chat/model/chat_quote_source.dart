import 'package:domain/chat/entities/message.dart';

import 'chat_citation.dart';
import 'chat_quote.dart';

/// Resolve a displayed quote against the current conversation path only.
/// [beforeIndex] excludes the reply itself and can equal [messages.length]
/// when the quote is still in the composer.
int? chatQuoteSourceIndex(
  List<Message> messages, {
  required int beforeIndex,
  required String quote,
}) {
  if (beforeIndex <= 0 || beforeIndex > messages.length) return null;
  final needle = _lines(quote).trim();
  if (needle.isEmpty) return null;

  final allowExcerpt = _distinctiveExcerpt(needle);
  int? source;
  for (var index = beforeIndex - 1; index >= 0; index--) {
    final message = messages[index];
    if (message.content.length < needle.length) continue;
    final raw = _lines(message.content);
    final String body;
    if (message.role == 'assistant') {
      // Plain answers are common. Only reparse Markdown that can contain
      // citation rewrites or hidden tool output.
      body = raw.contains('【') || raw.contains('](') || raw.contains('<details')
          ? ChatCitationParser.normalizeMarkdown(raw).trim()
          : raw.trim();
      if (body.isEmpty) continue;
    } else if (message.role == 'user') {
      // A swipe can quote the whole question with its original Markdown.
      // For excerpts, echoes of older quotes are never the source.
      body = raw.substring(chatDraftQuoteLength(raw)).trim();
    } else {
      continue;
    }

    if (body != needle && raw.trim() != needle) {
      if (!allowExcerpt || (message.role == 'user' && body.startsWith('> '))) {
        continue;
      }
      final offset = body.indexOf(needle);
      if (offset < 0) continue;
      if (body.indexOf(needle, offset + 1) >= 0) return null;
    }
    if (source != null) return null;
    source = index;
  }
  return source;
}

String _lines(String text) => text.contains('\r')
    ? text.replaceAll('\r\n', '\n').replaceAll('\r', '\n')
    : text;

final _wordCharacter = RegExp(r'(\p{Script=Han})|[\p{L}\p{N}]', unicode: true);

/// Short whole messages are valid, but a selection like "MPa" is weak
/// evidence. Require eight letters/digits, four Han characters or a mix.
bool _distinctiveExcerpt(String text) {
  var weight = 0;
  for (final match in _wordCharacter.allMatches(text)) {
    weight += match[1] == null ? 1 : 2;
    if (weight >= 8) return true;
  }
  return false;
}
