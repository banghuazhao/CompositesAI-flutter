import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';

enum ToolGroup {
  lamina,
  laminate,
  micromechanics;

  String title(S strings) => switch (this) {
        lamina => strings.Calculator_group_lamina,
        laminate => strings.Calculator_group_laminate,
        micromechanics => strings.Calculator_group_micromechanics,
      };
}

class Tool {
  const Tool({
    required this.group,
    required this.icon,
    required this.title,
    required this.summary,
    required this.keywords,
    required this.description,
    required this.page,
    this.shortcut = false,
  });

  final ToolGroup group;
  final IconData icon;
  final String title;
  final String summary;
  final String keywords;
  final WidgetBuilder description;
  final WidgetBuilder page;
  final bool shortcut;

  // Treat Tsai-Wu, Tsai–Wu and TsaiWu as the same engineering term.
  static final _dashes = RegExp(r'[-‐‑–—]+');
  // Allow mixed-language searches without requiring spaces (e.g. ABD矩阵).
  static final _terms = RegExp(r'[\u3400-\u9fff]+|[^\u3400-\u9fff\s,，、/·.]+');
  static String _normalize(String text) =>
      text.toLowerCase().replaceAll(_dashes, '');

  bool matches(String query, S strings) {
    final index =
        _normalize('${group.title(strings)} $title $summary $keywords');
    final terms = _terms.allMatches(_normalize(query));
    return terms.isNotEmpty &&
        terms.every((match) {
          final term = match[0]!;
          // 'lamina' is a separate category, even though it prefixes 'laminate'.
          if (term == 'lamina') return group == ToolGroup.lamina;
          return index.contains(term);
        });
  }
}
