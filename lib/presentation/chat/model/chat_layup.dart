import '../../tools/model/layup_sequence_model.dart';

class ChatLayup {
  const ChatLayup._(this.notation, this.angles, this.thickness);

  final String notation;
  final List<double> angles;
  final ({String value, String unit})? thickness;
}

const _maxScanLength = 20000;
const _maxPreviews = 3;
const _maxPlies = 512;

final _candidate = RegExp(
  r'(?<left>\\left[ \t]*)?\[(?<angles>[^\[\]\r\n]{1,160}?)'
  r'(?<right>\\right[ \t]*)?\](?<suffix>'
  r'[ \t]*_(?:\{[0-9sS \t]{1,12}\}|[0-9sS]{1,10})'
  r'|[ \t]*[0-9₀₁₂₃₄₅₆₇₈₉]{0,3}[ \t]*[sSₛ][0-9₀₁₂₃₄₅₆₇₈₉]{0,3}(?![\w₀₁₂₃₄₅₆₇₈₉])'
  r'|[0-9₀₁₂₃₄₅₆₇₈₉]{1,10})?',
);
final _angle =
    RegExp(r'^([+\-±∓]?)\s*(\d{1,3}(?:\.\d{1,8})?|\.\d{1,8})(\s*°)?$');
final _suffix = RegExp(r'^(?:(\d{1,3})?(s)(\d{1,3})?|(\d{1,3}))?$');
final _cue = RegExp(
  r'\b(?:lay[ -]?ups?|stacking[ \t]+sequences?|ply[ \t]+(?:angles|orientations))\b|铺层|鋪層|叠层|疊層',
  caseSensitive: false,
);
final _inlineCue = RegExp(
  '(?:${_cue.pattern})'
  r'(?:[ \t]+(?:is|are|would[ \t]+be|[a-z0-9]))?[ \t:：*_]*$',
  caseSensitive: false,
);
final _nonSentence = RegExp(r'[.!?。！？\r\n]');
final _attachedBefore = RegExp(r'[\w/\\\[\]`]$');
final _attachedAfter = RegExp(r'^[\w/\\\[\]{}^`]');
final _linkedTarget = RegExp(
  r'^[ \t]*(?:\([ \t]*<?(?:https?://|www\.|[/#])|\[[^\[\]/\r\n]*\])',
  caseSensitive: false,
);
final _mathContinuation =
    RegExp(r'^[ \t]*(?:\*(?:[ \t]+(?=[\w\[(])|(?=[\d\[(]))|[×÷])');
final _repeatRange =
    RegExp(r'^[ \t]*(?:[-–—]|\.{2,}|to\b)[ \t]*\d', caseSensitive: false);
final _unparsedSuffix = RegExp(
  r'^[ \t]+(?:[_^]|[0-9₀₁₂₃₄₅₆₇₈₉]+[ \t]*[sₛ](?!\w))',
  caseSensitive: false,
);

// Mask Markdown regions that commonly contain literal examples or citations.
final _excluded = RegExp(
  r'^[ \t]{0,3}(`{3,}|~{3,})[^\r\n]*(?:\r?\n|$)[\s\S]*?'
  r'(?:^[ \t]{0,3}\1[ \t]*(?:\r?\n|$)|(?![\s\S]))'
  r'|^[ \t]{0,3}>[^\r\n]*'
  r'|^[ \t]{4,}[^\r\n]*|^\t[^\r\n]*'
  r'|(`+)((?:(?!\r?\n[ \t]*\r?\n)[\s\S])*?)\2'
  r'|(?:https?://|www\.)[^\s<>]+',
  multiLine: true,
  caseSensitive: false,
);
final _maskedChar = RegExp(r'[^\r\n]');

const _thicknessValue = r'(\d{1,6}(?:\.\d{1,8})?|\.\d{1,8})';
const _thicknessUnit = r'(mm|cm|µm|μm|um|m|in)';
final _labeledThickness = RegExp(
  r'^[ \t]*[,;]?[ \t]*(?:with[ \t]+)?(?:a[ \t]+)?(?:uniform[ \t]+)?'
  r'(?:per[- ]ply|ply)[ \t]+thickness[ \t]*(?:of[ \t]+|[:=][ \t]*)'
  '$_thicknessValue[ \\t]*$_thicknessUnit',
  caseSensitive: false,
);
final _thicknessPerPly = RegExp(
  r'^[ \t]*[,;]?[ \t]*(?:with[ \t]+)?'
  '$_thicknessValue[ \\t]*$_thicknessUnit'
  r'[ \t]+(?:per[ \t]+ply|for[ \t]+each[ \t]+ply)',
  caseSensitive: false,
);
final _thicknessEnd = RegExp(r'^[ \t]*(?:$|[.;!?,)\]\r\n])');
final _thicknessAlternative = RegExp(
  r'^[ \t,]+(?:or\b|to\b|plus\b|minus\b|between\b|and[ \t]+[\d.]|[±+–—-]|\d|\.\d)',
  caseSensitive: false,
);

/// Finds short, explicit stacking sequences and keeps their written ply order.
List<ChatLayup> findChatLayups(String content) {
  final truncated = content.length > _maxScanLength;
  final input = truncated ? content.substring(0, _maxScanLength) : content;
  final text = input.replaceAllMapped(_excluded, (match) {
    final snippet = match[3];
    if (snippet != null && _isInlineLayup(input, match, snippet)) {
      final padding = ' ' * match[2]!.length;
      return '$padding$snippet$padding';
    }
    return match[0]!.replaceAll(_maskedChar, ' ');
  });
  final previews = <ChatLayup>[];
  final seen = <String>{};
  for (final match in _candidate.allMatches(text)) {
    if (truncated && match.end == text.length) break;
    final left =
        text.substring(match.start > 100 ? match.start - 100 : 0, match.start);
    final nextEnd =
        match.end + 100 < text.length ? match.end + 100 : text.length;
    final right = text.substring(match.end, nextEnd);
    final rawRight = input.substring(match.end, nextEnd);
    final suffix = _normalizeSuffix(match.namedGroup('suffix') ?? '');
    if (_attachedBefore.hasMatch(left) ||
        _attachedAfter.hasMatch(right) ||
        _linkedTarget.hasMatch(rawRight) ||
        _mathContinuation.hasMatch(right) ||
        (suffix.isNotEmpty && _repeatRange.hasMatch(right)) ||
        (suffix.isEmpty &&
            (rawRight.startsWith('(') || _unparsedSuffix.hasMatch(right))) ||
        (match.namedGroup('left') == null) !=
            (match.namedGroup('right') == null)) {
      continue;
    }
    final repeat = _suffix.firstMatch(suffix);
    if (repeat == null) continue;

    final hasContext = _cue.hasMatch(left.split(_nonSentence).last) ||
        _cue.hasMatch(right.split(_nonSentence).first);
    final base = _parseAngles(match.namedGroup('angles')!);
    if (base == null ||
        (!hasContext && !base.hasAngleMarker && !suffix.contains('s'))) {
      continue;
    }

    // Bound repetition before handing the sequence to the calculator parser.
    final before = int.parse(repeat.group(1) ?? repeat.group(4) ?? '1');
    final after = int.parse(repeat.group(3) ?? '1');
    final mirror = repeat.group(2) == 's' ? 2 : 1;
    final count = base.angles.length * before * after * mirror;
    if (count < 1 || count > _maxPlies) continue;

    final sequence = LayupSequence()
      ..value = '[${base.angles.join('/')}]$suffix';
    final angles = sequence.layups;
    if (angles == null || angles.length != count) continue;
    final thickness = _parseThickness(right);
    final identity = (angles.join('/'), thickness).toString();
    if (!seen.add(identity)) continue;
    previews.add(ChatLayup._(
      _latexAngleSymbols(input.substring(match.start, match.end))
          .replaceAll(r'\left', '')
          .replaceAll(r'\right', ''),
      List.unmodifiable(angles),
      thickness,
    ));
    if (previews.length == _maxPreviews) break;
  }
  return previews;
}

bool _isInlineLayup(String input, Match span, String snippet) {
  // Treat code spans as notation only when the whole span is a sequence and
  // nearby prose presents it as one. Keep terminal commands and examples out.
  final inner = snippet.trim();
  final candidate = _candidate.matchAsPrefix(inner);
  if (candidate == null || candidate.end != inner.length) return false;
  if (span.end < input.length && input[span.end] == '`') return false;
  final start = span.start > 100 ? span.start - 100 : 0;
  final prose = input.substring(start, span.start).split(_nonSentence).last;
  return _inlineCue.hasMatch(prose);
}

({List<double> angles, bool hasAngleMarker})? _parseAngles(String notation) {
  final normalized = _latexAngleSymbols(notation)
      .replaceAll('−', '-')
      .replaceAll('+/-', '±')
      .replaceAll('-/+', '∓');
  final angles = <double>[];
  var hasAngleMarker = false;
  for (final token in normalized.split('/')) {
    final match = _angle.firstMatch(token.trim());
    if (match == null) return null;
    final sign = match.group(1)!;
    final value = double.parse(match.group(2)!);
    if (value > 360 || (value == 0 && (sign == '±' || sign == '∓'))) {
      return null;
    }
    hasAngleMarker |= sign == '±' || sign == '∓' || match.group(3) != null;
    angles.add(sign == '-' || sign == '∓' ? -value : value);
    if (sign == '±') angles.add(-value);
    if (sign == '∓') angles.add(value);
  }
  return (angles: angles, hasAngleMarker: hasAngleMarker);
}

String _latexAngleSymbols(String text) => text
    .replaceAll(r'\pm', '±')
    .replaceAll(r'\mp', '∓')
    .replaceAll(r'^\circ', '°')
    .replaceAll(r'^{\circ}', '°');

String _normalizeSuffix(String suffix) {
  const subscripts = '₀₁₂₃₄₅₆₇₈₉';
  var normalized = suffix.trim().toLowerCase().replaceAll('ₛ', 's');
  for (var index = 0; index < subscripts.length; index++) {
    normalized = normalized.replaceAll(subscripts[index], '$index');
  }
  return normalized.replaceAll(RegExp(r'[_{} \t]'), '');
}

({String value, String unit})? _parseThickness(String following) {
  final match = _labeledThickness.firstMatch(following) ??
      _thicknessPerPly.firstMatch(following);
  if (match == null) return null;
  final trailing = following.substring(match.end);
  if (!_thicknessEnd.hasMatch(trailing) ||
      _thicknessAlternative.hasMatch(trailing)) {
    return null;
  }
  final value = match.group(1)!;
  if (double.parse(value) <= 0) return null;
  return (value: value, unit: match.group(2)!);
}
