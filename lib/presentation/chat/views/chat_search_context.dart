import 'package:domain/chat/entities/message.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show RenderAbstractViewport, RenderParagraph;
import 'package:swiftcomp/generated/l10n.dart';

import '../model/chat_message_search.dart';
import 'chat_reading_style.dart';

/// Reads a match without moving the conversation or losing the results list.
class ChatSearchContext extends StatefulWidget {
  const ChatSearchContext({
    super.key,
    required this.messages,
    required this.match,
    required this.onBack,
    required this.onJump,
    required this.onCopy,
  });

  final List<Message> messages;
  final ChatMessageSearchMatch match;
  final VoidCallback onBack;
  final ValueChanged<ChatMessageSearchMatch> onJump;
  final ValueChanged<ChatMessageSearchMatch> onCopy;

  @override
  State<ChatSearchContext> createState() => _ChatSearchContextState();
}

class _ChatSearchContextState extends State<ChatSearchContext> {
  late ChatMessageSearchMatch _match = widget.match;
  final _scroll = ScrollController(keepScrollOffset: false);
  (ChatMessageSearchMatch, Size, TextScaler)? _layout;

  @override
  void didUpdateWidget(ChatSearchContext oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.match != widget.match) _match = widget.match;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  bool _current(ChatMessageSearchMatch match) =>
      mounted &&
      identical(_match, match) &&
      match.isCurrent(widget.messages) &&
      ModalRoute.isCurrentOf(context) != false;

  void _move(ChatMessageSearchMatch match, int step) {
    if (!_current(match)) return;
    final next = (match.occurrenceIndex + step) % match.occurrenceCount;
    setState(() => _match = match.atOccurrence(next));
  }

  // Use the actual laid-out line, including wrapping and large text. Only
  // reposition on a new hit or a resize, never on an ordinary rebuild.
  void _reveal(BuildContext paragraph, Size size, TextSelection selection) {
    final layout = (_match, size, MediaQuery.textScalerOf(paragraph));
    if (_layout == layout) return;
    _layout = layout;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!paragraph.mounted || _layout != layout || !_scroll.hasClients) {
        return;
      }
      final box = paragraph.findRenderObject();
      if (box is! RenderParagraph || !box.hasSize) return;
      final line = box.getBoxesForSelection(selection).firstOrNull;
      if (line == null) return;
      final position = _scroll.position;
      final offset = RenderAbstractViewport.of(box)
          .getOffsetToReveal(box, .4, rect: line.toRect())
          .offset;
      _scroll.jumpTo(
          offset.clamp(position.minScrollExtent, position.maxScrollExtent));
    });
  }

  Widget _passage(ChatMessageSearchMatch match, Size size) {
    final colors = Theme.of(context).colorScheme;
    final hit = CharacterRange.at(match.text, match.matchStart, match.matchEnd);
    final window = hit.copy()
      ..expandBack(300)
      ..expandNext(300);
    final prefix = window.stringBeforeLength == 0 ? '' : '…';
    final suffix = window.stringAfterLength == 0 ? '' : '…';
    final text = '$prefix${window.current}$suffix';
    final start =
        prefix.length + hit.stringBeforeLength - window.stringBeforeLength;
    final selection = TextSelection(
        baseOffset: start, extentOffset: start + hit.current.length);
    return SelectionArea(
      key: ObjectKey(match),
      child: Builder(builder: (context) {
        _reveal(context, size, selection);
        return RichText(
          key: const Key('chat-search-context-text'),
          selectionRegistrar: SelectionContainer.maybeOf(context),
          selectionColor: colors.primary.withValues(alpha: .28),
          textScaler: MediaQuery.textScalerOf(context),
          text: TextSpan(
            style: ChatReadingStyle.body(context),
            children: [
              TextSpan(text: selection.textBefore(text)),
              TextSpan(
                text: selection.textInside(text),
                style: TextStyle(
                  backgroundColor: colors.primary,
                  color: colors.onPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              TextSpan(text: selection.textAfter(text)),
            ],
          ),
        );
      }),
    );
  }

  Widget _nearby(int index, {required bool previous}) {
    if (index < 0) return const SizedBox.shrink();
    final message = widget.messages.elementAtOrNull(index);
    if (message == null ||
        (message.role != 'user' && message.role != 'assistant')) {
      return const SizedBox.shrink();
    }
    final strings = S.maybeOf(context) ?? S();
    final text = chatSearchText(message).trim();
    if (text.isEmpty && message.files.isEmpty) return const SizedBox.shrink();
    final role = message.role == 'user'
        ? strings.Chat_search_you
        : strings.Chat_search_assistant;
    final direction = previous
        ? strings.Chat_search_previous_message
        : strings.Chat_search_next_message;
    final colors = Theme.of(context).colorScheme;
    final excerpt = text.characters.take(150).toString();
    final suffix = excerpt.length < text.length ? '…' : '';
    final sample = text.isEmpty
        ? strings.Chat_attachment_count(message.files.length)
        : '${excerpt.replaceAll(RegExp(r'\s+'), ' ')}$suffix';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$direction · $role', style: ChatReadingStyle.metadata(context)),
          const SizedBox(height: 4),
          Text(
            sample,
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: colors.onSurfaceVariant, height: 1.45),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final match = _match;
    if (!match.isCurrent(widget.messages)) return const SizedBox.shrink();
    final strings = S.maybeOf(context) ?? S();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final multiple = match.occurrenceCount > 1;
    final user = match.role == 'user';
    final position = '${match.occurrenceIndex + 1} / ${match.occurrenceCount}';
    final controls = [
      IconButton(
        key: const Key('chat-search-prev-hit'),
        tooltip: strings.Chat_search_prev_hit,
        onPressed: () => _move(match, -1),
        icon: const Icon(Icons.keyboard_arrow_up_rounded),
      ),
      IconButton(
        key: const Key('chat-search-next-hit'),
        tooltip: strings.Chat_search_next_hit,
        onPressed: () => _move(match, 1),
        icon: const Icon(Icons.keyboard_arrow_down_rounded),
      ),
    ];
    final count = Semantics(
      liveRegion: true,
      excludeSemantics: true,
      label: '${strings.Chat_search_in_message} $position',
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(position,
            key: const Key('chat-search-hit-position'),
            style: theme.textTheme.labelLarge?.copyWith(color: colors.primary)),
      ),
    );
    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxHeight < 52) return const SizedBox.shrink();
      final compact = constraints.maxHeight < 220 && multiple;
      final roomy = constraints.maxWidth >= 360 &&
          MediaQuery.textScalerOf(context).scale(16) <= 20;
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                IconButton(
                  key: const Key('chat-search-context-back'),
                  tooltip: strings.Chat_search_back_results,
                  onPressed: () {
                    if (_current(match)) widget.onBack();
                  },
                  icon: const BackButtonIcon(),
                ),
                Expanded(
                  child: compact
                      ? count
                      : Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Semantics(
                            header: true,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(strings.Chat_search_context,
                                  style: theme.textTheme.titleMedium),
                            ),
                          ),
                        ),
                ),
                if (compact) ...controls,
                IconButton(
                  key: const Key('chat-search-context-copy'),
                  tooltip: strings.Chat_search_copy_excerpt,
                  onPressed: () {
                    if (_current(match)) widget.onCopy(match);
                  },
                  icon: const Icon(Icons.copy_rounded, size: 20),
                ),
                if (roomy)
                  FilledButton.tonalIcon(
                    key: const Key('chat-search-context-jump'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: () {
                      if (_current(match)) widget.onJump(match);
                    },
                    icon: const Icon(Icons.north_east_rounded, size: 18),
                    label: Text(strings.Chat_search_jump),
                  )
                else
                  IconButton.filledTonal(
                    key: const Key('chat-search-context-jump'),
                    tooltip: strings.Chat_search_jump,
                    onPressed: () {
                      if (_current(match)) widget.onJump(match);
                    },
                    icon: const Icon(Icons.north_east_rounded, size: 20),
                  ),
              ],
            ),
          ),
          if (multiple && !compact)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 20, end: 8),
              child: Row(
                children: [
                  if (roomy) ...[
                    ConstrainedBox(
                      constraints:
                          BoxConstraints(maxWidth: constraints.maxWidth * .46),
                      child: Text(strings.Chat_search_in_message,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                      child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: count)),
                  ...controls,
                ],
              ),
            ),
          const Divider(height: 1),
          Expanded(
            child: SingleChildScrollView(
              key: const Key('chat-search-context-scroll'),
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _nearby(match.messageIndex - 1, previous: true),
                  Container(
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      borderRadius:
                          BorderRadius.circular(ChatReadingStyle.messageRadius),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                            user
                                ? strings.Chat_search_you
                                : strings.Chat_search_assistant,
                            style: theme.textTheme.labelLarge
                                ?.copyWith(color: colors.primary)),
                        const SizedBox(height: 8),
                        _passage(match, constraints.biggest),
                      ],
                    ),
                  ),
                  _nearby(match.messageIndex + 1, previous: false),
                ],
              ),
            ),
          ),
        ],
      );
    });
  }
}
