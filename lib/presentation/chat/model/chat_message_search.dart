import 'dart:math' as math;

import 'package:domain/chat/entities/message.dart';
import 'package:flutter/widgets.dart' show CharacterRange, TextRange;

import 'chat_citation.dart';

enum ChatMessageSearchFilter { all, questions, answers }

/// Match the answer shown in chat, without exposing tool call details in a
/// search snippet. Questions and ordinary text keep their original offsets.
String chatSearchText(Message message) {
  final text = message.content;
  if (message.role == 'assistant' &&
      (text.contains('<details') ||
          text.contains('【') ||
          text.contains('](') ||
          text.contains('\r\n'))) {
    return ChatCitationParser.normalizeMarkdown(text);
  }
  return text;
}

class ChatSearchSelection {
  const ChatSearchSelection({
    required this.query,
    required this.filter,
    required this.match,
    this.newestFirst = false,
  });

  final String query;
  final ChatMessageSearchFilter filter;
  final ChatMessageSearchMatch match;
  final bool newestFirst;
}

/// Searches the text already loaded for a conversation without changing it.
class ChatMessageSearch {
  static const int maximumExcerptLength = 240;
  static const int _leadingContextLength = 60;

  static List<ChatMessageSearchMatch> find(
    Iterable<Message> messages,
    String query, {
    ChatMessageSearchFilter filter = ChatMessageSearchFilter.all,
  }) =>
      ChatMessageSearchCache().find(messages, query, filter: filter);
}

/// Owned by one search sheet. Cache misses as well as hits, so a streaming
/// update only needs to re-search the changed messages.
class ChatMessageSearchCache {
  String? _query;
  ChatMessageSearchFilter? _filter;
  RegExp? _pattern;
  final _entries = <_MessageSearch?>[];

  List<ChatMessageSearchMatch> find(
    Iterable<Message> messages,
    String query, {
    ChatMessageSearchFilter filter = ChatMessageSearchFilter.all,
  }) {
    if (_query != query || _filter != filter) {
      _entries.clear();
      _query = query;
      _filter = filter;
      final text = query.trim();
      // Lowercasing a separate copy can change UTF-16 offsets (e.g. dotted I).
      _pattern = text.isEmpty
          ? null
          : RegExp(RegExp.escape(text), caseSensitive: false, unicode: true);
    }
    final pattern = _pattern;
    if (pattern == null) return const [];
    final results = <ChatMessageSearchMatch>[];
    var index = 0;
    for (final message in messages) {
      final includeRole = switch (filter) {
        ChatMessageSearchFilter.all => true,
        ChatMessageSearchFilter.questions => message.role == 'user',
        ChatMessageSearchFilter.answers => message.role == 'assistant',
      };
      if (index == _entries.length) _entries.add(null);
      if (includeRole) {
        var entry = _entries[index];
        if (entry == null || !entry.isCurrent(message)) {
          entry = _MessageSearch(message, index, pattern);
          _entries[index] = entry;
        }
        final match = entry.first;
        if (match != null) results.add(match);
      } else {
        _entries[index] = null;
      }
      index++;
    }
    _entries.length = index;
    return List.unmodifiable(results);
  }
}

/// All occurrences share the same immutable raw and searchable text snapshots.
class _MessageSearch {
  _MessageSearch(this.message, this.index, this.pattern)
      : raw = message.content,
        text = chatSearchText(message);

  final Message message;
  final int index;
  final RegExp pattern;
  final String raw;
  final String text;

  // Reloads can reuse IDs, and streaming can change a message in place.
  bool isCurrent(Message other) =>
      identical(message, other) && raw == other.content;

  late final ChatMessageSearchMatch? first = _first();
  late final List<TextRange> occurrences =
      _occurrences().toList(growable: false);

  ChatMessageSearchMatch? _first() {
    final hit = pattern.firstMatch(text);
    if (hit == null) return null;
    return ChatMessageSearchMatch._(this, 0, hit.start, hit.end);
  }

  Iterable<TextRange> _occurrences() sync* {
    var visibleEnd = 0;
    for (final hit in pattern.allMatches(text)) {
      // Repeated symbols within one joined emoji share a single highlight.
      if (hit.end <= visibleEnd) continue;
      final range = CharacterRange.at(text, hit.start, hit.end);
      visibleEnd = text.length - range.stringAfterLength;
      yield TextRange(start: hit.start, end: hit.end);
    }
  }
}

/// One result per message. Additional hits are indexed only when requested.
class ChatMessageSearchMatch {
  ChatMessageSearchMatch._(
      this._source, this.occurrenceIndex, this.matchStart, this.matchEnd);

  final _MessageSearch _source;
  int get messageIndex => _source.index;
  String get messageId => _source.message.id;
  String get role => _source.message.role;
  String get text => _source.text;
  RegExp get pattern => _source.pattern;

  /// UTF-16 offsets into [text], independent of the excerpt and its ellipses.
  final int matchStart;
  final int matchEnd;
  final int occurrenceIndex;
  int get occurrenceCount => _source.occurrences.length;

  ChatMessageSearchMatch atOccurrence(int index) {
    if (index == occurrenceIndex) return this;
    if (index == 0) return _source.first!;
    final hit = _source.occurrences[index];
    return ChatMessageSearchMatch._(_source, index, hit.start, hit.end);
  }

  bool isCurrent(List<Message> messages) =>
      messageIndex < messages.length &&
      _source.isCurrent(messages[messageIndex]);

  late final CharacterRange _window = _excerptWindow();
  late final String excerpt = '${_window.stringBeforeLength > 0 ? '…' : ''}'
      '${_window.current}'
      '${_window.stringAfterLength > 0 ? '…' : ''}';
  late final List<TextRange> highlights = List.unmodifiable(_highlights());
  int get excerptMatchStart =>
      matchStart -
      _window.stringBeforeLength +
      (_window.stringBeforeLength == 0 ? 0 : 1);

  CharacterRange _excerptWindow() {
    const limit = ChatMessageSearch.maximumExcerptLength;
    final leading = math.min(ChatMessageSearch._leadingContextLength,
        math.max(0, limit - (matchEnd - matchStart)));
    final start = math.max(0, matchStart - leading);
    return CharacterRange.at(text, start, math.min(text.length, start + limit));
  }

  Iterable<TextRange> _highlights() sync* {
    // Search only the visible text. The ellipses are not part of the message.
    final window = _window.current;
    final base = _window.stringBeforeLength;
    final offset = base > 0 ? 1 : 0;
    // Starting in the middle of a repeated literal can shift all matches.
    // Anchor on the first complete occurrence inside this excerpt.
    var startAt = matchStart;
    if (occurrenceIndex > 0) {
      final hits = _source.occurrences;
      for (var i = occurrenceIndex - 1; i >= 0 && hits[i].start >= base; i--) {
        startAt = hits[i].start;
      }
    }
    var previousEnd = 0;
    for (final hit in pattern.allMatches(window, startAt - base)) {
      final range = CharacterRange.at(window, hit.start, hit.end);
      final start = math.max(previousEnd, range.stringBeforeLength);
      final end = window.length - range.stringAfterLength;
      // A single emoji can include multiple occurrences of the same symbol.
      if (end <= start) continue;
      yield TextRange(start: offset + start, end: offset + end);
      previousEnd = end;
    }
    if (previousEnd == 0) {
      // The query itself extends past the excerpt boundary.
      final range = CharacterRange.at(window, matchStart - base, window.length);
      yield TextRange(
        start: offset + range.stringBeforeLength,
        end: offset + window.length,
      );
    }
  }
}
