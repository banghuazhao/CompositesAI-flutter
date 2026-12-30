import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';

import 'chat_composer_more_menu.dart';
import 'chat_quote_editor.dart';
import 'chat_reading_style.dart';

/// Keeps the same editor, selection and IME connection when a short draft
/// grows into a full-width field. ChatClearDraftButton observes the controller
/// so typing only needs to rebuild the composer, not the message list.
class ChatComposerLayout extends StatelessWidget {
  const ChatComposerLayout({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.readOnly,
    required this.editorHeight,
    required this.onKeyEvent,
    required this.attachment,
    required this.more,
    this.removeQuote,
    required this.modelPicker,
    required this.primaryAction,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool readOnly;
  final double editorHeight;
  final FocusOnKeyEventCallback onKeyEvent;
  final Widget attachment;
  final ChatComposerMoreMenu more;
  final Widget? removeQuote;
  final Widget? modelPicker;
  final Widget primaryAction;

  static const _buttonSize = 48.0;
  static const _gap = 4.0;

  bool _fitsInline(
      BuildContext context, double width, TextStyle style, String hint) {
    final text = controller.text;
    final scaler = MediaQuery.textScalerOf(context);
    final room = width - 3 * _buttonSize - 2 * _gap;
    if (modelPicker != null ||
        room < 110 ||
        scaler.scale(16) > 20 ||
        text.length > 120 ||
        text.contains('\n')) {
      return false;
    }
    // Measure only short drafts. Counting characters would underestimate wide
    // scripts, and a long pasted passage always needs the full editor.
    final painter = TextPainter(
      text: TextSpan(text: text.isEmpty ? hint : text, style: style),
      textScaler: scaler,
      textDirection: Directionality.of(context),
      maxLines: 1,
    )..layout();
    final fits = painter.width + 4 <= room;
    painter.dispose();
    return fits;
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.maybeOf(context);
    final style = ChatReadingStyle.body(context);
    final hint = strings?.Chat_composer_compact_hint ?? 'Ask anything…';
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(builder: (context, constraints) {
      // Short text can still occupy most of the composer with CJK characters
      // or a large text scale. Measure once when inserting a new quotation.
      bool wrapsQuote(String prefix) {
        final painter = TextPainter(
          text: TextSpan(text: prefix.trimRight(), style: style),
          textScaler: MediaQuery.textScalerOf(context),
          textDirection: Directionality.of(context),
          maxLines: 4,
        )..layout(
            maxWidth: (constraints.maxWidth - 24).clamp(0.0, double.infinity));
        final wraps = painter.didExceedMaxLines;
        painter.dispose();
        return wraps;
      }

      return ChatQuoteEditor(
          draft: controller,
          focusNode: focusNode,
          readOnly: readOnly,
          wrapsQuote: wrapsQuote,
          removeQuote: removeQuote,
          builder: (editor, scroll, folded) {
            final inline =
                _fitsInline(context, constraints.maxWidth, style, hint);
            return Stack(
              alignment: AlignmentDirectional.bottomStart,
              children: [
                Padding(
                  padding:
                      EdgeInsets.only(bottom: inline ? 0 : _buttonSize + 6),
                  child: Focus(
                    canRequestFocus: false,
                    onKeyEvent: onKeyEvent,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: inline ? _buttonSize : 0,
                        maxHeight: editorHeight,
                      ),
                      child: TextField(
                        key: const Key('chat-composer'),
                        controller: editor,
                        scrollController: scroll,
                        focusNode: focusNode,
                        readOnly: readOnly,
                        canRequestFocus: !readOnly,
                        selectAllOnFocus: false,
                        style: style,
                        textAlignVertical: TextAlignVertical.center,
                        decoration: InputDecoration(
                          hintText: folded
                              ? strings?.Chat_reply_hint ?? 'Write a reply…'
                              : inline
                                  ? hint
                                  : strings?.Chat_composer_hint ??
                                      'Ask about composites engineering…',
                          hintMaxLines: inline ? 1 : null,
                          filled: false,
                          fillColor: Colors.transparent,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          isDense: true,
                          contentPadding: inline
                              ? const EdgeInsetsDirectional.fromSTEB(
                                  _buttonSize + _gap,
                                  8,
                                  2 * _buttonSize + _gap,
                                  8)
                              : const EdgeInsets.fromLTRB(12, 10, 12, 8),
                        ),
                        keyboardType: TextInputType.multiline,
                        textInputAction: TextInputAction.newline,
                        minLines: 1,
                        maxLines: 8,
                      ),
                    ),
                  ),
                ),
                if (!inline)
                  PositionedDirectional(
                    bottom: _buttonSize + 2,
                    start: 10,
                    end: 10,
                    child: Divider(
                        height: 1,
                        color: colors.outlineVariant.withValues(alpha: .65)),
                  ),
                PositionedDirectional(
                  key: const Key('chat-composer-actions'),
                  bottom: 0,
                  start: 0,
                  end: 0,
                  child: Row(
                    children: [
                      attachment,
                      if (inline) const Spacer(),
                      more,
                      if (!inline)
                        Expanded(
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: modelPicker,
                          ),
                        ),
                      if (!inline &&
                          more.onDictate != null &&
                          modelPicker == null &&
                          constraints.maxWidth >= 5 * _buttonSize)
                        IconButton(
                          key: const Key('chat-inline-dictate'),
                          tooltip: strings?.Chat_start_voice_input ??
                              'Start voice input',
                          constraints:
                              const BoxConstraints(minWidth: 48, minHeight: 48),
                          onPressed: more.onDictate,
                          icon: const Icon(Icons.mic_none_rounded, size: 21),
                        ),
                      if (!inline &&
                          modelPicker == null &&
                          controller.text.isNotEmpty &&
                          constraints.maxWidth >= 4 * _buttonSize)
                        IconButton(
                          key: const Key('chat-inline-expand'),
                          tooltip: strings?.Chat_expand_composer ??
                              'Expand composer',
                          constraints:
                              const BoxConstraints(minWidth: 48, minHeight: 48),
                          onPressed: more.onExpand,
                          icon: const Icon(Icons.open_in_full_rounded,
                              size: ChatReadingStyle.iconSize),
                        ),
                      primaryAction,
                    ],
                  ),
                ),
              ],
            );
          });
    });
  }
}
