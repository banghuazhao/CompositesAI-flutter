import 'chat_citation.dart';

enum ChatBlockKind { prose, heading, quotation, code, formula }

/// A display block retains its source. The outline and the visible headings
/// always come from the same pass, even when two sections have the same name.
class ChatAnswerBlock {
  const ChatAnswerBlock(
    this.kind,
    this.text, {
    this.level = 0,
    this.language = '',
    this.closed = true,
  });

  final ChatBlockKind kind;
  final String text;
  final int level;
  final String language;
  final bool closed;

  // gpt_markdown converts dollar delimited math before parsing inline code,
  // and skips dollar math entirely when the answer also uses \( ... \).
  // Protect literal code, escaped dollars and prices such as "$10 to $20".
  static final _mathOrLiteral = RegExp(
    r'`[^`\n]*`|\\\$|(?<!\\)\$\$(.+?)(?<!\\)\$\$|'
    r'(?<![\\$])\$(?![\s$])((?:\\[^\n]|[^\n\\$`])+?)(?<!\s)\$(?![\d$])',
    dotAll: true,
  );

  String get displayMarkdown {
    if (!text.contains(r'$') ||
        kind == ChatBlockKind.code ||
        kind == ChatBlockKind.formula) {
      return text;
    }
    return text.replaceAllMapped(_mathOrLiteral, (match) {
      if (match[1] != null) return '\\[${match[1]}\\]';
      if (match[2] != null) return '\\(${match[2]}\\)';
      return match[0] == r'\$' ? r'$' : match[0]!;
    });
  }

  String get title => text
      .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]+\)'), (m) => m[1]!)
      .replaceAll(RegExp(r'\*\*|__|`'), '')
      .trim();
}

/// Split only the blocks that need independent layout or navigation.
/// Lists, tables, links and inline formatting stay with the Markdown renderer.
class ChatAnswerDocument {
  ChatAnswerDocument._(this.markdown, this.blocks);

  final String markdown;
  final List<ChatAnswerBlock> blocks;
  static final _heading = RegExp(r'^ {0,3}(#{1,6})[ \t]+(\S.*)$');
  static final _fence = RegExp(r'^ {0,3}(`{3,}|~{3,})(.*)$');
  static final _quote = RegExp(r'^ {0,3}> ?');
  static final _closingHashes = RegExp(r'[ \t]+#+[ \t]*$');

  factory ChatAnswerDocument.parse(String markdown) {
    final lines = ChatCitationParser.normalizeMarkdown(markdown)
        .replaceAll('\r', '\n')
        .split('\n');
    final blocks = <ChatAnswerBlock>[];
    var start = 0;
    void flush(int end) {
      if (end <= start) return;
      final prose = lines.sublist(start, end).join('\n').trim();
      if (prose.isNotEmpty) {
        blocks.add(ChatAnswerBlock(ChatBlockKind.prose, prose));
      }
    }

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final fence = _fence.firstMatch(line);
      final heading = _heading.firstMatch(line);
      if (fence != null &&
          !(fence[1]!.startsWith('`') && fence[2]!.contains('`'))) {
        flush(i);
        final marker = fence[1]!;
        final begin = ++i;
        while (i < lines.length) {
          final candidate = lines[i].trim();
          if (candidate.startsWith(marker) &&
              candidate.runes.every((r) => r == marker.codeUnitAt(0))) {
            break;
          }
          i++;
        }
        final closed = i < lines.length;
        final code = lines.sublist(begin, i).join('\n');
        blocks.add(ChatAnswerBlock(
            ChatBlockKind.code, closed && i > begin ? '$code\n' : code,
            language: fence[2]!.trim(), closed: closed));
      } else if (heading != null) {
        flush(i);
        blocks.add(ChatAnswerBlock(ChatBlockKind.heading,
            heading[2]!.replaceFirst(_closingHashes, '').trimRight(),
            level: heading[1]!.length));
      } else if (_quote.hasMatch(line)) {
        flush(i);
        final body = <String>[line.replaceFirst(_quote, '')];
        while (i + 1 < lines.length && _quote.hasMatch(lines[i + 1])) {
          body.add(lines[++i].replaceFirst(_quote, ''));
        }
        blocks.add(ChatAnswerBlock(ChatBlockKind.quotation, body.join('\n')));
      } else {
        final trimmed = line.trim();
        final end = trimmed.startsWith(r'$$')
            ? r'$$'
            : trimmed.startsWith(r'\[')
                ? r'\]'
                : null;
        if (end == null) continue;
        // Only lift a standalone formula. Mixed prose uses inline Markdown.
        var last = i;
        var closing = trimmed.indexOf(end, 2);
        while (closing < 0 && last + 1 < lines.length) {
          if (_fence.hasMatch(lines[last + 1]) ||
              _heading.hasMatch(lines[last + 1]) ||
              lines[last + 1].trimLeft().startsWith(r'\[')) {
            break;
          }
          closing = lines[++last].trim().indexOf(end);
        }
        if (closing < 0 || closing + 2 != lines[last].trim().length) continue;
        flush(i);
        final equation = lines.sublist(i, last + 1).join('\n').trim();
        blocks.add(ChatAnswerBlock(ChatBlockKind.formula,
            equation.substring(2, equation.length - 2).trim()));
        i = last;
      }
      start = i + 1;
    }
    flush(lines.length);
    return ChatAnswerDocument._(markdown, List.unmodifiable(blocks));
  }
}
