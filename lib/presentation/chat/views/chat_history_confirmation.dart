import 'package:domain/chat/entities/chat.dart';
import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/util/app_theme.dart';

import '../viewModels/chat_view_model.dart';
import 'chat_history_sheet.dart';

/// Confirms a snapshot of the selection. The caller applies only the returned
/// action, which can be different when the user chooses to archive instead.
Future<ChatHistoryAction?> confirmChatHistoryChange(
  BuildContext context,
  ChatViewModel model,
  List<Chat> targets,
  ChatHistoryAction action, {
  bool single = false,
}) async {
  final ids = <String>{};
  final chats =
      targets.where((chat) => chat.id.isNotEmpty && ids.add(chat.id)).toList();
  if (chats.isEmpty || model.isDisposed) return null;

  Object scope() => (
        model.showingArchivedChats,
        model.selectedChatFolder?.id,
        model.chatSearchQuery
      );
  final original = scope();
  final result = await showHistorySheet<ChatHistoryAction>(
    context: context,
    model: model,
    trackSelection: true,
    showDragHandle: true,
    builder: (_) => _Confirmation(
      model: model,
      chats: chats,
      action: action,
      single: single && chats.length == 1,
      offerArchive:
          action == ChatHistoryAction.delete && !model.showingArchivedChats,
    ),
  );
  return result != null && original == scope() ? result : null;
}

class _Confirmation extends StatefulWidget {
  const _Confirmation({
    required this.model,
    required this.chats,
    required this.action,
    required this.single,
    required this.offerArchive,
  });

  final ChatViewModel model;
  final List<Chat> chats;
  final ChatHistoryAction action;
  final bool single;
  final bool offerArchive;

  @override
  State<_Confirmation> createState() => _ConfirmationState();
}

class _ConfirmationState extends State<_Confirmation> {
  static const _preview = 3;
  bool _expanded = false;

  void _finish(ChatHistoryAction? choice) {
    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context, choice);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.maybeOf(context) ?? S();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final model = widget.model;
    final chats = widget.chats;
    final count = chats.length;
    final deleting = widget.action == ChatHistoryAction.delete;
    final singleDelete = widget.single && deleting;
    final title = chats.first.title.trim();
    final (heading, help, confirm, icon) = switch (widget.action) {
      ChatHistoryAction.archive => (
          s.Chat_history_archive_confirm,
          s.Chat_history_archive_help(count),
          s.Chat_archive,
          Icons.archive_outlined,
        ),
      ChatHistoryAction.restore => (
          s.Chat_history_restore_confirm,
          s.Chat_history_restore_help(count),
          s.Chat_restore,
          Icons.unarchive_outlined,
        ),
      ChatHistoryAction.delete => (
          singleDelete
              ? s.Chat_delete_chat_title
              : s.Chat_history_delete_confirm,
          !singleDelete
              ? s.Chat_history_delete_help(count)
              : title.isEmpty
                  ? s.Chat_delete_untitled_chat_message
                  : s.Chat_delete_chat_message(title),
          s.Chat_delete,
          Icons.delete_outline_rounded,
        ),
    };
    final interrupted = widget.action != ChatHistoryAction.restore &&
        model.isSendingMessage &&
        chats.any((chat) => chat.id == model.selectedChat?.id);
    final drafts =
        deleting ? chats.where((chat) => model.hasDraft(chat.id)).length : 0;
    final favorites = deleting ? model.chatCollections : null;
    final saved = favorites == null
        ? 0
        : chats.where((chat) => favorites.isFavorite(chat.id)).length;
    final warnings = [
      if (interrupted) s.Chat_history_interrupt,
      if (drafts > 0) s.Chat_history_delete_drafts(drafts),
      if (saved > 0) s.Chat_history_delete_favorites(saved),
    ];
    final header = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(icon, color: deleting ? colors.error : colors.primary, size: 26),
          const SizedBox(width: 12),
          Expanded(
              child: Semantics(
            header: true,
            namesRoute: true,
            child: Text(heading, style: theme.textTheme.titleLarge),
          )),
        ]),
        const SizedBox(height: 12),
        Text(help,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: colors.onSurfaceVariant)),
        if (warnings.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (final warning in warnings)
            Semantics(
              liveRegion: true,
              child: Text(warning,
                  style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.error, fontWeight: FontWeight.w600)),
            ),
        ],
        if (widget.offerArchive)
          Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const Key('chat-history-archive-instead'),
                icon: const Icon(Icons.archive_outlined),
                label: Text(s.Chat_history_archive_instead),
                onPressed: () => _finish(ChatHistoryAction.archive),
              ))
        else if (!singleDelete)
          const SizedBox(height: 16),
      ]),
    );

    final actions = Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: OverflowBar(
        alignment: MainAxisAlignment.end,
        overflowAlignment: OverflowBarAlignment.end,
        spacing: 12,
        children: [
          TextButton(
            key: const Key('chat-history-cancel'),
            onPressed: () => _finish(null),
            child: Text(s.Chat_cancel),
          ),
          FilledButton(
            key: const Key('chat-history-confirm'),
            style: deleting
                ? FilledButton.styleFrom(
                    backgroundColor: colors.error,
                    foregroundColor: colors.onError)
                : null,
            onPressed: () => _finish(widget.action),
            child: Text(confirm, textAlign: TextAlign.center),
          ),
        ],
      ),
    );
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .82),
        child: LayoutBuilder(builder: (_, constraints) {
          // Keep the buttons reachable even in a short landscape window.
          final inline = constraints.maxHeight <
              12 * MediaQuery.textScalerOf(context).scale(14);
          return Column(mainAxisSize: MainAxisSize.min, children: [
            Flexible(
                child: CustomScrollView(
              key: const Key('chat-history-review'),
              shrinkWrap: true,
              slivers: [
                SliverToBoxAdapter(child: header),
                if (!singleDelete) ..._previewRows(s, theme),
                if (inline) SliverToBoxAdapter(child: actions),
              ],
            )),
            if (!inline) actions,
          ]);
        }),
      ),
    );
  }

  List<Widget> _previewRows(S s, ThemeData theme) {
    final chats = widget.chats;
    final count = chats.length;
    final colors = theme.colorScheme;
    return [
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        sliver: DecoratedSliver(
          decoration: BoxDecoration(
            color: colors.surfaceContainer,
            borderRadius: BorderRadius.circular(AppRadii.md),
          ),
          sliver: SliverList.builder(
            itemCount: _expanded ? count : count.clamp(0, _preview),
            itemBuilder: (_, index) {
              final chat = chats[index];
              final name = chat.title.trim();
              return Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                child: Row(children: [
                  Text('${index + 1}',
                      style: theme.textTheme.labelMedium
                          ?.copyWith(color: colors.onSurfaceVariant)),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Text(name.isEmpty ? s.Chat_untitled_chat : name,
                          style: theme.textTheme.bodyMedium)),
                ]),
              );
            },
          ),
        ),
      ),
      if (count > _preview)
        SliverToBoxAdapter(
            child: TextButton(
          key: const Key('chat-history-review-all'),
          onPressed: () => setState(() => _expanded = !_expanded),
          child: Text(_expanded
              ? s.Chat_history_show_less
              : s.Chat_history_review_all(count)),
        )),
    ];
  }
}
