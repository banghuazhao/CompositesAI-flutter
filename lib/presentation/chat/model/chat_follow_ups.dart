import 'package:swiftcomp/generated/l10n.dart';

import 'chat_citation.dart';
import 'chat_quote.dart';

/// Derive the next questions locally, without spending another chat turn or
/// adding instructions to the user's prompt or the stored answer.
abstract final class ChatFollowUps {
  /// The default pair stays short. Pass a null [limit] to cycle through all
  /// remaining suggestions locally without analyzing the answer again.
  static List<String> suggest({
    required S strings,
    required String answer,
    String question = '',
    List<String> previousQuestions = const [],
    bool hasSources = false,
    int? limit = 2,
  }) {
    if (limit != null && limit <= 0) return const [];
    final reply = _prose(answer);
    if (reply.isEmpty || _acknowledgement.hasMatch(reply)) return const [];
    final prompt = _questionText(question);
    // Earlier turns can rule out repeats, but must not steer the next topic.
    final asked = [prompt, ...previousQuestions.map(_questionText)]
        .map(_normalize)
        .toList();
    final seen = <String>{};
    final suggestions = <String>[];
    for (final candidate in _candidates(strings, prompt, reply, hasSources)) {
      final key = _normalize(candidate);
      if (!seen.add(key) || asked.any((text) => text.contains(key))) continue;
      suggestions.add(candidate);
      if (suggestions.length == limit) break;
    }
    return List.unmodifiable(suggestions);
  }

  static Iterable<String> _candidates(
    S s,
    String question,
    String answer,
    bool hasSources,
  ) sync* {
    // A topic in both turns is more salient than an aside in the answer.
    // Break ties by order of appearance, then fill with other useful angles.
    final matches = <({int rank, int start, String Function(S) text})>[];
    for (final (pattern, text) in _topics) {
      final reply = pattern.firstMatch(answer);
      final prompt = pattern.firstMatch(question);
      if (reply == null && prompt == null) continue;
      matches.add((
        rank: reply == null
            ? 2
            : prompt == null
                ? 1
                : 0,
        start: (reply ?? prompt!).start,
        text: text,
      ));
    }
    matches.sort((a, b) => a.rank == b.rank
        ? a.start.compareTo(b.start)
        : a.rank.compareTo(b.rank));
    if (matches.isNotEmpty) yield matches.first.text(s);
    if (hasSources) yield s.Chat_follow_up_sources;
    if (_comparison.hasMatch(question) || _comparison.hasMatch(answer)) {
      yield s.Chat_follow_up_compare;
    }
    if (_calculation.hasMatch(answer)) yield s.Chat_follow_up_steps;
    if (_assumption.hasMatch(answer)) yield s.Chat_follow_up_assumptions;
    for (final match in matches.skip(1)) {
      yield match.text(s);
    }
    final topic = _sharedSubject(question, answer) ??
        _emphasis
            .allMatches(answer)
            .map((match) => match[1]!.trim())
            .where(_isTopic)
            .firstOrNull;
    if (topic != null) {
      yield s.Chat_follow_up_topic(topic);
    } else {
      yield s.Chat_follow_up_example;
    }
    yield s.Chat_follow_up_limits;
    yield s.Chat_follow_up_verify;
  }

  static final _topics = <(RegExp, String Function(S))>[
    (
      _pattern(r'\bdelaminat\w*|分层|分層|脱层|脫層'),
      (s) => s.Chat_follow_up_delamination
    ),
    (_pattern(r'\bfatigue\b|疲劳|疲勞'), (s) => s.Chat_follow_up_fatigue),
    (
      _pattern(
          r'\b(?:ultrasonic|c-scan|thermography|ndt|non[- ]?destructive (?:test\w*|inspection))\b|超声检测|超聲檢測|超聲波檢測|无损检测|無損檢測'),
      (s) => s.Chat_follow_up_inspection
    ),
    (
      _pattern(r'\b(?:(?:vacuum|resin) infusion|vartm|rtm)\b|树脂灌注|樹脂灌注|真空灌注'),
      (s) => s.Chat_follow_up_infusion
    ),
    (
      _pattern(r'\bimpact (?:damage|resistance|test)|冲击损伤|衝擊損傷'),
      (s) => s.Chat_follow_up_impact
    ),
    (
      _pattern(r'\b(?:porosity|voids?)\b|孔隙|气孔|氣孔'),
      (s) => s.Chat_follow_up_voids
    ),
    (
      _pattern(r'\b(?:curing|cure[ds]?|autoclave)\b|固化|热压罐|熱壓罐'),
      (s) => s.Chat_follow_up_curing
    ),
    (
      _pattern(
          r'\b(?:failure|fracture|hashin|tsai[-– ](?:wu|hill))\b|失效|断裂|斷裂'),
      (s) => s.Chat_follow_up_failure
    ),
    (
      _pattern(
          r'\b(?:lay[ -]?ups?|stacking sequence|plies|ply angles?)\b|铺层|鋪層|叠层|疊層'),
      (s) => s.Chat_follow_up_layup
    ),
    (
      _pattern(r'\b(?:stiffness|modulus|moduli|rigidity)\b|刚度|剛度|模量'),
      (s) => s.Chat_follow_up_stiffness
    ),
    (
      _pattern(
          r'\b(?:(?:carbon|glass|aramid)[ -]?fib(?:er|re)s?|[cg]frp|material selection)\b|(?:碳|玻璃|芳纶|芳綸)(?:纤维|纖維)|选材|選材'),
      (s) => s.Chat_follow_up_materials
    ),
    (
      _pattern(
          r'\b(?:moisture|humidity|weathering|aging|ageing)\b|吸湿|吸濕|湿度|濕度|老化'),
      (s) => s.Chat_follow_up_environment
    ),
  ];

  static RegExp _pattern(String pattern) =>
      RegExp(pattern, caseSensitive: false);

  // For unfamiliar terminology, reuse the user's wording only if the answer
  // also discusses it. This covers new materials and processes without a rule.
  static String? _sharedSubject(String question, String answer) {
    final term = _definition.firstMatch(question)?[1]?.trim();
    if (term == null || !_isTopic(term)) return null;
    return answer.toLowerCase().contains(term.toLowerCase()) ? term : null;
  }

  static bool _isTopic(String term) =>
      term.length >= 2 && _letters.hasMatch(term) && !_generic.hasMatch(term);

  static final _definition = _pattern(
      r'^(?:what (?:is|are) |define |explain |什么是|什麼是)([\w\u3400-\u9fff /()+-]{2,48})[?？.。]?$');
  static final _comparison = _pattern(
      r'\b(?:versus|vs|compar(?:e[ds]?|ing|ison)|differ(?:s|ences?)?|trade-offs?)\b|相比|比较|比較|对比|對比|两者|兩者|权衡|權衡');
  static final _calculation =
      _pattern(r'\b(?:equation|formula|calculat\w*)\b|公式|方程|计算|計算');
  static final _assumption =
      _pattern(r'\bassum(?:e[ds]?|ing|ptions?)\b|假设|假設|假定');
  static final _emphasis = RegExp(r'\*\*([^*\n`<>:：!?！？。\[\]]{2,48})\*\*');
  static final _letters = RegExp(r'[a-zA-Z\u3400-\u9fff]');
  static final _acknowledgement = _pattern(
      r"^(?:you['’]re welcome|you are welcome|thanks?|thank you|glad to help|no problem|ok(?:ay)?|不客气|不客氣|谢谢|謝謝|好的)[!.。！\s]*$");
  static final _generic = _pattern(
      r'^(?:this|that|it|these|those|summary|conclusions?|results?|examples?|notes?|answer|important|总结|總結|结论|結論|示例|注意)$');
  static final _nonProse = RegExp(
    r'(`{3,}|~{3,})[\s\S]*?(?:\1|(?![\s\S]))|`[^`\n]*`|^[ \t]*>.*$|https?://\S+',
    multiLine: true,
  );
  static final _punctuation = RegExp(r'[\s?？.,，。!！]+');

  static String _normalize(String text) =>
      text.toLowerCase().replaceAll(_punctuation, '');

  // A full quoted answer may be longer than the entire prose sample.
  static String _questionText(String text) =>
      _prose(text.substring(chatDraftQuoteLength(text)));

  static String _prose(String markdown) {
    const limit = 8000;
    final sample =
        markdown.length <= limit ? markdown : markdown.substring(0, limit);
    return ChatCitationParser.normalizeMarkdown(sample)
        .replaceAll(_nonProse, ' ')
        .trim();
  }
}
