import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../model/chat_quote.dart';
import 'chat_latest_button.dart';

/// A long source should not bury the actual question in the sent bubble.
class ChatQuotedText extends StatefulWidget {
  const ChatQuotedText({
    super.key,
    required this.text,
    required this.style,
    required this.searchHit,
    this.onViewSource,
  });

  final String text;
  final TextStyle style;
  final bool searchHit;
  final VoidCallback? onViewSource;

  @override
  State<ChatQuotedText> createState() => _ChatQuotedTextState();
}

class _ChatQuotedTextState extends State<ChatQuotedText> {
  late bool _expanded = widget.searchHit;

  void _toggle() {
    if (!mounted) return;
    if (!_expanded) ChatLatestOverlay.preserveReadingPosition(context);
    setState(() => _expanded = !_expanded);
  }

  @override
  void didUpdateWidget(ChatQuotedText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text ||
        (!oldWidget.searchHit && widget.searchHit)) {
      _expanded = widget.searchHit;
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.maybeOf(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final long = isLongChatQuote(widget.text);
    final label = _expanded
        ? strings?.Chat_quote_collapse ?? 'Collapse quote'
        : strings?.Chat_quote_expand ?? 'Show full quote';
    return Container(
      decoration: BoxDecoration(
        border: BorderDirectional(
            start: BorderSide(color: colors.primary, width: 3)),
      ),
      padding: const EdgeInsetsDirectional.only(start: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.onViewSource != null || long)
            SelectionContainer.disabled(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.onViewSource != null)
                    Flexible(
                      child: TextButton.icon(
                        key: const Key('chat-view-quote-source'),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          foregroundColor: colors.onPrimaryContainer,
                        ),
                        icon: const Icon(Icons.north_west_rounded, size: 17),
                        label: Text(
                            strings?.Chat_jump_to_source ?? 'View original'),
                        onPressed: widget.onViewSource,
                      ),
                    ),
                  if (long && widget.onViewSource != null)
                    Semantics(
                      expanded: _expanded,
                      child: IconButton(
                        key: const Key('chat-sent-quote-toggle'),
                        tooltip: label,
                        color: colors.onPrimaryContainer,
                        onPressed: _toggle,
                        icon: Icon(
                            _expanded ? Icons.expand_less : Icons.expand_more),
                      ),
                    ),
                  if (long && widget.onViewSource == null)
                    Flexible(
                      child: Semantics(
                        expanded: _expanded,
                        child: TextButton.icon(
                          key: const Key('chat-sent-quote-toggle'),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 48),
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            foregroundColor: colors.onPrimaryContainer,
                          ),
                          icon: Icon(_expanded
                              ? Icons.expand_less
                              : Icons.expand_more),
                          label: Text(label),
                          onPressed: _toggle,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          Semantics(
            label: strings?.Chat_quote_header ?? 'Quoted message',
            child: Text(
              widget.text,
              style: widget.style.copyWith(fontSize: 14),
              maxLines: long && !_expanded ? 3 : null,
              overflow: long && !_expanded ? TextOverflow.ellipsis : null,
            ),
          ),
        ],
      ),
    );
  }
}
