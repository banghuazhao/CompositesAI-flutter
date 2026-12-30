import 'package:domain/chat/entities/message.dart';
import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../model/chat_quote.dart';
import '../viewModels/chat_view_model.dart';
import 'chat_layout.dart';
import 'chat_turn_sheet.dart';

class _Point {
  _Point(this.index, this.message) : content = message.content;

  final int index;
  final Message message;
  final String content;

  bool matches(List<Message> messages) =>
      identical(messages.elementAtOrNull(index), message) &&
      content == message.content;
}

Object _scope(ChatViewModel model) => (
      model.chatSessionKey,
      model.chatSelectionRevision,
      model.selectedChat?.id,
      model.messages.length,
    );

bool _current(ChatViewModel model, Object scope) =>
    !model.isDisposed &&
    model.isLoggedIn &&
    model.selectedChat != null &&
    !model.isLoadingMessages &&
    !model.isChangingBranch &&
    _scope(model) == scope;

/// The index refers to the active branch, never a hidden answer variant.
/// Only hold a return point while viewing the source of a particular quote.
class ChatTurnNavigation {
  ChatTurnNavigation._(this._owner, this._target, [this._reply])
      : _scopeKey = _scope(_owner);

  factory ChatTurnNavigation.source(
          ChatViewModel model, int index, int reply) =>
      ChatTurnNavigation._(model, _Point(index, model.messages[index]),
          _Point(reply, model.messages[reply]));

  final ChatViewModel _owner;
  final Object _scopeKey;
  final _Point _target;
  final _Point? _reply;
  int get index => _target.index;
  bool get viewingSource => _reply != null;

  bool isCurrent(ChatViewModel model) =>
      identical(model, _owner) &&
      _current(model, _scopeKey) &&
      _target.matches(model.messages) &&
      (_reply?.matches(model.messages) ?? true);

  late final _questions = [
    for (final (i, message) in _owner.messages.indexed)
      if (message.role == 'user') i,
  ];
  late final int _ordinal = _questions.indexOf(index);

  ChatTurnNavigation? _move(int step) {
    if (!isCurrent(_owner)) return null;
    if (_reply != null) return ChatTurnNavigation._(_owner, _reply);
    final next = _questions.elementAtOrNull(_ordinal + step);
    if (next == null) return null;
    return ChatTurnNavigation._(_owner, _Point(next, _owner.messages[next]));
  }
}

Future<ChatTurnNavigation?> showChatTurns(
    BuildContext context, ChatViewModel model,
    {int? selectedIndex}) {
  final strings = S.maybeOf(context) ?? S();
  final scope = _scope(model);
  final questions = [
    for (final (i, message) in model.messages.indexed)
      if (message.role == 'user') _Point(i, message),
  ];
  return showChatTurnSheet<ChatTurnNavigation>(
    context,
    model: model,
    title: strings.Chat_turns,
    isCurrent: () =>
        _current(model, scope) &&
        questions.every((turn) => turn.matches(model.messages)),
    builder: (context, select) {
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      return ListView.separated(
        key: const Key('chat-turns-list'),
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
        shrinkWrap: true,
        itemCount: questions.length,
        separatorBuilder: (_, __) => const SizedBox(height: 4),
        itemBuilder: (context, index) {
          final number = questions.length - index;
          final turn = questions[number - 1];
          final selected = selectedIndex == turn.index;
          final skip = chatDraftQuoteLength(turn.content);
          final question = turn.content.substring(skip).trim();
          return Material(
            color:
                selected ? colors.primaryContainer : colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              key: ValueKey('chat-turn-${turn.index}'),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              selected: selected,
              onTap: () => select(ChatTurnNavigation._(model, turn)),
              leading: CircleAvatar(
                radius: 16,
                backgroundColor: selected ? colors.primary : colors.surface,
                foregroundColor: selected ? colors.onPrimary : colors.primary,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: FittedBox(child: Text('$number')),
                ),
              ),
              title: Text(
                  question.isEmpty
                      ? strings.Chat_attachment_count(turn.message.files.length)
                      : question,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(height: 1.45)),
              trailing: Icon(
                  skip > 0
                      ? Icons.format_quote_rounded
                      : Icons.chevron_right_rounded,
                  color: selected ? colors.primary : colors.onSurfaceVariant,
                  size: 20),
            ),
          );
        },
      );
    },
  );
}

class ChatTurnToolbar extends StatelessWidget implements PreferredSizeWidget {
  const ChatTurnToolbar({
    super.key,
    required this.navigation,
    required this.onShowTurns,
    required this.onNavigate,
    required this.onClose,
  });

  final ChatTurnNavigation navigation;
  final VoidCallback onShowTurns;
  final ValueChanged<ChatTurnNavigation> onNavigate;
  final VoidCallback onClose;

  @override
  Size get preferredSize => const Size.fromHeight(52);

  @override
  Widget build(BuildContext context) {
    final strings = S.maybeOf(context) ?? S();
    final colors = Theme.of(context).colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final source = navigation.viewingSource;
    void move(int step) {
      final next = navigation._move(step);
      if (next != null) onNavigate(next);
    }

    return Material(
      color: colors.surfaceContainerLow,
      child: SizedBox(
        height: preferredSize.height,
        child: Padding(
          padding: EdgeInsets.symmetric(
              horizontal: ChatLayout.horizontalPaddingFor(width) - 8),
          child: Row(children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: Key(source ? 'chat-back-to-reply' : 'chat-turns-return'),
                  onPressed: source ? () => move(0) : onShowTurns,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(48, 48),
                  ),
                  icon: Icon(
                      source
                          ? Icons.subdirectory_arrow_left_rounded
                          : Icons.format_list_numbered_rounded,
                      size: 20),
                  label: Text(
                      source ? strings.Chat_back_to_reply : strings.Chat_turns,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                ),
              ),
            ),
            if (!source) ...[
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: width * .23),
                child: Semantics(
                  liveRegion: true,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                        '${navigation._ordinal + 1} / ${navigation._questions.length}',
                        key: const Key('chat-turn-position'),
                        style: Theme.of(context).textTheme.labelLarge),
                  ),
                ),
              ),
              IconButton(
                key: const Key('chat-turn-previous'),
                tooltip: strings.Chat_previous_turn,
                onPressed: navigation._ordinal > 0 ? () => move(-1) : null,
                icon: const Icon(Icons.keyboard_arrow_up_rounded),
              ),
              IconButton(
                key: const Key('chat-turn-next'),
                tooltip: strings.Chat_next_turn,
                onPressed:
                    navigation._ordinal + 1 < navigation._questions.length
                        ? () => move(1)
                        : null,
                icon: const Icon(Icons.keyboard_arrow_down_rounded),
              ),
            ],
            IconButton(
              key: const Key('chat-turn-exit'),
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              onPressed: onClose,
              icon: const Icon(Icons.close_rounded, size: 20),
            ),
          ]),
        ),
      ),
    );
  }
}
