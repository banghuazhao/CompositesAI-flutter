import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../model/chat_quote.dart';

/// The original Markdown draft remains the single value used for sending,
/// switching chats and full-screen editing. While a quote is folded only
/// the suffix is exposed to the keyboard (including its IME composing range).
class ChatQuoteEditor extends StatefulWidget {
  const ChatQuoteEditor({
    super.key,
    required this.draft,
    required this.focusNode,
    required this.readOnly,
    required this.removeQuote,
    required this.wrapsQuote,
    required this.builder,
  });

  final TextEditingController draft;
  final FocusNode focusNode;
  final bool readOnly;
  final Widget? removeQuote;
  final bool Function(String prefix) wrapsQuote;
  final Widget Function(TextEditingController, ScrollController, bool folded)
      builder;

  @override
  State<ChatQuoteEditor> createState() => _ChatQuoteEditorState();
}

class _ChatQuoteEditorState extends State<ChatQuoteEditor> {
  final _reply = TextEditingController();
  final _scroll = ScrollController();
  String _prefix = '';
  String _excerpt = '';
  bool _folded = false;
  bool _syncing = false;
  TextEditingValue _snapshot = TextEditingValue.empty;

  @override
  void initState() {
    super.initState();
    _synchronize();
    _reply.addListener(_editReply);
  }

  @override
  void didUpdateWidget(ChatQuoteEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.draft.value != _snapshot) _synchronize();
  }

  TextEditingValue _shift(TextEditingValue source, String text, int delta) {
    int offset(int i) => (i + delta).clamp(0, text.length);
    final selection = source.selection;
    final composing = source.composing;
    return TextEditingValue(
      text: text,
      selection: selection.isValid
          ? selection.copyWith(
              baseOffset: offset(selection.baseOffset),
              extentOffset: offset(selection.extentOffset),
            )
          : selection,
      composing: composing.isValid && !composing.isCollapsed
          ? TextRange(
              start: offset(composing.start), end: offset(composing.end))
          : TextRange.empty,
    );
  }

  void _synchronize() {
    final value = _snapshot = widget.draft.value;
    final length = chatDraftQuoteLength(value.text);
    final prefix = value.text.substring(0, length);
    if (_prefix != prefix) {
      _prefix = prefix;
      _folded = prefix.isNotEmpty &&
          value.composing.isCollapsed &&
          (isLongChatQuote(prefix) || widget.wrapsQuote(prefix));
      // Limit work to a short excerpt even when quoting a multi-page answer.
      _excerpt = prefix.characters
          .take(140)
          .toString()
          .replaceAll(RegExp(r'^> ?(?:#+\s+)?|\*\*|`', multiLine: true), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
    }
    // Never hide an active selection or composition inside the quoted part.
    if ((value.selection.isValid && value.selection.start < length) ||
        (!value.composing.isCollapsed && value.composing.start < length)) {
      _folded = false;
    }
    _syncing = true;
    _reply.value = _folded
        ? _shift(value, value.text.substring(length), -length)
        : TextEditingValue.empty;
    _syncing = false;
  }

  void _editReply() {
    if (_syncing ||
        !_folded ||
        widget.readOnly ||
        widget.draft.value != _snapshot ||
        ModalRoute.isCurrentOf(context) == false) {
      return;
    }
    final next = _shift(_reply.value, _prefix + _reply.text, _prefix.length);
    _snapshot = next;
    widget.draft.value = next;
  }

  void _toggle() {
    if (!mounted ||
        widget.readOnly ||
        widget.draft.value != _snapshot ||
        !_snapshot.composing.isCollapsed ||
        ModalRoute.isCurrentOf(context) == false) {
      return;
    }
    if (!_folded && _snapshot.selection.start < _prefix.length) {
      widget.draft.selection = TextSelection.collapsed(offset: _prefix.length);
    }
    setState(() {
      _folded = !_folded;
      _synchronize();
    });
    widget.focusNode.requestFocus();
    if (!_folded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_folded && _scroll.hasClients) _scroll.jumpTo(0);
      });
    }
  }

  @override
  void dispose() {
    _reply.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.maybeOf(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final label = _folded
        ? strings?.Chat_quote_expand ?? 'Show full quote'
        : strings?.Chat_quote_collapse ?? 'Collapse quote';
    final canToggle = !widget.readOnly && _snapshot.composing.isCollapsed;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_prefix.isNotEmpty)
          Material(
            key: const Key('chat-quote-banner'),
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: Row(
              children: [
                Expanded(
                  child: Tooltip(
                    message: label,
                    child: InkWell(
                      key: const Key('chat-quote-toggle'),
                      onTap: canToggle ? _toggle : null,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(
                              start: 10, top: 5, bottom: 5),
                          child: Row(
                            children: [
                              Icon(Icons.format_quote_rounded,
                                  size: 20, color: colors.primary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _folded ? _excerpt : label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: _folded
                                        ? colors.onSurfaceVariant
                                        : colors.primary,
                                  ),
                                ),
                              ),
                              Icon(
                                  _folded
                                      ? Icons.expand_more
                                      : Icons.expand_less,
                                  color: colors.primary,
                                  size: 20),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (widget.removeQuote != null) widget.removeQuote!,
              ],
            ),
          )
        else
          const SizedBox.shrink(),
        widget.builder(_folded ? _reply : widget.draft, _scroll, _folded),
      ],
    );
  }
}
