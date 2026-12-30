import 'package:domain/chat/entities/chat.dart';
import 'package:flutter/material.dart';

import '../model/chat_history_groups.dart';

TextSpan chatHistoryMatch(String text, RegExp? pattern, ColorScheme colors) {
  if (pattern == null) return TextSpan(text: text);
  final spans = <TextSpan>[];
  var start = 0;
  for (final match in pattern.allMatches(text)) {
    if (start < match.start) {
      spans.add(TextSpan(text: text.substring(start, match.start)));
    }
    spans.add(TextSpan(
      text: match.group(0),
      style: TextStyle(
        color: colors.onPrimaryContainer,
        backgroundColor: colors.primary.withValues(alpha: 0.13),
        fontWeight: FontWeight.w700,
      ),
    ));
    start = match.end;
  }
  spans.add(TextSpan(text: text.substring(start)));
  return TextSpan(children: spans);
}

class ChatHistoryDetails extends StatelessWidget {
  const ChatHistoryDetails(
      {super.key,
      required this.chat,
      this.folder,
      this.highlight,
      this.pinned = false,
      this.favorite = false,
      this.labels = const [],
      this.draft});

  final Chat chat;
  final String? folder;
  final RegExp? highlight;
  final bool pinned;
  final bool favorite;
  final List<String> labels;
  final String? draft;

  @override
  Widget build(BuildContext context) {
    final time = chatHistoryTimestamp(chat);
    // Keep the category and folder readable in a one-line subtitle.
    final date = time == 0 || folder != null || labels.isNotEmpty
        ? null
        : MaterialLocalizations.of(context)
            .formatShortDate(DateTime.fromMillisecondsSinceEpoch(time));
    final details =
        [if (draft != null) draft, if (date != null) date].join('  ·  ');
    if (details.isEmpty &&
        !pinned &&
        !favorite &&
        folder == null &&
        labels.isEmpty) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(children: [
        if (favorite) ...[
          Icon(Icons.star_rounded, color: scheme.primary, size: 16),
          const SizedBox(width: 4),
        ],
        if (pinned) ...[
          Icon(Icons.push_pin_rounded, color: scheme.primary, size: 14),
          const SizedBox(width: 4),
        ],
        if (labels.isNotEmpty) ...[
          Icon(Icons.label_outline_rounded, color: scheme.primary, size: 15),
          const SizedBox(width: 4),
        ] else if (folder != null) ...[
          Icon(Icons.folder_outlined, color: scheme.onSurfaceVariant, size: 15),
          const SizedBox(width: 4),
        ],
        Flexible(
            child: Text.rich(
          TextSpan(children: [
            if (labels.isNotEmpty) ...[
              chatHistoryMatch(labels.join(' · '), highlight, scheme),
              if (folder != null || details.isNotEmpty)
                const TextSpan(text: '  ·  '),
            ],
            if (folder != null) chatHistoryMatch(folder!, highlight, scheme),
            if (folder != null && details.isNotEmpty)
              const TextSpan(text: '  ·  '),
            TextSpan(text: details),
          ]),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall
              ?.copyWith(color: scheme.onSurfaceVariant, height: 1.25),
        )),
      ]),
    );
  }
}
