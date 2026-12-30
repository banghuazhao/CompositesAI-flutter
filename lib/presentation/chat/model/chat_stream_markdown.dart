// A streaming frame is disposable. Never persist this preview or use it for copy.
// Above these limits leave ambiguous syntax alone, especially a distant opening
// fence that may still own the final line.
const _maxSource = 65536;
const _maxTail = 2048;

final _fences = RegExp(r'^([ \t]*)(`{3,}|~{3,})(.*)$', multiLine: true);
final _paragraphBreak = RegExp(r'\n[ \t]*\r?\n');
final _displayStart = RegExp(r'^[ \t]*(\$\$|\\\[)', multiLine: true);
final _tableHeader = RegExp(r'^\s*\|(?:[^|\n]+\|){2,}\s*$');
final _divider = RegExp(r'^\s*\|[ \t:|-]*$');
final _tokens = RegExp(
  r'\\.|`+|\*{2,}|\$+|\[([^\[\]`]+)\]\(([^()`\s]*)\)?',
);
final _word = RegExp(r'[a-zA-Z0-9_]');
final _operand = RegExp(r'(?:[\d)\]]|\b[A-Za-z])\s*$');
final _mathStart = RegExp(r'\\[a-zA-Z]|[a-zA-Zα-ωΑ-Ω](?:$|[_^{]|\s*[=+\-*/])');
final _numericLabel = RegExp(r'^[\d/±+°.\-\s]+$');

/// Make just the unfinished tail readable while tokens are arriving. Complete
/// Markdown, including the real close state of a fenced code block, passes
/// directly through to ChatAnswerDocument.
String streamingMarkdown(String source) {
  if (source.isEmpty || source.length > _maxSource) return source;
  final lineStart = source.lastIndexOf('\n') + 1;
  if (source.length - lineStart > _maxTail) return source;

  var start = 0;
  if (source.contains('```') || source.contains('~~~')) {
    String? fence;
    for (final match in _fences.allMatches(source)) {
      final marker = match[2]!;
      if (fence != null) {
        if (marker.startsWith(fence) && match[3]!.trim().isEmpty) {
          fence = null;
          start = match.end;
        }
      } else if (match[1]!.length <= 3 &&
          !match[1]!.contains('\t') &&
          !(marker.startsWith('`') && match[3]!.contains('`'))) {
        fence = marker;
      }
    }
    if (fence != null || start > lineStart) return source;
  }

  if (source.length - start > _maxTail) {
    start = source.indexOf('\n', source.length - _maxTail) + 1;
    if (start == 0) return source;
  }
  final tail = source.substring(start);
  // A multi-line equation is kept out of the TeX parser until it closes.
  var through = 0;
  for (final match in _displayStart.allMatches(tail)) {
    if (match.start < through) continue;
    final close = match[1] == r'$$' ? r'$$' : r'\]';
    // A line starting with $$ can close math introduced mid-sentence.
    if (close == r'$$' &&
        tail.substring(through, match.start).contains(close)) {
      return source;
    }
    final end = tail.indexOf(close, match.end);
    if (end < 0) {
      if (tail.contains(_paragraphBreak, match.end) ||
          (match[1] == r'\[' && tail.contains(']', match.end))) {
        break;
      }
      return '${source.substring(0, start + match.end - 2)}…';
    }
    through = end + 2;
  }
  if (start + through > lineStart) return source;

  final line = source.substring(lineStart);
  if (line.startsWith('    ') || line.startsWith('\t')) return source;
  if (_divider.hasMatch(line) && lineStart > start) {
    final header = source.substring(start, lineStart - 1).split('\n').last;
    if (_tableHeader.hasMatch(header) &&
        !_divider.hasMatch(header) &&
        (!line.trimRight().endsWith('|') ||
            '|'.allMatches(line).length < '|'.allMatches(header).length)) {
      return source.substring(0, lineStart);
    }
  }

  final preview = _inlinePreview(line);
  return preview == line ? source : source.substring(0, lineStart) + preview;
}

String _inlinePreview(String line) {
  var bold = false;
  int? open;
  String? close;
  var preview = line;
  for (final match in _tokens.allMatches(line)) {
    final token = match[0]!;
    if (close != null) {
      if (token == close) {
        open = null;
        close = null;
      }
      continue;
    }
    if (token.startsWith('`')) {
      if (token.length > 2) return line;
      open = match.start;
      close = token;
    } else if (token == r'\(' || token == r'\[' || token == r'$$') {
      if (token == r'\[' &&
          line.contains(']', match.end) &&
          !line.contains(r'\]', match.end)) {
        return line;
      }
      open = match.start;
      close = switch (token) {
        r'\(' => r'\)',
        r'\[' => r'\]',
        _ => token,
      };
    } else if (token == r'$' &&
        _mathStart.matchAsPrefix(line, match.end) != null) {
      open = match.start;
      close = token;
    } else if (token == '**') {
      if (bold) {
        bold = false;
      } else if (match.start == 0 || !_word.hasMatch(line[match.start - 1])) {
        if (match.end < line.length &&
            int.tryParse(line[match.end]) != null &&
            _operand.hasMatch(line.substring(0, match.start))) {
          continue;
        }
        if (match.end == line.length) {
          final prefix = line.substring(0, match.start);
          if (prefix.isEmpty) return prefix;
          return _operand.hasMatch(prefix) || prefix.trimRight() == prefix
              ? line
              : prefix;
        }
        bold = line[match.end].trim().isNotEmpty;
      }
    } else if (match[2] != null &&
        match.end == line.length &&
        !token.endsWith(')')) {
      final url = match[2]!.toLowerCase();
      if (url.startsWith('https://') ||
          url.startsWith('http://') ||
          'https://'.startsWith(url) ||
          'http://'.startsWith(url)) {
        final label = match[1]!;
        preview = line.substring(0, match.start) +
            (_numericLabel.hasMatch(label) ? '[$label]' : label);
      }
    }
  }

  if (open != null && close != null) {
    if (close.startsWith('`')) {
      preview = open + close.length == line.length
          ? line.substring(0, open)
          : line + close;
    } else {
      preview = '${line.substring(0, open)}…';
    }
  }
  if (bold) {
    final end = preview.trimRight().length;
    preview =
        preview.replaceRange(end, end, preview.endsWith('*') ? '*' : '**');
  }
  return preview;
}
