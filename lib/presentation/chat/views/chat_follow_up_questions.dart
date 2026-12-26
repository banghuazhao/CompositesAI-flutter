import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../model/chat_follow_ups.dart';
import 'chat_reading_style.dart';

class ChatFollowUpQuestions extends StatefulWidget {
  const ChatFollowUpQuestions({
    super.key,
    required this.messageId,
    required this.question,
    required this.previousQuestions,
    required this.answer,
    required this.hasSources,
    required this.onSelected,
  });

  final String messageId;
  final String question;
  final List<String> previousQuestions;
  final String answer;
  final bool hasSources;
  final ValueChanged<String> onSelected;

  @override
  State<ChatFollowUpQuestions> createState() => _ChatFollowUpQuestionsState();
}

class _ChatFollowUpQuestionsState extends State<ChatFollowUpQuestions> {
  List<String>? _questions;
  late S _strings;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _strings = S.maybeOf(context) ?? S();
    _questions = null;
  }

  @override
  void didUpdateWidget(ChatFollowUpQuestions oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Only analyze changed turns when the conversation refreshes.
    if (widget.question != oldWidget.question ||
        widget.answer != oldWidget.answer ||
        widget.hasSources != oldWidget.hasSources ||
        !listEquals(widget.previousQuestions, oldWidget.previousQuestions)) {
      _questions = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final questions = _questions ??= ChatFollowUps.suggest(
      strings: _strings,
      question: widget.question,
      previousQuestions: widget.previousQuestions,
      answer: widget.answer,
      hasSources: widget.hasSources,
    );
    if (questions.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final onSelected = widget.onSelected;
    final fontSize = MediaQuery.textScalerOf(context).scale(14);
    return LayoutBuilder(builder: (context, constraints) {
      return Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(ChatReadingStyle.messageRadius),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          key: PageStorageKey(('chat-follow-ups', widget.messageId)),
          // At large text sizes start closed so the answer remains in view.
          initiallyExpanded: constraints.maxWidth >= 14 * fontSize,
          minTileHeight: 48,
          dense: true,
          shape: const Border(),
          collapsedShape: const Border(),
          iconColor: colors.onSurfaceVariant,
          collapsedIconColor: colors.onSurfaceVariant,
          tilePadding: const EdgeInsetsDirectional.only(start: 14, end: 10),
          title: Semantics(
            header: true,
            child: Text(
              _strings.Chat_follow_ups,
              style: theme.textTheme.labelLarge?.copyWith(
                color: colors.onSurfaceVariant,
                letterSpacing: 0,
              ),
            ),
          ),
          children: [
            for (final (index, text) in questions.indexed) ...[
              Divider(
                  height: 1,
                  indent: 14,
                  endIndent: 14,
                  color: colors.outlineVariant),
              TextButton(
                key: ValueKey('chat-follow-up-${widget.messageId}-$index'),
                onPressed: () => onSelected(text),
                style: TextButton.styleFrom(
                  alignment: AlignmentDirectional.centerStart,
                  minimumSize: const Size(48, 48),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  shape: const RoundedRectangleBorder(),
                  foregroundColor: colors.onSurface,
                  textStyle: theme.textTheme.bodyMedium?.copyWith(
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(child: Text(text, textAlign: TextAlign.start)),
                    const SizedBox(width: 12),
                    Icon(Icons.south_east_rounded,
                        color: colors.primary, size: ChatReadingStyle.iconSize),
                  ],
                ),
              ),
            ],
          ],
        ),
      );
    });
  }
}
