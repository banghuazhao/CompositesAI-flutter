import 'dart:async';

import 'package:domain/chat/entities/chat.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/util/app_theme.dart';

import '../viewModels/chat_view_model.dart';
import 'chat_draft_badge.dart';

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

class _ChatListTile extends StatelessWidget {
  const _ChatListTile({
    required this.chat,
    required this.viewModel,
    required this.isSelected,
    required this.isPinned,
    required this.onSelect,
    required this.onAction,
  });

  final Chat chat;
  final ChatViewModel viewModel;
  final bool isSelected;
  final bool isPinned;
  final VoidCallback onSelect;
  final Future<void> Function(String action) onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return ListTile(
      selected: isSelected,
      selectedTileColor: scheme.primaryContainer,
      selectedColor: scheme.onPrimaryContainer,
      contentPadding: const EdgeInsetsDirectional.only(start: 12, end: 4),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.sm)),
      leading: Icon(
        isPinned ? Icons.push_pin_outlined : Icons.chat_bubble_outline_rounded,
        size: 17,
        color: isSelected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
      ),
      horizontalTitleGap: AppSpacing.xs,
      title: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            chat.title.trim().isEmpty
                ? S.maybeOf(context)?.Chat_untitled_chat ?? 'Untitled chat'
                : chat.title,
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
            style: TextStyle(
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
          ChatDraftBadge(viewModel: viewModel, chatId: chat.id),
        ],
      ),
      trailing: PopupMenuButton<String>(
        tooltip: S.maybeOf(context)?.Chat_chat_options ?? 'Chat options',
        padding: EdgeInsets.zero,
        icon: Icon(Icons.more_horiz_rounded, color: scheme.onSurfaceVariant),
        onSelected: onAction,
        itemBuilder: (context) => [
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
          PopupMenuItem(
            value: 'folder',
            child: _MenuRow(
              icon: Icons.drive_file_move_outline,
              label:
                  S.maybeOf(context)?.Chat_move_to_folder ?? 'Move to folder',
            ),
          ),
          PopupMenuItem(
            value: 'archive',
            child: _MenuRow(
              icon: Icons.archive_outlined,
              label: S.maybeOf(context)?.Chat_archive ?? 'Archive',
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
      onTap: onSelect,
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

Widget _chatSection({
  required BuildContext context,
  required String title,
  required List<Widget> children,
  bool initiallyExpanded = false,
}) {
  final scheme = Theme.of(context).colorScheme;
  return Theme(
    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
    child: ExpansionTile(
      tilePadding: const EdgeInsets.symmetric(horizontal: 16),
      childrenPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      dense: true,
      collapsedIconColor: scheme.onSurfaceVariant,
      iconColor: scheme.onSurfaceVariant,
      title: Text(
        title,
        style: TextStyle(
          color: scheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
          fontSize: 13,
          letterSpacing: 0.2,
        ),
      ),
      initiallyExpanded: initiallyExpanded,
      children: children,
    ),
  );
}

Widget _emptySectionLabel(BuildContext context, String text) {
  return ListTile(
    dense: true,
    title: Text(
      text,
      style: TextStyle(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        fontSize: 13,
      ),
    ),
  );
}

class ChatList extends StatefulWidget {
  const ChatList({super.key});

  @override
  State<ChatList> createState() => _ChatListState();
}

class _ChatListState extends State<ChatList> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;
  bool _syncingSearchText = false;
  String _lastRequestedSearch = '';
  (String, String?, bool)? _lastObservedFilter;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchTextChanged);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.removeListener(_onSearchTextChanged);
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchTextChanged() {
    if (_syncingSearchText) return;
    if (mounted) setState(() {});

    final query = _searchController.text;
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      _runSearch(query);
    });
  }

  void _runSearch(String query) {
    final trimmed = query.trim();
    if (trimmed == _lastRequestedSearch) return;
    _lastRequestedSearch = trimmed;
    _lastObservedFilter = (trimmed, null, false);
    context.read<ChatViewModel>().searchChatHistory(query);
  }

  void _submitSearch(String query) {
    _searchDebounce?.cancel();
    _lastRequestedSearch = query.trim();
    _lastObservedFilter = (query.trim(), null, false);
    context.read<ChatViewModel>().searchChatHistory(query);
  }

  void _clearSearch(ChatViewModel chatViewModel) {
    _searchDebounce?.cancel();
    _lastRequestedSearch = '';
    _lastObservedFilter = ('', null, false);
    _syncingSearchText = true;
    _searchController.clear();
    _syncingSearchText = false;
    chatViewModel.clearChatFilters();
  }

  void _syncSearchFromViewModel(ChatViewModel chatViewModel) {
    final filter = (
      chatViewModel.chatSearchQuery,
      chatViewModel.selectedChatFolder?.id,
      chatViewModel.showingArchivedChats,
    );
    // Local drafts differ from the debounced query. Only an external filter
    // change should replace the text that the user is currently editing.
    if (_lastObservedFilter == filter) return;
    _lastObservedFilter = filter;
    _searchDebounce?.cancel();
    _lastRequestedSearch = filter.$1.trim();
    if (_searchController.text == filter.$1) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _lastObservedFilter != filter) return;
      if (_searchController.text == filter.$1) return;
      setState(() {
        _syncingSearchText = true;
        _searchController.text = filter.$1;
        _searchController.selection = TextSelection.collapsed(
          offset: _searchController.text.length,
        );
        _syncingSearchText = false;
      });
    });
  }

  Future<void> _handleChatAction(
    BuildContext context,
    ChatViewModel viewModel,
    Chat chat,
    String action,
  ) async {
    switch (action) {
      case 'delete':
        final confirmed = await _confirmDeleteChat(context, chat);
        if (!confirmed || !context.mounted) return;
        await viewModel.deleteChat(chat);
        break;
      case 'rename':
        final newTitle = await showRenameDialog(context, chat.title);
        if (newTitle != null && newTitle.isNotEmpty) {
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
      case 'archive':
        await viewModel.archiveChat(chat);
        break;
    }
  }

  Widget _buildChatTile(
    BuildContext context,
    ChatViewModel viewModel,
    Chat chat, {
    required bool isPinned,
  }) {
    return _ChatListTile(
      chat: chat,
      viewModel: viewModel,
      isSelected: viewModel.selectedChat?.id == chat.id,
      isPinned: isPinned,
      onSelect: () {
        viewModel.selectChat(chat);
        Navigator.pop(context);
      },
      onAction: (action) => _handleChatAction(context, viewModel, chat, action),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chatViewModel = context.watch<ChatViewModel>();
    _syncSearchFromViewModel(chatViewModel);

    final scheme = Theme.of(context).colorScheme;
    final pinnedIds = chatViewModel.pinnedChats.map((c) => c.id).toSet();
    final previousChats = chatViewModel.chats
        .where((c) => !pinnedIds.contains(c.id))
        .where((c) => c.folderId == null || c.folderId!.isEmpty)
        .toList();
    final folderChatIds = chatViewModel.chatFolders
        .expand((folder) => folder.chats)
        .map((chat) => chat.id)
        .toSet();
    final loosePreviousChats = previousChats
        .where((chat) => !folderChatIds.contains(chat.id))
        .toList();
    final hasAnyChats = chatViewModel.pinnedChats.isNotEmpty ||
        loosePreviousChats.isNotEmpty ||
        chatViewModel.chatFolders.any((folder) => folder.chats.isNotEmpty);

    return Drawer(
      backgroundColor: scheme.surface,
      child: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: chatViewModel.fetchChats,
          child: ListView(
            controller: chatViewModel.chatListScrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            children: <Widget>[
              _ChatDrawerHeader(
                onNewChat: () {
                  chatViewModel.onTapNewChat();
                  Navigator.pop(context);
                },
              ),
              _ChatSearchField(
                controller: _searchController,
                isSearching: chatViewModel.chatSearchQuery.trim().isNotEmpty &&
                    chatViewModel.isLoadingChatFilters,
                onSearch: _submitSearch,
                onClear: () => _clearSearch(chatViewModel),
              ),
              _ChatFilterBar(viewModel: chatViewModel),
              if (chatViewModel.isLoadingChats)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (chatViewModel.hasActiveChatFilter)
                _chatSection(
                  context: context,
                  title: chatViewModel.chatSearchQuery.trim().isNotEmpty
                      ? (S.maybeOf(context)?.Chat_search_history_title(
                                chatViewModel.chatSearchQuery.trim(),
                              ) ??
                          'Search "${chatViewModel.chatSearchQuery.trim()}"')
                      : chatViewModel.selectedChatFolder?.name ??
                          (chatViewModel.showingArchivedChats
                              ? (S.maybeOf(context)?.Chat_archived ??
                                  'Archived')
                              : (S.maybeOf(context)?.Chat_chats ?? 'Chats')),
                  initiallyExpanded: true,
                  children: [
                    if (chatViewModel.isLoadingChatFilters)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (chatViewModel.filteredChats.isEmpty)
                      _emptySectionLabel(
                        context,
                        chatViewModel.chatSearchQuery.trim().isEmpty
                            ? S.maybeOf(context)?.Chat_no_chats_found ??
                                'No chats found'
                            : S.maybeOf(context)?.Chat_no_matching_chats ??
                                'No matching chats',
                      )
                    else
                      ...chatViewModel.filteredChats.map(
                        (chat) => _buildChatTile(
                          context,
                          chatViewModel,
                          chat,
                          isPinned: pinnedIds.contains(chat.id),
                        ),
                      ),
                  ],
                )
              else if (!hasAnyChats)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
                  child: Column(
                    children: [
                      Icon(
                        Icons.chat_bubble_outline_rounded,
                        size: 36,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        S.maybeOf(context)?.Chat_no_chats ?? 'No chats yet',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        S.maybeOf(context)?.Chat_start_new_chat_help ??
                            'Start a new chat to begin a conversation.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                )
              else ...[
                if (chatViewModel.pinnedChats.isNotEmpty)
                  _chatSection(
                    context: context,
                    title: S.maybeOf(context)?.Chat_pinned ?? 'Pinned',
                    initiallyExpanded: true,
                    children: chatViewModel.pinnedChats
                        .map(
                          (chat) => _buildChatTile(
                            context,
                            chatViewModel,
                            chat,
                            isPinned: true,
                          ),
                        )
                        .toList(),
                  ),
                if (chatViewModel.chatFolders.isNotEmpty)
                  ...chatViewModel.chatFolders.map(
                    (folder) => _chatSection(
                      context: context,
                      title: folder.name,
                      initiallyExpanded: folder.isExpanded,
                      children: [
                        if (folder.chats.isEmpty)
                          _emptySectionLabel(
                            context,
                            S.maybeOf(context)?.Chat_no_folder_chats ??
                                'No chats in folder',
                          )
                        else
                          ...folder.chats.map(
                            (chat) => _buildChatTile(
                              context,
                              chatViewModel,
                              chat,
                              isPinned: pinnedIds.contains(chat.id),
                            ),
                          ),
                      ],
                    ),
                  ),
                _chatSection(
                  context: context,
                  title: S.maybeOf(context)?.Chat_chats ?? 'Chats',
                  initiallyExpanded: true,
                  children: [
                    if (loosePreviousChats.isEmpty)
                      _emptySectionLabel(
                        context,
                        S.maybeOf(context)?.Chat_no_chats ?? 'No chats yet',
                      )
                    else
                      ...loosePreviousChats.map(
                        (chat) => _buildChatTile(
                          context,
                          chatViewModel,
                          chat,
                          isPinned: false,
                        ),
                      ),
                  ],
                ),
              ],
              if (chatViewModel.isLoadingMoreChats)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChatSearchField extends StatelessWidget {
  const _ChatSearchField({
    required this.controller,
    required this.onSearch,
    required this.onClear,
    required this.isSearching,
  });

  final TextEditingController controller;
  final ValueChanged<String> onSearch;
  final VoidCallback onClear;
  final bool isSearching;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: TextField(
        controller: controller,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: S.maybeOf(context)?.Chat_search_chats ?? 'Search chats',
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: isSearching
              ? const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : controller.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: S.maybeOf(context)?.Chat_clear_search ??
                          'Clear search',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: onClear,
                    ),
          isDense: true,
          filled: true,
          fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.65),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        ),
        onSubmitted: onSearch,
      ),
    );
  }
}

class _ChatFilterBar extends StatelessWidget {
  const _ChatFilterBar({required this.viewModel});

  final ChatViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final folders = viewModel.chatFolders;
    final chipHeight = MediaQuery.textScalerOf(context).scale(14) + 24;

    return SizedBox(
      height: chipHeight.clamp(48.0, double.infinity),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        children: [
          if (viewModel.hasActiveChatFilter)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ActionChip(
                avatar: const Icon(Icons.close_rounded, size: 18),
                label: Text(S.maybeOf(context)?.Chat_clear ?? 'Clear'),
                onPressed: viewModel.clearChatFilters,
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilterChip(
              avatar: const Icon(Icons.archive_outlined, size: 18),
              label: Text(S.maybeOf(context)?.Chat_archived ?? 'Archived'),
              selected: viewModel.showingArchivedChats,
              onSelected: (selected) {
                if (selected) {
                  viewModel.showArchivedChats();
                } else {
                  viewModel.clearChatFilters();
                }
              },
            ),
          ),
          ...folders.map(
            (folder) => Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                avatar: const Icon(Icons.folder_outlined, size: 18),
                label: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 140),
                  child: Text(
                    folder.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                selected: viewModel.selectedChatFolder?.id == folder.id,
                onSelected: (selected) {
                  if (selected) {
                    viewModel.filterChatsByFolder(folder);
                  } else {
                    viewModel.clearChatFilters();
                  }
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatDrawerHeader extends StatelessWidget {
  const _ChatDrawerHeader({required this.onNewChat});

  final VoidCallback onNewChat;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final scheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, topInset + 8, 12, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                S.maybeOf(context)?.Chat_chats ?? 'Chats',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            IconButton.filledTonal(
              tooltip: S.maybeOf(context)?.Chat_new_chat ?? 'New chat',
              onPressed: onNewChat,
              icon: const Icon(Icons.edit_square, size: 20),
              style: IconButton.styleFrom(
                minimumSize: const Size.square(48),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadii.md)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
