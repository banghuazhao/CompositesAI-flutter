import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../model/chat_message_search.dart';
import '../viewModels/chat_view_model.dart';
import 'chat_layout.dart';

/// Keep navigation scoped to the conversation that produced the results.
/// Check the active branch when stepping, reusing unchanged text matches.
class ChatSearchNavigation {
  const ChatSearchNavigation._(
      this._scope, this.selection, this.index, this.count, this._cache);

  final Object _scope;
  final ChatSearchSelection selection;
  final int index;
  final int count;
  final ChatMessageSearchCache _cache;

  static Object _scopeOf(ChatViewModel model) => (
        model.chatSessionKey,
        model.chatSelectionRevision,
        model.selectedChat?.id,
        model.messages.length,
      );

  bool isCurrent(ChatViewModel model) =>
      !model.isDisposed &&
      model.isLoggedIn &&
      !model.isLoadingMessages &&
      !model.isChangingBranch &&
      _scope == _scopeOf(model) &&
      selection.match.isCurrent(model.messages);

  static ChatSearchNavigation? locate(
    ChatViewModel model,
    ChatSearchSelection result, {
    int step = 0,
    ChatMessageSearchCache? cache,
  }) {
    if (!result.match.isCurrent(model.messages) ||
        result.match.pattern.pattern != RegExp.escape(result.query.trim())) {
      return null;
    }
    cache ??= ChatMessageSearchCache();
    final found =
        cache.find(model.messages, result.query, filter: result.filter);
    final matches =
        result.newestFirst ? found.reversed.toList(growable: false) : found;
    final current = matches
        .indexWhere((item) => item.messageIndex == result.match.messageIndex);
    if (current < 0) return null;
    final next = (current + step) % matches.length;
    final selection = ChatSearchSelection(
        query: result.query,
        filter: result.filter,
        newestFirst: result.newestFirst,
        match: step == 0
            ? matches[next].atOccurrence(result.match.occurrenceIndex)
            : matches[next]);
    return ChatSearchNavigation._(
        _scopeOf(model), selection, next, matches.length, cache);
  }

  ChatSearchNavigation? move(ChatViewModel model, int step) => isCurrent(model)
      ? locate(model, selection, step: step, cache: _cache)
      : null;
}

class ChatSearchToolbar extends StatelessWidget implements PreferredSizeWidget {
  const ChatSearchToolbar({
    super.key,
    required this.navigation,
    required this.onResults,
    required this.onRestore,
    required this.onStep,
    required this.onClose,
  });

  final ChatSearchNavigation navigation;
  final VoidCallback onResults;
  final VoidCallback onRestore;
  final ValueChanged<int> onStep;
  final VoidCallback onClose;

  @override
  Size get preferredSize => const Size.fromHeight(52);

  @override
  Widget build(BuildContext context) {
    final strings = S.maybeOf(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final multiple = navigation.count > 1;
    final query = navigation.selection.query.trim();
    final width = MediaQuery.sizeOf(context).width;
    final compact =
        width < 380 || MediaQuery.textScalerOf(context).scale(14) > 20;
    final count = Semantics(
      liveRegion: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text('${navigation.index + 1} / ${navigation.count}',
            key: const Key('chat-search-position'),
            style: theme.textTheme.labelLarge
                ?.copyWith(color: scheme.onSurfaceVariant)),
      ),
    );
    return Material(
      color: scheme.surfaceContainerLow,
      child: SizedBox(
        height: preferredSize.height,
        child: Padding(
          padding: EdgeInsets.symmetric(
              horizontal:
                  width < 360 ? 4 : ChatLayout.horizontalPaddingFor(width) - 8),
          child: Row(
            children: [
              IconButton(
                key: const Key('chat-search-restore'),
                tooltip: strings?.Chat_search_restore_reading ??
                    'Return to reading position',
                onPressed: onRestore,
                icon: const Icon(Icons.undo_rounded, size: 21),
              ),
              Expanded(
                child: Tooltip(
                  message: strings?.Chat_find_in_chat ?? 'Find in chat',
                  child: InkWell(
                    key: const Key('chat-search-return'),
                    onTap: onResults,
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      height: 48,
                      child: Row(
                        children: [
                          if (!compact || width < 360) ...[
                            Icon(Icons.manage_search_rounded,
                                color: scheme.primary),
                            const SizedBox(width: 6),
                          ],
                          if (width >= 360)
                            Expanded(
                              child: Text(query,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall
                                      ?.copyWith(color: scheme.primary)),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              ConstrainedBox(
                constraints:
                    BoxConstraints(minWidth: 48, maxWidth: compact ? 64 : 112),
                child: navigation.count < 3
                    ? count
                    : PopupMenuButton<int>(
                        key: const Key('chat-search-edges'),
                        tooltip: strings?.Chat_search_jump ?? 'Go to message',
                        onSelected: (index) => onStep(index - navigation.index),
                        itemBuilder: (_) => [
                          PopupMenuItem(
                              enabled: navigation.index > 0,
                              value: 0,
                              child: Text(strings?.Chat_search_first ??
                                  'First result')),
                          PopupMenuItem(
                              enabled: navigation.index < navigation.count - 1,
                              value: navigation.count - 1,
                              child: Text(
                                  strings?.Chat_search_last ?? 'Last result')),
                        ],
                        child: SizedBox(
                          height: 48,
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Flexible(child: count),
                            const Icon(Icons.expand_more_rounded, size: 16),
                          ]),
                        ),
                      ),
              ),
              IconButton(
                key: const Key('chat-search-previous'),
                tooltip: strings?.Chat_search_previous ??
                    'Previous matching message',
                onPressed: multiple ? () => onStep(-1) : null,
                icon: const Icon(Icons.keyboard_arrow_up_rounded),
              ),
              IconButton(
                key: const Key('chat-search-next'),
                tooltip: strings?.Chat_search_next ?? 'Next matching message',
                onPressed: multiple ? () => onStep(1) : null,
                icon: const Icon(Icons.keyboard_arrow_down_rounded),
              ),
              IconButton(
                key: const Key('chat-search-exit'),
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
