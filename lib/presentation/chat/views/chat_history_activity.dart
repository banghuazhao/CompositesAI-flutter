import 'dart:math' as math;

import 'package:domain/chat/entities/chat.dart';
import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../viewModels/chat_view_model.dart';
import 'chat_history_confirmation.dart';

/// The page keeps the progress of confirmed work when Scaffold removes its
/// closed drawer. No titles, messages, or callbacks into the old drawer remain.
class ChatHistoryActivity extends ChangeNotifier {
  ChatHistoryActivity(this.session);

  final Object session;
  ChatHistoryAction? _action;
  bool _confirming = false;
  bool _running = false;
  bool _stopping = false;
  bool _undo = false;
  int _total = 0;
  int _processed = 0;
  Set<String> _changed = const {};
  Set<String> _remaining = const {};

  bool get visible => _action != null;
  bool get busy => _running;

  bool _current(ChatViewModel model) =>
      !model.isDisposed && session == model.chatSessionKey && model.isLoggedIn;

  void dismiss() {
    if (busy || !visible) return;
    _action = null;
    _changed = _remaining = const {};
    notifyListeners();
  }

  void stop() {
    if (!_running || _stopping) return;
    _stopping = true;
    notifyListeners();
  }

  /// Null denotes a cancelled confirmation. A failed write returns an empty
  /// set so the caller can keep the selection and offer a fresh review.
  Future<Set<String>?> change(BuildContext context, ChatViewModel model,
      List<Chat> targets, ChatHistoryAction action,
      {bool single = false}) async {
    if (busy ||
        _confirming ||
        !_current(model) ||
        targets.isEmpty ||
        !context.mounted) {
      return null;
    }
    final seen = <String>{};
    targets = targets.where((c) => c.id.isNotEmpty && seen.add(c.id)).toList();
    if (targets.isEmpty) return null;
    final interrupts = action == ChatHistoryAction.archive &&
        model.isSendingMessage &&
        targets.any((c) => c.id == model.selectedChat?.id);
    if (!single || action == ChatHistoryAction.delete || interrupts) {
      final archived = model.showingArchivedChats;
      _confirming = true;
      try {
        final choice = await confirmChatHistoryChange(
            context, model, targets, action,
            single: single);
        if (choice == null ||
            !context.mounted ||
            !_current(model) ||
            archived != model.showingArchivedChats) {
          return null;
        }
        action = choice;
      } finally {
        _confirming = false;
      }
    }
    final ids = targets.map((chat) => chat.id).toSet();
    return _run(model, action, ids, targets: targets);
  }

  Future<void> undo(ChatViewModel model) async {
    if (!_current(model) || busy || _confirming || !model.canUndoChatArchive) {
      return;
    }
    final ids = _undo ? _remaining : _changed;
    if (ids.isEmpty || (!_undo && _action != ChatHistoryAction.archive)) return;
    await _run(model, ChatHistoryAction.restore, ids);
  }

  Future<Set<String>> _run(
      ChatViewModel model, ChatHistoryAction action, Set<String> ids,
      {List<Chat>? targets}) async {
    _action = action;
    _running = true;
    _undo = targets == null;
    _stopping = false;
    _processed = 0;
    _total = ids.length;
    _changed = const {};
    _remaining = ids;
    notifyListeners();
    void progress(int processed, int succeeded) {
      if (!_current(model)) return;
      _processed = processed;
      notifyListeners();
    }

    bool shouldStop() => _stopping || !_current(model);
    try {
      final changed = targets == null
          ? await model.undoChatArchive(ids,
              onProgress: progress, shouldStop: shouldStop)
          : await model.changeChatHistory(targets,
              action: action, onProgress: progress, shouldStop: shouldStop);
      if (!_current(model)) return const {};
      _changed = changed;
      _remaining = ids.difference(changed);
      return changed;
    } finally {
      _running = false;
      if (!_current(model)) {
        _action = null;
        _remaining = _changed = const {};
      }
      notifyListeners();
    }
  }
}

/// A shared inline receipt makes single-row and multi-select operations behave
/// the same, including when a user goes back to the list mid-operation.
class ChatHistoryNotice extends StatelessWidget {
  const ChatHistoryNotice({
    super.key,
    required this.activity,
    required this.model,
    required this.chats,
    required this.onRetry,
    required this.onView,
  });
  final ChatHistoryActivity activity;
  final ChatViewModel model;
  final List<Chat> chats;
  final void Function(ChatHistoryAction action, List<Chat> rows) onRetry;
  final ValueChanged<bool> onView;

  @override
  Widget build(BuildContext context) {
    final action = activity._action;
    if (action == null) return const SizedBox.shrink();
    final s = S.maybeOf(context) ?? S();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final count = activity._changed.length;
    final left = activity._remaining;
    final running = activity._running;
    final warning = !running && left.isNotEmpty;
    final foreground =
        warning ? colors.onTertiaryContainer : colors.onSecondaryContainer;
    final done = switch (action) {
      ChatHistoryAction.archive => s.Chat_history_archived_count(count),
      ChatHistoryAction.restore => s.Chat_history_restored_count(count),
      ChatHistoryAction.delete => s.Chat_history_deleted_count(count),
    };
    final verb = switch (action) {
      ChatHistoryAction.archive => s.Chat_history_archiving,
      ChatHistoryAction.restore => s.Chat_history_restoring,
      ChatHistoryAction.delete => s.Chat_history_deleting,
    };
    final stopped = activity._stopping
        ? math.min(left.length, activity._total - activity._processed)
        : 0;
    final failed = left.length - stopped;
    final retry = warning && !activity._undo
        ? chats.where((c) => left.contains(c.id)).toList()
        : const <Chat>[];
    final canUndo = model.canUndoChatArchive &&
        (action == ChatHistoryAction.archive && count > 0 ||
            activity._undo && left.isNotEmpty);
    final viewArchive = action == ChatHistoryAction.archive;
    final canView = count > 0 &&
        action != ChatHistoryAction.delete &&
        viewArchive != model.showingArchivedChats;
    final progress = '$verb  ${activity._processed} / ${activity._total}';
    final title = running
        ? (activity._stopping ? s.Chat_history_stop_after : progress)
        : [
            if (count > 0) done,
            if (failed > 0) s.Chat_history_failed_count(failed),
            if (stopped > 0) s.Chat_history_stopped_count(stopped),
          ].join(' · ');
    return Semantics(
      container: true,
      liveRegion: true,
      child: Material(
        color: warning ? colors.tertiaryContainer : colors.secondaryContainer,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 6, 4),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              if (!running) ...[
                Icon(
                    warning
                        ? Icons.info_outline_rounded
                        : Icons.check_circle_outline_rounded,
                    color: foreground,
                    size: 20),
                const SizedBox(width: 8),
              ],
              Expanded(
                  child: Text(title,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(color: foreground))),
              if (!running)
                IconButton(
                  key: const Key('chat-history-dismiss-result'),
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  icon: const Icon(Icons.close_rounded, size: 20),
                  color: foreground,
                  onPressed: activity.dismiss,
                )
              else if (activity._total > 1)
                TextButton(
                    key: const Key('chat-history-stop'),
                    onPressed: activity._stopping ||
                            activity._processed >= activity._total
                        ? null
                        : activity.stop,
                    child: Text(s.Chat_history_stop)),
            ]),
            if (running)
              Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(0, 8, 10, 10),
                  child: LinearProgressIndicator(
                      value: activity._processed / activity._total,
                      borderRadius: BorderRadius.circular(5)))
            else if (canUndo || canView || retry.isNotEmpty)
              Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Wrap(spacing: 4, children: [
                    if (retry.isNotEmpty)
                      TextButton(
                          key: const Key('chat-history-retry'),
                          onPressed: () => onRetry(action, retry),
                          child: Text(s.Chat_history_retry)),
                    if (canUndo)
                      TextButton.icon(
                          key: const Key('chat-history-undo'),
                          onPressed: () => activity.undo(model),
                          icon: const Icon(Icons.undo_rounded, size: 18),
                          label: Text(s.Chat_history_undo_archive)),
                    if (canView && retry.isEmpty)
                      TextButton(
                          key: const Key('chat-history-view-results'),
                          onPressed: () => onView(viewArchive),
                          child: Text(viewArchive
                              ? s.Chat_history_view_archived
                              : s.Chat_history_view_history)),
                  ])),
          ]),
        ),
      ),
    );
  }
}
