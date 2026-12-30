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
    this.inSheet = false,
  });

  final String messageId;
  final String question;
  final List<String> previousQuestions;
  final String answer;
  final bool hasSources;
  final ValueChanged<String> onSelected;
  final bool inSheet;

  @override
  State<ChatFollowUpQuestions> createState() => _ChatFollowUpQuestionsState();
}

class _ChatFollowUpQuestionsState extends State<ChatFollowUpQuestions> {
  List<String>? _questions;
  late S _strings;
  Locale? _locale;
  int _page = 0;
  double? _measuredWidth;
  double _height = 48;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _strings = S.maybeOf(context) ?? S();
    final locale = Localizations.maybeLocaleOf(context);
    if (_locale != locale) {
      _locale = locale;
      _questions = null;
    }
    _measuredWidth = null;
  }

  @override
  void didUpdateWidget(ChatFollowUpQuestions oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Only analyze changed turns when the conversation refreshes.
    if (widget.messageId != oldWidget.messageId ||
        widget.question != oldWidget.question ||
        widget.answer != oldWidget.answer ||
        widget.hasSources != oldWidget.hasSources ||
        !listEquals(widget.previousQuestions, oldWidget.previousQuestions)) {
      _questions = null;
    }
  }

  // Reserve the same space for every pair, even when a later question wraps
  // onto another line. A change of page needs no further text measurement.
  double _buttonHeight(double width, List<String> questions, TextStyle style,
      TextScaler scaler) {
    // Horizontal padding, arrow spacing and icon of the question row.
    final available = width - 28 - 12 - ChatReadingStyle.iconSize;
    if (questions.length <= 2 || !available.isFinite || available <= 0) {
      return 48;
    }
    if (_measuredWidth == width) return _height;
    _measuredWidth = width;
    _height = 48;
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: scaler,
      locale: _locale,
    );
    for (final question in questions) {
      painter.text = TextSpan(text: question, style: style);
      painter.layout(maxWidth: available);
      if (painter.height + 24 > _height) _height = painter.height + 24;
    }
    painter.dispose();
    return _height;
  }

  @override
  Widget build(BuildContext context) {
    if (_questions == null) {
      _page = 0;
      _measuredWidth = null;
    }
    final questions = _questions ??= ChatFollowUps.suggest(
      strings: _strings,
      question: widget.question,
      previousQuestions: widget.previousQuestions,
      answer: widget.answer,
      hasSources: widget.hasSources,
      limit: null,
    );
    if (questions.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final onSelected = widget.onSelected;
    final scaler = MediaQuery.textScalerOf(context);
    final style = (theme.textTheme.bodyMedium ?? const TextStyle(fontSize: 14))
        .copyWith(height: 1.4, letterSpacing: 0);
    final page = _page;
    bool current() =>
        mounted && identical(questions, _questions) && page == _page;
    final visible = [
      for (var i = 0; i < 2 && i < questions.length; i++)
        questions[(2 * page + i) % questions.length],
    ];
    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < 14 * scaler.scale(14);
      final height =
          _buttonHeight(constraints.maxWidth, questions, style, scaler);
      final other = IconButton(
        key: ValueKey('chat-follow-up-other-${widget.messageId}'),
        tooltip: _strings.Chat_other_follow_ups,
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        icon: const Icon(Icons.shuffle_rounded, size: 19),
        color: colors.primary,
        onPressed: () {
          if (current()) setState(() => _page++);
        },
      );
      final title = Row(children: [
        if (!compact) ...[
          Icon(Icons.forum_outlined, size: 18, color: colors.primary),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              _strings.Chat_follow_ups,
              style: theme.textTheme.labelLarge?.copyWith(
                color: colors.onSurface,
                letterSpacing: 0,
              ),
            ),
          ),
        ),
        if (questions.length > 2)
          if (widget.inSheet)
            other
          else
            Builder(builder: (context) {
              final controller = ExpansibleController.of(context);
              return ListenableBuilder(
                listenable: controller,
                builder: (_, __) => controller.isExpanded
                    ? other
                    : const SizedBox.square(dimension: 48),
              );
            }),
      ]);
      final rows = <Widget>[
        for (final (index, text) in visible.indexed) ...[
          Divider(
              height: 1,
              indent: 14,
              endIndent: 14,
              color: colors.outlineVariant),
          TextButton(
            key: ValueKey('chat-follow-up-${widget.messageId}-$index'),
            onPressed: () {
              if (current()) onSelected(text);
            },
            style: TextButton.styleFrom(
              alignment: AlignmentDirectional.centerStart,
              minimumSize: Size(48, height),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              shape: const RoundedRectangleBorder(),
              foregroundColor: colors.onSurface,
              textStyle: style,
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
      ];
      return Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(ChatReadingStyle.messageRadius),
        clipBehavior: Clip.antiAlias,
        child: widget.inSheet
            ? Column(mainAxisSize: MainAxisSize.min, children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 14, end: 10),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: title,
                  ),
                ),
                ...rows,
              ])
            : ExpansionTile(
                key: PageStorageKey(('chat-follow-ups', widget.messageId)),
                // At large text sizes start closed so the answer remains in view.
                initiallyExpanded: !compact,
                minTileHeight: 48,
                dense: true,
                shape: const Border(),
                collapsedShape: const Border(),
                iconColor: colors.onSurfaceVariant,
                collapsedIconColor: colors.onSurfaceVariant,
                tilePadding:
                    const EdgeInsetsDirectional.only(start: 14, end: 10),
                title: title,
                children: rows,
              ),
      );
    });
  }
}
