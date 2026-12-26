import 'dart:async';

import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_folder.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/util/app_theme.dart';

import '../model/chat_history_groups.dart';
import '../viewModels/chat_view_model.dart';
import 'chat_draft_badge.dart';
import 'chat_history_toolbar.dart';

/// Shows Share Chat dialog. Copy Link button calls [viewModel].copyShareLink([chat]).
Future<void> showShareChatDialog(
  BuildContext context,
  ChatViewModel viewModel,
  Chat chat,
) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: Text(S.maybeOf(context)?.Chat_share_chat ?? 'Share chat'),
      content: Text(
        S.maybeOf(context)?.Chat_share_chat_description ??
            'Messages you send after creating your link won’t be shared. Anyone with the URL can view this chat.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(S.maybeOf(context)?.Chat_cancel ?? 'Cancel'),
        ),
        FilledButton.icon(
          icon: const Icon(Icons.link, size: 18),
          label: Text(S.maybeOf(context)?.Chat_copy_link ?? 'Copy link'),
          onPressed: () async {
            final success = await viewModel.copyShareLink(chat);
            if (!dialogContext.mounted) return;
            Navigator.of(dialogContext).pop();
            if (!context.mounted || !success) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  S.maybeOf(context)?.Chat_link_copied ??
                      'Link copied to clipboard',
                ),
              ),
            );
          },
        ),
      ],
    ),
  );
}

/// Returns the new title if the user confirms, or null if cancelled.
Future<String?> showRenameDialog(
  BuildContext context,
  String currentTitle,
) async {
  final controller = TextEditingController(text: currentTitle);
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: Text(S.maybeOf(context)?.Chat_rename_chat ?? 'Rename chat'),
      content: TextField(
        controller: controller,
        decoration: InputDecoration(
          labelText: S.maybeOf(context)?.Chat_chat_title ?? 'Title',
          border: const OutlineInputBorder(),
        ),
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        onSubmitted: (_) =>
            Navigator.of(dialogContext).pop(controller.text.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(S.maybeOf(context)?.Chat_cancel ?? 'Cancel'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.of(dialogContext).pop(controller.text.trim()),
          child: Text(S.maybeOf(context)?.Chat_save ?? 'Save'),
        ),
      ],
    ),
  );
}

Future<bool> _confirmDeleteChat(BuildContext context, Chat chat) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: Text(S.maybeOf(context)?.Chat_delete_chat_title ?? 'Delete chat?'),
      content: Text(
        chat.title.trim().isEmpty
            ? (S.maybeOf(context)?.Chat_delete_untitled_chat_message ??
                'Delete this chat? This cannot be undone.')
            : (S.maybeOf(context)?.Chat_delete_chat_message(chat.title) ??
                'Delete “${chat.title}”? This cannot be undone.'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(S.maybeOf(context)?.Chat_cancel ?? 'Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(dialogContext).colorScheme.error,
            foregroundColor: Theme.of(dialogContext).colorScheme.onError,
          ),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(S.maybeOf(context)?.Chat_delete ?? 'Delete'),
        ),
      ],
    ),
  );
  return confirmed == true;
}

Future<String?> _showTextInputDialog(
  BuildContext context, {
  required String title,
  required String label,
  String initialValue = '',
}) {
  final controller = TextEditingController(text: initialValue);
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (_) =>
            Navigator.of(dialogContext).pop(controller.text.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(S.maybeOf(context)?.Chat_cancel ?? 'Cancel'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.of(dialogContext).pop(controller.text.trim()),
          child: Text(S.maybeOf(context)?.Chat_save ?? 'Save'),
        ),
      ],
    ),
  );
}

Future<void> _showMoveToFolderSheet(
  BuildContext context,
  ChatViewModel viewModel,
  Chat chat,
) async {
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      final folders = viewModel.chatFolders;
      return SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
          children: [
            ListTile(
              title: Text(
                S.maybeOf(context)?.Chat_move_to_folder ?? 'Move to folder',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.create_new_folder_outlined),
              title: Text(S.maybeOf(context)?.Chat_new_folder ?? 'New folder'),
              onTap: () async {
                Navigator.pop(sheetContext);
                final name = await _showTextInputDialog(
                  context,
                  title: S.maybeOf(context)?.Chat_new_folder ?? 'New folder',
                  label: S.maybeOf(context)?.Chat_folder_name ?? 'Folder name',
                );
                if (name != null && name.trim().isNotEmpty) {
                  await viewModel.createFolderAndMoveChat(chat, name);
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.folder_off_outlined),
              title: Text(
                S.maybeOf(context)?.Chat_remove_from_folder ??
                    'Remove from folder',
              ),
              enabled: chat.folderId != null && chat.folderId!.isNotEmpty,
              onTap: () {
                Navigator.pop(sheetContext);
                viewModel.moveChatToFolder(chat, null);
              },
            ),
            const Divider(height: 24),
            if (folders.isEmpty)
              ListTile(
                enabled: false,
                title: Text(
                  S.maybeOf(context)?.Chat_no_folders ?? 'No folders yet',
                  style: TextStyle(
                    color: Theme.of(sheetContext).colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              ...folders.map(
                (folder) => ListTile(
                  leading: Icon(
                    chat.folderId == folder.id
                        ? Icons.folder
                        : Icons.folder_outlined,
                  ),
                  title: Text(folder.name, overflow: TextOverflow.ellipsis),
                  trailing: chat.folderId == folder.id
                      ? Icon(
                          Icons.check_rounded,
                          color: Theme.of(sheetContext).colorScheme.primary,
                        )
                      : null,
                  onTap: () {
                    Navigator.pop(sheetContext);
                    viewModel.moveChatToFolder(chat, folder.id);
                  },
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _ChatListTile extends StatefulWidget {
  const _ChatListTile({
    super.key,
    required this.chat,
    required this.highlight,
    required this.archived,
    required this.viewModel,
    required this.isSelected,
    required this.isPinned,
    required this.onSelect,
    required this.onAction,
  });

  final Chat chat;
  final RegExp? highlight;
  final ChatViewModel viewModel;
  final bool isSelected;
  final bool isPinned;
  final bool archived;
  final VoidCallback onSelect;
  final Future<void> Function(String action) onAction;

  @override
  State<_ChatListTile> createState() => _ChatListTileState();
}

class _ChatListTileState extends State<_ChatListTile> {
  final _menu = GlobalKey<PopupMenuButtonState<String>>();

  TextSpan _title(String title, ColorScheme colors) {
    final pattern = widget.highlight;
    if (pattern == null) return TextSpan(text: title);
    final spans = <TextSpan>[];
    var start = 0;
    for (final match in pattern.allMatches(title)) {
      spans.add(TextSpan(text: title.substring(start, match.start)));
      spans.add(TextSpan(
        text: match.group(0),
        style: TextStyle(
          color: colors.onPrimaryContainer,
          backgroundColor: colors.primary.withValues(alpha: 0.13),
          fontWeight: FontWeight.w700,
        ),
      ));
      start = match.end;
    }
    spans.add(TextSpan(text: title.substring(start)));
    return TextSpan(children: spans);
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.maybeOf(context) ?? S();
    final scheme = Theme.of(context).colorScheme;
    final chat = widget.chat;
    final selected = widget.isSelected;
    final isPinned = widget.isPinned;
    final title = chat.title.trim().isEmpty
        ? strings.Chat_untitled_chat
        : chat.title.trim();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
      child: Material(
        color: selected ? scheme.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadii.md),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onSelect,
          onLongPress: () => _menu.currentState?.showButtonMenu(),
          child: Semantics(
            selected: selected,
            button: true,
            child: Row(
              children: [
                SizedBox(
                  width: 16,
                  child: selected
                      ? Center(
                          child: Container(
                            width: 3,
                            height: 21,
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        )
                      : null,
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          _title(title, scheme),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.bodyLarge?.copyWith(
                                    fontSize: 15,
                                    height: 1.35,
                                    letterSpacing: 0,
                                    color: selected
                                        ? scheme.onPrimaryContainer
                                        : scheme.onSurface,
                                    fontWeight: selected
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                        ),
                        ChatDraftBadge(
                            viewModel: widget.viewModel, chatId: chat.id),
                      ],
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  key: _menu,
                  onOpened: () => FocusScope.of(context).unfocus(),
                  tooltip:
                      S.maybeOf(context)?.Chat_chat_options ?? 'Chat options',
                  padding: EdgeInsets.zero,
                  icon: Icon(Icons.more_horiz_rounded,
                      color: scheme.onSurfaceVariant),
                  onSelected: widget.onAction,
                  itemBuilder: (context) => [
                    if (!widget.archived)
                      PopupMenuItem(
                        value: 'pin',
                        child: _MenuRow(
                          icon: Icons.push_pin_outlined,
                          label: isPinned
                              ? S.maybeOf(context)?.Chat_unpin ?? 'Unpin'
                              : S.maybeOf(context)?.Chat_pin ?? 'Pin',
                        ),
                      ),
                    PopupMenuItem(
                      value: 'rename',
                      child: _MenuRow(
                        icon: Icons.edit_outlined,
                        label: S.maybeOf(context)?.Chat_rename ?? 'Rename',
                      ),
                    ),
                    PopupMenuItem(
                      value: 'share',
                      child: _MenuRow(
                        icon: Icons.ios_share_outlined,
                        label: S.maybeOf(context)?.Chat_share ?? 'Share',
                      ),
                    ),
                    if (!widget.archived)
                      PopupMenuItem(
                        value: 'folder',
                        child: _MenuRow(
                          icon: Icons.drive_file_move_outline,
                          label: S.maybeOf(context)?.Chat_move_to_folder ??
                              'Move to folder',
                        ),
                      ),
                    PopupMenuItem(
                      value: widget.archived ? 'restore' : 'archive',
                      child: _MenuRow(
                        icon: widget.archived
                            ? Icons.unarchive_outlined
                            : Icons.archive_outlined,
                        label: widget.archived
                            ? strings.Chat_restore
                            : strings.Chat_archive,
                      ),
                    ),
                    const PopupMenuDivider(),
                    PopupMenuItem(
                      value: 'delete',
                      child: _MenuRow(
                        icon: Icons.delete_outline_rounded,
                        label: S.maybeOf(context)?.Chat_delete ?? 'Delete',
                        color: scheme.error,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 12),
        Flexible(
          child: Text(label, style: TextStyle(color: color)),
        ),
      ],
    );
  }
}

class ChatList extends StatelessWidget {
  const ChatList({super.key});

  @override
  Widget build(BuildContext context) {
    final model = context.watch<ChatViewModel>();
    // Discard pending searches, old menu callbacks and expansion state on logout.
    return _HistoryDrawer(
      key: ValueKey((model, model.chatSessionKey)),
      model: model,
    );
  }
}

class _HistoryDrawer extends StatefulWidget {
  const _HistoryDrawer({super.key, required this.model});
  final ChatViewModel model;

  @override
  State<_HistoryDrawer> createState() => _HistoryDrawerState();
}

class _HistoryDrawerState extends State<_HistoryDrawer> {
  // Keep the focused field attached if the keyboard leaves too little space
  // to pin the toolbar above the results.
  final _toolbarKey = GlobalKey();
  final _searchController = TextEditingController();
  final _foldersOpen = <String, bool>{};
  final _draftScroll = ScrollController(keepScrollOffset: false);
  Timer? _searchDebounce;
  bool _pinnedOpen = true;
  bool _showFolders = true;
  bool _showDrafts = false;
  String _localQuery = '';
  late (String, String?, bool) _lastFilter;

  ChatViewModel get model => widget.model;
  (String, String?, bool) get _filter => (
        model.chatSearchQuery,
        model.selectedChatFolder?.id,
        model.showingArchivedChats,
      );
  bool get _scoped =>
      _showDrafts ||
      model.showingArchivedChats ||
      model.selectedChatFolder != null;
  ScrollController get _scroll =>
      _showDrafts ? _draftScroll : model.chatListScrollController;

  @override
  void initState() {
    super.initState();
    _lastFilter = _filter;
    _searchController.text = model.chatSearchQuery;
  }

  @override
  void didUpdateWidget(_HistoryDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A local draft can differ from the last applied query for 350ms.
    // Replace it only when the model's filter changes externally.
    if (_lastFilter == _filter) return;
    _lastFilter = _filter;
    _showDrafts = false;
    _resetDraft(model.chatSearchQuery);
    _returnToTop();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _draftScroll.dispose();
    super.dispose();
  }

  void _resetDraft([String text = '']) {
    _searchDebounce?.cancel();
    _localQuery = '';
    _searchController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _returnToTop() {
    final filter = _filter;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || model.isDisposed || filter != _filter) return;
      final position = _scroll.positions.singleOrNull;
      if (position != null && position.pixels > 0) position.jumpTo(0);
    });
  }

  void _scheduleSearch(String text) {
    _searchDebounce?.cancel();
    if (text.isEmpty) {
      _search('');
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted || model.isDisposed || _lastFilter != _filter) return;
      _search(text);
    });
  }

  void _search(String text) {
    _searchDebounce?.cancel();
    final query = text.trim();
    if (_scoped) {
      if (query == _localQuery) return;
      setState(() => _localQuery = query);
    } else {
      if (model.chatSearchQuery == query) return;
      _lastFilter = (query, null, false);
      model.searchChatHistory(query);
    }
    _returnToTop();
  }

  void _clearSearch() {
    _searchController.clear();
    _search('');
  }

  void _selectTab(ChatHistoryTab tab) {
    FocusScope.of(context).unfocus();
    _resetDraft();
    setState(() => _showDrafts = tab == ChatHistoryTab.drafts);
    if (tab == ChatHistoryTab.archived) {
      model.showArchivedChats();
    } else {
      model.clearChatFilters();
    }
    _lastFilter = _filter;
    _returnToTop();
  }

  void _openFolder(ChatFolder folder) {
    FocusScope.of(context).unfocus();
    _resetDraft();
    model.filterChatsByFolder(folder);
    _lastFilter = _filter;
    _returnToTop();
  }

  void _select(Chat? chat) {
    _searchDebounce?.cancel();
    FocusScope.of(context).unfocus();
    if (chat == null) {
      model.onTapNewChat();
    } else if (model.selectedChat?.id != chat.id) {
      // Reloading the selected chat cancels any answer currently streaming.
      model.selectChat(chat);
    }
    Scaffold.maybeOf(context)?.closeDrawer();
  }

  Future<void> _handleChatAction(
    BuildContext context,
    ChatViewModel viewModel,
    Chat chat,
    String action,
  ) async {
    final session = viewModel.chatSessionKey;
    bool current() =>
        context.mounted &&
        !viewModel.isDisposed &&
        session == viewModel.chatSessionKey;
    if (!current()) return;
    switch (action) {
      case 'delete':
        final confirmed = await _confirmDeleteChat(context, chat);
        if (!confirmed || !current()) return;
        await viewModel.deleteChat(chat);
        break;
      case 'rename':
        final newTitle = await showRenameDialog(context, chat.title);
        if (current() &&
            newTitle != null &&
            newTitle.isNotEmpty &&
            newTitle != chat.title) {
          await viewModel.updateChatTitle(chat, newTitle);
        }
        break;
      case 'pin':
        await viewModel.togglePin(chat);
        break;
      case 'share':
        await showShareChatDialog(context, viewModel, chat);
        break;
      case 'folder':
        await _showMoveToFolderSheet(context, viewModel, chat);
        break;
      case 'restore':
        await viewModel.restoreChat(chat);
        break;
      case 'archive':
        await viewModel.archiveChat(chat);
        break;
    }
  }

  Widget _chatTile(Chat chat, Set<String> pinned, RegExp? highlight) {
    final scope = (model.chatSessionKey, _filter, _showDrafts, _localQuery);
    bool current() =>
        mounted &&
        !model.isDisposed &&
        scope == (model.chatSessionKey, _filter, _showDrafts, _localQuery);
    return _ChatListTile(
      key: ValueKey('chat-history-row-${chat.id}'),
      chat: chat,
      highlight: highlight,
      viewModel: model,
      isSelected: model.selectedChat?.id == chat.id,
      isPinned: pinned.contains(chat.id),
      archived: model.showingArchivedChats,
      onSelect: () {
        if (current()) _select(chat);
      },
      onAction: (action) async {
        if (current()) await _handleChatAction(context, model, chat, action);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = (MediaQuery.sizeOf(context).width - 40).clamp(0.0, 380.0);
    final toolbar = ChatHistoryToolbar(
      key: _toolbarKey,
      controller: _searchController,
      onChanged: _scheduleSearch,
      onSearch: _search,
      onClear: _clearSearch,
      onNewChat: () => _select(null),
      folder: model.selectedChatFolder?.name,
      activeTab: _showDrafts
          ? ChatHistoryTab.drafts
          : model.showingArchivedChats
              ? ChatHistoryTab.archived
              : ChatHistoryTab.all,
      onTab: _selectTab,
    );
    return Drawer(
      width: width,
      backgroundColor: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        child: Padding(
          padding:
              EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: LayoutBuilder(builder: (context, constraints) {
            final pinned = constraints.maxHeight > 280;
            return RefreshIndicator(
              onRefresh: model.refreshChatHistory,
              child: CustomScrollView(
                controller: _scroll,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  if (pinned)
                    PinnedHeaderSliver(child: toolbar)
                  else
                    SliverToBoxAdapter(child: toolbar),
                  if (_showDrafts)
                    ListenableBuilder(
                      listenable: model.draftChanges,
                      builder: (_, __) => _history(),
                    )
                  else
                    _history(),
                  const SliverToBoxAdapter(child: SizedBox(height: 16)),
                ],
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _history() {
    final s = S.maybeOf(context) ?? S();
    final rows = <WidgetBuilder>[];
    final pinned = model.pinnedChats.map((chat) => chat.id).toSet();
    final seen = <String>{};
    final query =
        (_scoped ? _localQuery : model.chatSearchQuery).trim().toLowerCase();
    final highlight = query.isEmpty
        ? null
        : RegExp(RegExp.escape(query), caseSensitive: false, unicode: true);
    void addChats(Iterable<Chat> chats) {
      for (final chat in chats) {
        rows.add((_) => _chatTile(chat, pinned, highlight));
      }
    }

    if (model.isLoadingChats || model.isLoadingChatFilters) {
      rows.add((_) => const Padding(
            padding: EdgeInsets.all(28),
            child: Center(child: CircularProgressIndicator()),
          ));
    } else if (_showDrafts || model.hasActiveChatFilter) {
      final candidates = _showDrafts
          ? [
              ...model.pinnedChats,
              ...model.chats,
              ...model.chatFolders.expand((f) => f.chats)
            ]
          : model.filteredChats;
      final matches = candidates
          .where((chat) =>
              (!_showDrafts || model.hasDraft(chat.id)) &&
              (query.isEmpty || chat.title.toLowerCase().contains(query)) &&
              seen.add(chat.id))
          .toList();

      final newDraft = _showDrafts &&
          model.hasDraft(null) &&
          s.Chat_new_chat.toLowerCase().contains(query);
      if (matches.isEmpty && !newDraft) {
        if (query.isNotEmpty) {
          rows.add((_) => _EmptyHistory(
              Icons.search_off_rounded, s.Chat_no_matching_chats,
              help: s.Chat_history_search_hint));
        } else if (_showDrafts) {
          rows.add((_) => _EmptyHistory(
              Icons.edit_note_rounded, s.Chat_history_empty_drafts,
              help: s.Chat_history_draft_hint));
        } else if (model.showingArchivedChats) {
          rows.add((_) => _EmptyHistory(
              Icons.archive_outlined, s.Chat_history_empty_archived));
        } else {
          rows.add((_) =>
              _EmptyHistory(Icons.folder_outlined, s.Chat_no_folder_chats));
        }
      } else {
        if (query.isNotEmpty) {
          rows.add((_) => _HistoryLabel(s.Chat_history_results,
              count: matches.length + (newDraft ? 1 : 0)));
        }
        if (newDraft) {
          rows.add((_) => ListTile(
                key: const Key('chat-history-new-draft'),
                leading: const Icon(Icons.edit_note_rounded),
                title: Text(s.Chat_new_chat),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _select(null),
              ));
        }
        if (query.isNotEmpty) {
          addChats(matches);
        } else {
          _addByDate(rows, matches, s, addChats);
        }
      }
    } else {
      final pinnedChats =
          model.pinnedChats.where((c) => seen.add(c.id)).toList();
      if (pinnedChats.isNotEmpty) {
        rows.add((_) => _HistoryLabel(
              s.Chat_pinned,
              count: pinnedChats.length,
              icon: Icons.push_pin_outlined,
              expanded: _pinnedOpen,
              onToggle: () => setState(() => _pinnedOpen = !_pinnedOpen),
            ));
        if (_pinnedOpen) addChats(pinnedChats);
      }
      // Folder snapshots and the paged list may overlap. Never hide a chat
      // just because its folder has not been returned yet.
      final byFolder = <String, List<Chat>>{};
      for (final chat in model.chats) {
        final id = chat.folderId;
        if (id != null && id.isNotEmpty) (byFolder[id] ??= []).add(chat);
      }
      if (model.chatFolders.isNotEmpty) {
        rows.add((_) => _HistoryLabel(s.Chat_history_folders,
            count: model.chatFolders.length,
            expanded: _showFolders,
            onToggle: () => setState(() => _showFolders = !_showFolders)));
      }
      for (final folder in model.chatFolders) {
        final members = [...folder.chats, ...?byFolder[folder.id]]
            .where((c) => seen.add(c.id))
            .toList();
        if (!_showFolders) continue;
        final open = _foldersOpen[folder.id] ??
            (folder.isExpanded ||
                members.any((c) => c.id == model.selectedChat?.id));
        rows.add((_) => _FolderRow(
              folder: folder,
              open: open,
              onOpen: () => _openFolder(folder),
              onToggle: members.isEmpty
                  ? null
                  : () => setState(() => _foldersOpen[folder.id] = !open),
            ));
        if (open) addChats(members);
      }
      final recent = model.chats.where((chat) => seen.add(chat.id));
      _addByDate(rows, recent, s, addChats);
      if (seen.isEmpty && model.chatFolders.isEmpty) {
        rows.add((_) => _EmptyHistory(
            Icons.chat_bubble_outline_rounded, s.Chat_no_chats,
            help: s.Chat_start_new_chat_help));
      }
      if (model.isLoadingMoreChats) {
        rows.add((_) => const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                  child: SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2))),
            ));
      } else if (!model.allChatsLoaded &&
          model.isLoggedIn &&
          model.chats.isNotEmpty) {
        // Also works when collapsed groups leave too little to scroll.
        rows.add((_) => Center(
                child: TextButton(
              onPressed: model.loadMoreChats,
              child: Text(s.Chat_history_more),
            )));
      }
    }
    return SliverList.builder(
      itemCount: rows.length,
      itemBuilder: (context, index) => rows[index](context),
    );
  }

  void _addByDate(List<WidgetBuilder> rows, Iterable<Chat> chats, S s,
      void Function(Iterable<Chat>) addChats) {
    for (final group in groupChatHistory(chats).entries) {
      final title = switch (group.key) {
        ChatHistoryPeriod.today => s.Chat_history_today,
        ChatHistoryPeriod.yesterday => s.Chat_history_yesterday,
        ChatHistoryPeriod.previousWeek => s.Chat_history_week,
        ChatHistoryPeriod.previousMonth => s.Chat_history_month,
        ChatHistoryPeriod.earlier => s.Chat_history_earlier,
      };
      rows.add((_) => _HistoryLabel(title));
      addChats(group.value);
    }
  }
}

class _HistoryLabel extends StatelessWidget {
  const _HistoryLabel(this.title,
      {this.icon, this.count, this.expanded, this.onToggle});
  final String title;
  final IconData? icon;
  final int? count;
  final bool? expanded;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final s = S.maybeOf(context) ?? S();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final label = Row(
      children: [
        if (icon != null) ...[
          Icon(icon, color: colors.primary, size: 17),
          const SizedBox(width: 7),
        ],
        Flexible(
            child: Text(title,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0,
                ))),
        if (count != null) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(AppRadii.pill),
            ),
            child: Text('$count',
                style: theme.textTheme.labelSmall
                    ?.copyWith(color: colors.onSurfaceVariant)),
          ),
        ],
      ],
    );
    return Semantics(
      header: true,
      expanded: expanded,
      child: onToggle == null
          ? Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 16, 6),
              child: label)
          : InkWell(
              onTap: onToggle,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 20, end: 10),
                child: Row(children: [
                  Expanded(child: label),
                  Tooltip(
                    message: expanded!
                        ? s.Chat_history_collapse
                        : s.Chat_history_expand,
                    child: SizedBox.square(
                        dimension: 48,
                        child: Icon(
                          expanded!
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          color: colors.onSurfaceVariant,
                          size: 20,
                        )),
                  ),
                ]),
              ),
            ),
    );
  }
}

class _FolderRow extends StatelessWidget {
  const _FolderRow(
      {required this.folder,
      required this.open,
      required this.onOpen,
      required this.onToggle});
  final ChatFolder folder;
  final bool open;
  final VoidCallback onOpen;
  final VoidCallback? onToggle;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = S.maybeOf(context) ?? S();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(children: [
        Expanded(
          child: Tooltip(
            message: s.Chat_history_open_folder,
            child: TextButton.icon(
              key: ValueKey('chat-folder-${folder.id}'),
              onPressed: onOpen,
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                alignment: AlignmentDirectional.centerStart,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                foregroundColor: theme.colorScheme.onSurface,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadii.md)),
              ),
              icon: Icon(
                  open && onToggle != null
                      ? Icons.folder_open_rounded
                      : Icons.folder_outlined,
                  size: 20,
                  color: theme.colorScheme.primary),
              label: Text(folder.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall),
            ),
          ),
        ),
        if (onToggle != null)
          Semantics(
            expanded: open,
            child: IconButton(
              key: ValueKey('chat-folder-expand-${folder.id}'),
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              tooltip: open ? s.Chat_history_collapse : s.Chat_history_expand,
              onPressed: onToggle,
              icon: Icon(
                  open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                  size: 20),
            ),
          )
        else
          IconButton(
            tooltip: s.Chat_history_open_folder,
            onPressed: onOpen,
            icon: const Icon(Icons.chevron_right_rounded, size: 20),
          ),
      ]),
    );
  }
}

class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory(this.icon, this.title, {this.help});
  final IconData icon;
  final String title;
  final String? help;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
      child: Column(children: [
        Icon(icon, size: 32, color: color),
        const SizedBox(height: 12),
        Text(title,
            textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
        if (help != null) ...[
          const SizedBox(height: 6),
          Text(help!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: color)),
        ],
      ]),
    );
  }
}
