import 'package:domain/chat/entities/chat_calculator_quantity.dart';

import 'chat_citation.dart';

enum ChatAuditSourceMatch { foundInExcerpt, absentFromExcerpts, noLinkedSource }

class ChatAuditQuantity {
  const ChatAuditQuantity({
    required this.value,
    required this.unit,
    required this.statement,
    required this.matchingSources,
    required this.matchingExcerptIndices,
    this.calculatorQuantity,
  });

  final String value;
  final String unit;
  final ChatAuditStatement statement;
  final List<ChatCitation> matchingSources;
  final Map<int, List<int>> matchingExcerptIndices;
  final ChatCalculatorQuantity? calculatorQuantity;

  ChatAuditSourceMatch get sourceMatch => statement.sources.isEmpty
      ? ChatAuditSourceMatch.noLinkedSource
      : matchingSources.isEmpty
          ? ChatAuditSourceMatch.absentFromExcerpts
          : ChatAuditSourceMatch.foundInExcerpt;
}

class ChatAuditStatement {
  const ChatAuditStatement(this.text, this.sources);

  final String text;
  final List<ChatCitation> sources;
}

class ChatAnswerAudit {
  const ChatAnswerAudit._({
    required this.quantities,
    required this.assumptions,
    required this.assertions,
  });

  final List<ChatAuditQuantity> quantities;
  final List<ChatAuditStatement> assumptions;
  final List<ChatAuditStatement> assertions;

  bool get isEmpty =>
      quantities.isEmpty && assumptions.isEmpty && assertions.isEmpty;

  factory ChatAnswerAudit.analyze({
    required String markdown,
    required List<ChatCitation> citations,
    List<ChatCalculatorQuantity> solverQuantities = const [],
  }) {
    final byNumber = {
      for (final citation in citations) citation.number: citation
    };
    final quotedValues = <int, List<List<_MeasuredValue>>>{};
    final quantities = <ChatAuditQuantity>[];
    final assumptions = <ChatAuditStatement>[];
    final assertions = <ChatAuditStatement>[];
    final seen = <(String, String, String, String)>{};
    for (final segment in _segments(markdown)) {
      final line = segment.text;
      final text = line
          .replaceAll(_marker, '')
          .replaceAll(r'\[', '[')
          .replaceAllMapped(_spaceBeforePunctuation, (match) => match[1]!)
          .trim();
      if (text.isEmpty) continue;

      final sources = _sources(line, byNumber);
      final isAssumption =
          segment.underAssumptions || _assumption.hasMatch(text);
      if (isAssumption) assumptions.add(ChatAuditStatement(text, sources));

      final values = _measurements(line);
      if (values.isEmpty && !isAssumption && _assertion.hasMatch(text)) {
        assertions.add(ChatAuditStatement(text, sources));
      }

      for (var index = 0; index < values.length; index++) {
        final value = values[index];
        final previous = index == 0 ? 0 : values[index - 1].end;
        final next =
            index + 1 < values.length ? values[index + 1].start : line.length;
        final prefix = line.substring(previous, value.start);
        final suffix = line.substring(value.end, next);
        var linked = {
          for (final marker in _forwardReference.allMatches(prefix))
            ..._sources(marker[0]!, byNumber),
          ..._sources(suffix.replaceAll(_forwardReference, ''), byNumber),
        }.toList(growable: false);
        if (linked.isEmpty && index == 0) {
          linked = _sources(prefix, byNumber);
        }
        final dedupeKey = (
          text,
          value.canonicalNumber,
          value.canonicalUnit,
          linked.map((item) => item.number).join(','),
        );
        if (!seen.add(dedupeKey)) continue;
        final excerptMatches = <int, List<int>>{};
        for (final source in linked) {
          final excerpts = quotedValues.putIfAbsent(
            source.number,
            () => source.excerpts
                .map((excerpt) => _measurements(_clean(excerpt)))
                .toList(growable: false),
          );
          final indices = [
            for (final (index, measurements) in excerpts.indexed)
              if (measurements.any(value.hasSameValueAndUnit)) index,
          ];
          if (indices.isNotEmpty) {
            excerptMatches[source.number] = List.unmodifiable(indices);
          }
        }
        quantities.add(ChatAuditQuantity(
          value: value.value,
          unit: value.unit,
          statement: ChatAuditStatement(text, linked),
          matchingSources: [
            for (final source in linked)
              if (excerptMatches.containsKey(source.number)) source,
          ],
          matchingExcerptIndices: Map.unmodifiable(excerptMatches),
          calculatorQuantity: _calculatorMatch(
            value,
            line.substring(previous, value.end),
            solverQuantities,
          ),
        ));
      }
    }
    return ChatAnswerAudit._(
      quantities: List.unmodifiable(quantities),
      assumptions: List.unmodifiable(assumptions),
      assertions: List.unmodifiable(assertions),
    );
  }
}

final _marker = RegExp(r'(?<!\\)\[(\d+)\]');
final _markerSuffix = RegExp(r'(?:[ \t]*\[\d+\])+');
final _forwardReference = RegExp(
  r'(?:\[\d+\][ \t]*)+(?=(?:reports?|reported|indicates?|indicated|found|measured|gives?|shows?|lists?|says?|states?|recorded|describes?|suggests?)\b)'
  r'|\b(?:and|also|while)[ \t]+according[ \t]+to[ \t]+(?:\[\d+\][ \t]*)+',
  caseSensitive: false,
);
final _spaceBeforePunctuation = RegExp(r'[ \t]+([.,:;!?。，：；！？])');
final _lineEnd = RegExp(
  r'[.?!;](?=\s|$)|[。！？；]|,(?=[ \t]+(?:but|however|whereas|while|although|yet)\b)',
  caseSensitive: false,
);
final _markdownHeading = RegExp(r'^\s*#{1,6}\s+');
final _listMarker = RegExp(r'^\s*(?:[-*+]\s+|\d+[.)]\s+)');
final _assumptionHeading = RegExp(
  r'^(?:(?:engineering|model(?:ling|ing)?)\s+)?assumptions?\s*[:：]?$|^(?:假設|假设|模型假定|假定)\s*[:：]?$',
  caseSensitive: false,
);
final _assumption = RegExp(
  r"\b(?:assum(?:e|es|ed|ing|ption|ptions)|neglect(?:s|ed|ing)?|ignored for this calculation|taken as constant)\b|假設|假设|假定|忽略",
  caseSensitive: false,
);
final _referenceHeading = RegExp(
  r'^(?:references|sources|bibliography|参考文献|參考文獻)\s*[:：]?$',
  caseSensitive: false,
);
final _ordinaryHeading = RegExp(
  r'^(?:results?|conclusions?|outputs?|calculations?|recommendations?|verification|結果|结果|結論|结论)\s*[:：]?$',
  caseSensitive: false,
);
final _assertion = RegExp(
  r"\b(?:laminate|lamina|layup|plies|ply|material|matrix|fib(?:er|re)|adhesive|composite)\b.*"
  r"\b(?:is|are|was|were|remains?|fails?|governs?|dominates?|delaminates?|buckles?|exceeds?|satisf(?:ies|y))\b.*"
  r"\b(?:balanced|symmetric|asymmetric|unbalanced|orthotropic|isotropic|quasi.isotropic|fail(?:ure|ed)?|safe|valid|critical|compression|tension|buckling|cracking|criterion|criteria|limit|shear)\b",
  caseSensitive: false,
);

const _mantissa = r'[+\-−]?(?:(?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d+)?|\.\d+)';
const _decimal = '$_mantissa'
    r'(?:[eE][+\-−]?\d+|[ \t]*[×x][ \t]*10[ \t]*\^[ \t]*[+\-−]?\d+)?';
const _fraction = r'[+\-−]?(?:\d+[ \t]+)?\d+[ \t]*[/⁄][ \t]*\d+';
const _number = '(?:$_fraction|$_decimal)';
const _expression = '(?:$_number)(?:[ \\t]*(?:±|–|—|to|-)[ \\t]*(?:$_number))?';
const _unit = r'(?:'
    r'(?:kN|N|kip|lbf)(?:\s*·\s*(?:mm|m|in))?(?:\s*/\s*(?:mm|m|in)(?:\^[23])?)?'
    r'|(?:g|kg|lb|lbf)\s*/\s*(?:cm|mm|m|in|ft)\^[23]'
    r'|(?:mm|cm|μm|µm|um|nm|m|in|ft)(?:\^[23])?'
    r'|(?:1\s*/\s*)?(?:GPa|MPa|kPa|Pa|Msi|ksi|psi|°C|°F)(?:\s*/\s*(?:min|s|h)|\s*·\s*s)?'
    r'|1\s*/\s*(?:mm|in)|°|%|μ(?:ε|strain)|µ(?:ε|strain)|ppm(?:\s*/\s*°[CF])?'
    r')';
final _unitValue = RegExp(
  '(?<![A-Za-z0-9_.,/^+\\-−])($_expression)[ \\t]*($_unit)'
  r'(?![A-Za-z0-9_]|[ \t]*[/^·*])',
);
const _dimensionlessName =
    r"(?:failure\s+index|(?:strength|reserve)\s+(?:ratio|factor)(?:\s+R)?|(?:factor\s+of\s+safety|safety\s+factor)|poisson['’]?s?\s+ratio|ν(?:_?[123]{2})?|FI|失效指数|失效指數|强度比|強度比|安全系数|安全係數)";
final _dimensionless = RegExp(
  '(?<![A-Za-z])($_dimensionlessName)'
  '(?:[ \\t]*[:=：＝][ \\t]*|[ \\t]+(?:(?:is|was|equals?|of)[ \\t]+)?)'
  '($_expression)(?![A-Za-z0-9_/]|[.,]\\d)',
  caseSensitive: false,
);
final _shortProperty = RegExp(r'(?<![A-Za-z])(?:FI)(?![A-Za-z])');
final _continuation = RegExp(
  r'^[ \t]*(?:[/⁄^×*%°]|\d|[xX][ \t]*\d|[+\-−–—±][ \t]*\d|\bto[ \t]+\d)',
);
final _precedingOperator = RegExp(r'[/⁄^×*][ \t]*$');
final _rangeBridge =
    RegExp(r'^(?:to|up[ \t]+to|[–—±-])$', caseSensitive: false);
final _geometry = RegExp(
  r'\b(?:thickness|length|width|height|radius|diameter|span|spacing|displacement|deflection|depth|dimension|chord|gauge)\b|厚度|長度|长度|寬度|宽度|直徑|直径',
  caseSensitive: false,
);
final _engineeringPercent = RegExp(
  r'\b(?:fiber|fibre|resin|volume|void|porosity|strain|strength|stress|modulus|stiffness|mass|fraction|moisture|thickness|temperature|failure|load|elongation|laminate|cure)\b|體積|体积|纖維|纤维|應變|应变|含量|孔隙|強度|强度|固化',
  caseSensitive: false,
);

final _concepts = <String, RegExp>{
  'failure index':
      RegExp(r'\bfailure\s+index\b|\bfi\b|失效指数|失效指數', caseSensitive: false),
  'strength ratio': RegExp(
      r'\b(?:strength|reserve)\s+(?:ratio|factor)\b|强度比|強度比',
      caseSensitive: false),
  'safety factor': RegExp(
      r'\bfactor\s+of\s+safety\b|\bsafety\s+factor\b|安全系数|安全係數',
      caseSensitive: false),
  'poisson ratio': RegExp(r"\bpoisson|ν", caseSensitive: false),
  'stress': RegExp(r'\bstress(?:es)?\b|σ|應力|应力', caseSensitive: false),
  'modulus':
      RegExp(r'\bmodul(?:us|i)\b|\bE[₁₂₃123]\b|模量', caseSensitive: false),
  'strength': RegExp(
      r'\b(?:tensile\s+|compressive\s+|shear\s+)?strength\b|強度|强度',
      caseSensitive: false),
  'thickness': RegExp(r'\bthickness\b|厚度', caseSensitive: false),
  'strain': RegExp(r'\bstrain\b|應變|应变', caseSensitive: false),
};

class _MeasuredValue {
  const _MeasuredValue({
    required this.value,
    required this.unit,
    required this.start,
    required this.end,
    required this.canonicalNumber,
    this.name,
  });
  final String value;
  final String unit;
  final int start;
  final int end;
  final String? name;
  final String canonicalNumber;

  String get canonicalUnit => _canonicalUnit(unit);

  bool hasSameValueAndUnit(_MeasuredValue other) =>
      canonicalNumber == other.canonicalNumber &&
      canonicalUnit == other.canonicalUnit &&
      (unit.isNotEmpty || _hasSharedConcept(name ?? '', other.name ?? ''));
}

List<_MeasuredValue> _measurements(String text) {
  final values = <_MeasuredValue>[];
  for (final match in _unitValue.allMatches(text)) {
    if (_precedingOperator.hasMatch(text.substring(0, match.start))) continue;
    final unit = match[2]!;
    final number = _canonicalNumber(match[1]!);
    if (number == null) continue;
    if ((unit == 'in' || unit == 'm' || unit == 'ft') &&
        !_geometry.hasMatch(text)) {
      continue;
    }
    if (unit == '%' && !_engineeringPercent.hasMatch(text)) continue;
    values.add(_MeasuredValue(
        value: match[1]!,
        unit: unit,
        canonicalNumber: number,
        start: match.start,
        end: match.end));
  }
  for (final match in _dimensionless.allMatches(text)) {
    final name = match[1]!;
    if (name.toLowerCase() == 'fi' && !_shortProperty.hasMatch(name)) continue;
    final number = _canonicalNumber(match[2]!);
    if (number == null || _continuation.hasMatch(text.substring(match.end))) {
      continue;
    }
    if (values
        .any((value) => value.start < match.end && value.end > match.start)) {
      continue;
    }
    values.add(_MeasuredValue(
        value: match[2]!,
        unit: '',
        canonicalNumber: number,
        name: name,
        start: match.start,
        end: match.end));
  }
  values.sort((left, right) => left.start.compareTo(right.start));
  return _combineRanges(text, values);
}

List<_MeasuredValue> _combineRanges(
  String text,
  List<_MeasuredValue> values,
) {
  final merged = <_MeasuredValue>[];
  for (final next in values) {
    final prior = merged.lastOrNull;
    if (prior == null ||
        prior.unit.isEmpty ||
        prior.canonicalUnit != next.canonicalUnit) {
      merged.add(next);
      continue;
    }
    final bridge = text.substring(prior.end, next.start).trim();
    if (!_rangeBridge.hasMatch(bridge)) {
      merged.add(next);
      continue;
    }
    final separator = bridge == '±' ? '±' : '–';
    final value = '${prior.value} $separator ${next.value}';
    final number = _canonicalNumber(value);
    if (number == null) {
      merged.add(next);
      continue;
    }
    merged[merged.length - 1] = _MeasuredValue(
      value: value,
      unit: prior.unit,
      start: prior.start,
      end: next.end,
      canonicalNumber: number,
    );
  }
  return merged;
}

bool _hasSharedConcept(String left, String right) => _concepts.values
    .any((pattern) => pattern.hasMatch(left) && pattern.hasMatch(right));

ChatCalculatorQuantity? _calculatorMatch(
  _MeasuredValue value,
  String statement,
  List<ChatCalculatorQuantity> results,
) {
  final matches = results.where((result) {
    if (_canonicalNumber(result.value.trim()) != value.canonicalNumber ||
        _canonicalUnit(result.unit) != value.canonicalUnit) {
      return false;
    }
    final statementWords = (value.name ?? statement).toLowerCase();
    final label = result.label.toLowerCase().trim();
    return _hasSharedConcept(statementWords, label) ||
        (label.isNotEmpty && statementWords.contains(label));
  });
  // Multiple equal-valued calculator rows may represent different components.
  final candidates = matches.take(2).toList(growable: false);
  return candidates.length == 1 ? candidates.single : null;
}

final _valueParts =
    RegExp('^($_number)(?:[ \\t]*(±|–|—|to|-)[ \\t]*($_number))?\$');
final _decimalParts =
    RegExp(r'^([+\-]?)(\d*)(?:\.(\d+))?(?:[eE]([+\-]?\d+))?$');
final _scientificParts = RegExp(
  '^($_mantissa)[ \\t]*[×x][ \\t]*10[ \\t]*\\^[ \\t]*([+\\-−]?\\d+)\$',
);
final _fractionParts =
    RegExp(r'^([+\-−]?)(?:(\d+)[ \t]+)?(\d+)[ \t]*[/⁄][ \t]*(\d+)$');

String? _canonicalNumber(String raw) {
  final expression = _valueParts.firstMatch(raw.trim());
  if (expression == null) return null;
  final first = _canonicalScalar(expression[1]!);
  if (first == null) return null;
  final second = expression[3];
  if (second == null) return first;
  final end = _canonicalScalar(second);
  if (end == null) return null;
  final range = expression[2] == '±' ? '±' : '–';
  return '$first$range$end';
}

String? _canonicalScalar(String raw) {
  final fraction = _fractionParts.firstMatch(raw);
  if (fraction != null) {
    final denominator = BigInt.parse(fraction[4]!);
    if (denominator == BigInt.zero) return null;
    final whole = BigInt.parse(fraction[2] ?? '0');
    final unsigned = whole * denominator + BigInt.parse(fraction[3]!);
    final numerator =
        fraction[1] == '-' || fraction[1] == '−' ? -unsigned : unsigned;
    final divisor = numerator.gcd(denominator);
    final reducedNumerator = numerator ~/ divisor;
    final reducedDenominator = denominator ~/ divisor;
    var rest = reducedDenominator;
    var scale = 0;
    for (final factor in [BigInt.two, BigInt.from(5)]) {
      var places = 0;
      while (rest % factor == BigInt.zero) {
        rest ~/= factor;
        places++;
      }
      if (places > scale) scale = places;
    }
    if (rest != BigInt.one) return '$reducedNumerator/$reducedDenominator';
    final digits =
        reducedNumerator * BigInt.from(10).pow(scale) ~/ reducedDenominator;
    return _canonicalDecimal('${digits}e-$scale');
  }
  final scientific = _scientificParts.firstMatch(raw);
  return scientific == null
      ? _canonicalDecimal(raw)
      : _canonicalDecimal('${scientific[1]}e${scientific[2]}');
}

String _canonicalDecimal(String raw) {
  final match =
      _decimalParts.firstMatch(raw.replaceAll(',', '').replaceAll('−', '-'));
  if (match == null) return raw;
  final rawExponent = match[4];
  final exponent = rawExponent == null ? 0 : int.tryParse(rawExponent);
  if (exponent == null || exponent.abs() > 100000) return raw;
  final fraction = match[3] ?? '';
  final digits = '${match[2]}$fraction'.replaceFirst(RegExp(r'^0+'), '');
  if (digits.isEmpty) return '0';
  final significant = digits.replaceFirst(RegExp(r'0+$'), '');
  final sign = match[1] == '-' ? '-' : '';
  return '$sign${significant}e${exponent - fraction.length + digits.length - significant.length}';
}

String _canonicalUnit(String unit) => unit
    .replaceAll(RegExp(r'\s+'), '')
    .replaceAll('µ', 'μ')
    .replaceAll('²', '^2')
    .replaceAll('³', '^3')
    .replaceAll('⋅', '·');

List<ChatCitation> _sources(String text, Map<int, ChatCitation> byNumber) {
  final numbers =
      _marker.allMatches(text).map((match) => int.tryParse(match[1]!)).toSet();
  return [
    for (final number in numbers)
      if (byNumber[number] case final citation?) citation,
  ];
}

Iterable<({String text, bool underAssumptions})> _segments(
    String markdown) sync* {
  var assumptionSection = false;
  var referenceSection = false;
  for (final rawLine in _clean(markdown).split('\n')) {
    var line = rawLine.trim();
    if (line.isEmpty || line.startsWith('>')) continue;
    final isHeading = _markdownHeading.hasMatch(line);
    line = line
        .replaceFirst(_markdownHeading, '')
        .replaceFirst(_listMarker, '')
        .trim();
    if (_assumptionHeading.hasMatch(line)) {
      assumptionSection = true;
      referenceSection = false;
      continue;
    }
    if (_referenceHeading.hasMatch(line)) {
      referenceSection = true;
      assumptionSection = false;
      continue;
    }
    if (isHeading || _ordinaryHeading.hasMatch(line)) {
      assumptionSection = false;
      referenceSection = false;
      continue;
    }
    if (referenceSection ||
        RegExp(r'^\|\s*:?-+').hasMatch(line) ||
        RegExp(r'^\[\d+\]:').hasMatch(line)) {
      continue;
    }
    if (line.startsWith('|')) {
      line = line
          .split('|')
          .map((cell) => cell.trim())
          .where((cell) => cell.isNotEmpty)
          .join(' ');
    }
    var start = 0;
    for (final end in _lineEnd.allMatches(line)) {
      if (end.start < start) continue;
      final suffixEnd =
          _markerSuffix.matchAsPrefix(line, end.end)?.end ?? end.end;
      yield (
        text: line.substring(start, suffixEnd).trim(),
        underAssumptions: assumptionSection
      );
      start = suffixEnd;
    }
    if (start < line.length) {
      yield (
        text: line.substring(start).trim(),
        underAssumptions: assumptionSection
      );
    }
  }
}

final _fence = RegExp(
    r'^ {0,3}(~{3,}|\x60{3,})[^\n]*\n[\s\S]*?(?:^ {0,3}\1[~\x60]*[ \t]*(?=\n|$)|(?![\s\S]))',
    multiLine: true);
final _inlineCode = RegExp(r'(\x60+)[^\n]*?\1');
final _otherLinks =
    RegExp(r'!?\[[^\]\n]*\]\([^\)\n]*\)|!?\[(?!\d+\])[^\]\n]*\]\[[^\]\n]+\]');
final _latexText =
    RegExp(r'\\(?:mathrm|text|textnormal|operatorname)\{([^{}]*)\}');
final _latexPower = RegExp(r'\^\{([+\-−]?\d+)\}');
final _namedBracket = RegExp(
  r'(\b(?:layup|stacking\s+sequence|ply(?:\s+(?:angle|orientation|index))?|orientation|array)\s*[:=]?\s*)\[(\d+)\](?!\()',
  caseSensitive: false,
);
final _symmetricBracket = RegExp(r'\[(\d+)\](?=[sS](?![A-Za-z]))');
final _inlineEmphasis = RegExp(r'(?<!\*)\*([^*\n]+)\*(?!\*)');
String _clean(String input) {
  final normalized = ChatCitationParser.normalizeMarkdown(
    input
        .replaceAll(_fence, '\n')
        .replaceAll(_inlineCode, ' ')
        .replaceAllMapped(
            _namedBracket, (match) => '${match[1]}\\[${match[2]}]')
        .replaceAllMapped(_symmetricBracket, (match) => '\\[${match[1]}]'),
  );
  return normalized
      .replaceAll(_otherLinks, ' ')
      .replaceAll(RegExp(r'https?://[^\s<>\]]+'), ' ')
      .replaceAllMapped(_latexText, (match) => match[1]!)
      .replaceAllMapped(_latexPower, (match) => '^${match[1]}')
      .replaceAll(RegExp(r'\^\{?\\circ\}?'), '°')
      .replaceAll(RegExp(r'\\(?:cdot|bullet)\b'), '·')
      .replaceAll(RegExp(r'\\times\b'), '×')
      .replaceAll(RegExp(r'\\(?:,|;|:|quad\b|qquad\b)'), ' ')
      .replaceAll(RegExp(r'\\mu\b'), 'μ')
      .replaceAllMapped(_inlineEmphasis, (match) => match[1]!)
      .replaceAll(RegExp(r'(?<!\\)(?:\*{2,3}|\$)|__'), '')
      .replaceAll('²', '^2')
      .replaceAll('³', '^3')
      .replaceAll('⋅', '·')
      .replaceAll('\u00a0', ' ');
}
