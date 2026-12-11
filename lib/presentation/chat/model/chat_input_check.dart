/// Narrow checks for values supplied in direct analysis requests.
enum ChatInputIssue { thicknessBasis, thicknessUnit, loadDirection }

const _number = r'[+-−]?(?:(?:\d+\s+)?\d+\s*/\s*\d+|'
    r'(?:\d+(?:[.,]\d+)?|[.,]\d+)(?:e[+-]?\d+)?)';
const _inchFollowingPhrase =
    r'\s+(?:all|an?|the|this|that|these|those|total)\b';
const _inches = 'in(?!$_inchFollowingPhrase)';
const _lengthUnit =
    r'(?:millimet(?:er|re)s?|centimet(?:er|re)s?|met(?:er|re)s?|microns?|micromet(?:er|re)s?|nanomet(?:er|re)s?'
    r'|inch(?:es)?|feet|foot|thou|mils?|mm|cm|µm|μm|um|nm|ft|m|毫米|厘米|公分|公尺|微米|纳米|納米|英寸|英尺|米'
    '''|$_inches|["″'])''';
const _forceUnit = r'(?:kilonewtons?|newtons?|pounds[- ]force|kips?|kN|lbf|N)';
const _forceSuffix = '$_forceUnit(?![a-z]|\\s*(?:/|per\\b))';
const _basisTerm =
    r'(?:overall|total|individual|single|ply|lamina|layer|laminate|stack)';
const _basisQualifier =
    r'(?:per\s+(?:ply|layer)|(?:for\s+)?(?:each|every)\s+(?:ply|layer)'
    r'|for\s+the\s+(?:whole|entire)\s+(?:laminate|stack)|in\s+total|overall|total)';

final _request = RegExp(
  r'^(?:(?:please(?:\s*,\s*|\s+)|(?:can|could|would)\s+you\s+))*'
  r'(?:calculate|estimate|compute|predict|analy[sz]e|simulate|evaluate|assess|check|verify|compare|determine)\b'
  r'|^(?:(?:请|請)\s*(?:帮我|幫我)?\s*)?(?:计算|計算|估算|分析|评估|評估|检查|檢查|验证|驗證|比较|比較)',
  caseSensitive: false,
);

final _retrospective = RegExp(
  r'\b(?:previous|prior|earlier|existing|reported)\s+(?:(?:laminate|layup|failure)\s+)?'
  r'(?:analysis|calculation|result|run|report)\b'
  r'|\b(?:was calculated|were calculated|as calculated|would have|previously)\b'
  r'|先前|之前|已计算|已計算',
  caseSensitive: false,
);

final _contextReference = RegExp(
  r'\b(?:same (?:units?|thickness|loads?|forces?)'
  r'|(?:units?|thickness|loads?|forces?) (?:as (?:above|before|provided)|from (?:the )?(?:attachment|file|report)))\b'
  r'|(?:单位|單位|厚度|载荷|載荷)(?:同上|见附件|見附件)',
  caseSensitive: false,
);

final _laminate = RegExp(
  r'\b(?:laminat(?:e|es|ed|ion)|lay[- ]?ups?|plies|ply|laminae?|CLT)\b'
  r'|\[\s*[-+]?\d+\s*(?:/\s*[-+]?\d+\s*)+\]|层合板|層合板|铺层|鋪層|叠层|疊層',
  caseSensitive: false,
);

final _thickness = RegExp(
  r'(?:\bthickness\b|厚度)\s*'
  '(?:(?<labelBasis>$_basisQualifier)\\b\\s*)?'
  r'(?:(?:[:=：]|\bis\b|\bof\b|为|為|是)\s*)?'
  '$_number(?![0-9]|[.,][0-9])'
  '|(?<![a-z0-9.,])$_number\\s*(?:-\\s*)?(?<leadingUnit>$_lengthUnit)(?![a-zµμ])\\s*'
  '(?:(?<leadingBasis>$_basisTerm)(?:\\s+|-\\s*))?(?:\\bthickness\\b|厚度)',
  caseSensitive: false,
);

final _leadingLengthUnit =
    RegExp('^\\s*(?:-\\s*)?$_lengthUnit(?![a-zµμ])', caseSensitive: false);

final _sharedLengthUnit = RegExp(
  r'\b(?:all\s+)?(?:dimensions|thicknesses|lengths|length units)\s*'
  '(?:(?:are\\s+)?in\\s+|[:=]\\s*)$_lengthUnit(?![a-zµμ])'
  '|(?:尺寸|厚度|长度|長度)\\s*(?:单位|單位)\\s*(?:是|为|為|[：:=])?\\s*$_lengthUnit',
  caseSensitive: false,
);

final _basisBefore = RegExp(
  '(?:\\b$_basisTerm(?:\\s+|-\\s*)'
  r'|(?:每|单|單)(?:一)?(?:层|層)|(?:薄层|薄層|铺层|鋪層|层合板|層合板|总|總))\s*$',
  caseSensitive: false,
);

final _basisAfter = RegExp(
  '^\\s*(?:\\(?\\s*$_basisQualifier\\b'
  r'|/\s*(?:(?:ply|layer)\b|层|層)|每(?:一)?(?:层|層)|总厚|總厚|整体|整體)',
  caseSensitive: false,
);

final _scalarEnd = RegExp(
  r'^(?:\s*(?:[,.;!?。，；！？]|$)|\s+(?:and|with|under|for|or|per|each|total|overall)\b'
  '|\\s+in$_inchFollowingPhrase)',
  caseSensitive: false,
);

final _loadAnalysis = RegExp(
  r'\b(?:failure|stresses|stress|strains?|deflection|safety factor|factor of safety|strength)\b'
  r'|失效|应力|應力|应变|應變|挠度|撓度|强度|強度|安全系数|安全係數',
  caseSensitive: false,
);

final _numericLoad = RegExp(
  r'(?:\b(?:load|force)\b|载荷|載荷|荷载|荷載|力)\s*'
  '(?:(?:[:=：]|\\bof\\b|\\bis\\b|为|為|是)\\s*)?$_number\\s*$_forceSuffix'
  '|$_number\\s*$_forceSuffix\\s*(?:\\b(?:load|force)\\b|(?:的)?\\s*(?:载荷|載荷|荷载|荷載|力))'
  '|\\b(?:under|subjected to)\\s+$_number\\s*$_forceSuffix',
  caseSensitive: false,
);

final _loadComponent = RegExp(
  r'\b(?:axial|uniaxial|biaxial|transverse|shear|bending|torsion|compression|compressive|tension|tensile|'
  r'longitudinal|radial|normal|in[- ]plane|out[- ]of[- ]plane)\b'
  r'(?!\s+(?:failure|stress(?:es)?|strains?|strengths?|deflection)\b)'
  r'|\b(?:vertical(?:ly)?|horizontal(?:ly)?|upwards?|downwards?|(?:parallel|perpendicular)\s+to)\b'
  r'|\b(?:[fnm][xyz](?:[xyz])?|[xyz][ -]?(?:axis|direction|component))\b'
  r'|\b[nm](?:_?(?:11|22|12)|_\{(?:11|22|12)\}|₁₁|₂₂|₁₂)(?![a-z0-9₀-₉])'
  r'|\b(?:along|towards?|in)\s+(?:the\s+)?[-+]?\s*[xyz]\b'
  '|\\b(?:applied|directed|acting)\\s+at\\s+$_number\\s*(?:°|degrees?\\b)'
  r'|(?:轴向|軸向|横向|橫向|纵向|縱向|剪切|拉伸|压缩|壓縮|弯曲|彎曲|扭转|扭轉|面内|面內|面外|垂直|水平|法向)'
  r'(?!\s*(?:失效|应力|應力|应变|應變|强度|強度|挠度|撓度))'
  r'|[xyz]\s*(?:向|方向|轴|軸)',
  caseSensitive: false,
);

/// Finds the first actionable, context-independent ambiguity in a draft.
/// Explicit units may differ between inputs. Quoted text and source extracts
/// are evidence, while this check applies only to the user's own request.
ChatInputIssue? checkChatInputs(
  String draft, {
  bool hasOtherContext = false,
}) {
  final prompt = _authoredText(draft);
  if (!_request.hasMatch(prompt) ||
      !_laminate.hasMatch(prompt) ||
      _retrospective.hasMatch(prompt) ||
      (hasOtherContext && _contextReference.hasMatch(prompt))) {
    return null;
  }

  final hasSharedUnit = _sharedLengthUnit.hasMatch(prompt);
  for (final thickness in _thickness.allMatches(prompt)) {
    final suffix = prompt.substring(thickness.end);
    final unit = _leadingLengthUnit.firstMatch(suffix);
    final hasLeadingUnit = thickness.namedGroup('leadingUnit') != null;
    if (!hasLeadingUnit && unit == null && !hasSharedUnit) {
      if (_scalarEnd.hasMatch(suffix)) return ChatInputIssue.thicknessUnit;
      continue;
    }
    final prefix = prompt.substring(0, thickness.start);
    final afterUnit = suffix.substring(unit?.end ?? 0);
    if (thickness.namedGroup('leadingBasis') == null &&
        thickness.namedGroup('labelBasis') == null &&
        !_basisBefore.hasMatch(prefix) &&
        !_basisAfter.hasMatch(afterUnit)) {
      return ChatInputIssue.thicknessBasis;
    }
  }

  if (!hasOtherContext &&
      _loadAnalysis.hasMatch(prompt) &&
      _numericLoad.hasMatch(prompt) &&
      !_loadComponent.hasMatch(prompt)) {
    return ChatInputIssue.loadDirection;
  }
  return null;
}

String _authoredText(String draft) {
  const fences = ['```', '~~~'];
  String? fence;
  final lines = <String>[];
  for (final line in draft.split('\n')) {
    final trimmed = line.trimLeft();
    if (trimmed.startsWith('>')) continue;
    if (fence != null) {
      if (trimmed.startsWith(fence)) fence = null;
      continue;
    }
    final marker = fences.where(trimmed.startsWith).firstOrNull;
    if (marker != null) {
      fence = marker;
      continue;
    }
    lines.add(line);
  }
  return lines.join('\n').replaceAll(_inlineQuote, ' ').trim();
}

final _inlineQuote = RegExp(r'`[^`\r\n]+`|“[^”\r\n]+”|"[^"\r\n]+"');
