import 'dart:async';

import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_folder.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/util/app_theme.dart';

import '../model/chat_history_groups.dart';
import '../model/chat_history_search.dart';
import '../viewModels/chat_view_model.dart';
import 'chat_draft_badge.dart';
import 'chat_history_activity.dart';
import 'chat_history_export.dart';
import 'chat_history_share.dart';
import 'chat_history_folder_picker.dart';
import 'chat_history_labels.dart';
import 'chat_history_management.dart';
import 'chat_history_match.dart';
import 'chat_history_switcher.dart';
import 'chat_history_toolbar.dart';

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

class _ChatListTile extends StatefulWidget {
  const _ChatListTile({
    super.key,
    required this.chat,
    required this.highlight,
    required this.archived,
    required this.folder,
    required this.checked,
    required this.viewModel,
    required this.isSelected,
    required this.isPinned,
    required this.showDetails,
    required this.onSelect,
    required this.onAction,
  });

  final Chat chat;
  final RegExp? highlight;
  final ChatViewModel viewModel;
  final bool isSelected;
  final bool isPinned;
  final bool showDetails;
  final bool archived;
  final String? folder;
  final bool? checked;
  final VoidCallback onSelect;
  final Future<void> Function(String action) onAction;

  @override
  State<_ChatListTile> createState() => _ChatListTileState();
}

class _ChatListTileState extends State<_ChatListTile> {
  final _menu = GlobalKey<PopupMenuButtonState<String>>();
  bool _saving = false;
  late final Object _owner;

  @override
  void initState() {
    super.initState();
    _owner = widget.viewModel.chatSessionKey;
  }

  Future<void> _toggleFavorite() async {
    if (!mounted ||
        widget.viewModel.isDisposed ||
        _owner != widget.viewModel.chatSessionKey ||
        _saving) {
      return;
    }
    final model = widget.viewModel;
    final session = model.chatSessionKey;
    final id = widget.chat.id;
    final store = model.chatCollections;
    setState(() => _saving = true);
    final success = await store.setFavorites([id], !store.isFavorite(id));
    if (!mounted || model.isDisposed || model.chatSessionKey != session) return;
    setState(() => _saving = false);
    if (!success) {
      final s = S.maybeOf(context) ?? S();
      await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
                scrollable: true,
                title: Text(s.Chat_history_save_error),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(s.Chat_composer_done))
                ],
              ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.maybeOf(context) ?? S();
    final scheme = Theme.of(context).colorScheme;
    final chat = widget.chat;
    final selecting = widget.checked != null;
    final selected = widget.checked ?? widget.isSelected;
    final isPinned = widget.isPinned;
    final store = widget.viewModel.chatCollections;
    final favorite = store.isFavorite(chat.id);
    final labels = store.labelsFor(chat.id);
    final busy = widget.viewModel.isOrganizingChat(chat.id);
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
          onLongPress: selecting || busy
              ? null
              : () => _menu.currentState?.showButtonMenu(),
          child: Semantics(
            checked: widget.checked,
            selected: selecting ? null : selected,
            button: true,
            child: Row(
              children: [
                if (selecting)
                  ExcludeSemantics(
                    child: Checkbox(
                        value: selected, onChanged: (_) => widget.onSelect()),
                  )
                else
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
                          chatHistoryMatch(title, widget.highlight, scheme),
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
                        if (selecting ||
                            widget.highlight != null ||
                            (widget.archived && favorite) ||
                            labels.isNotEmpty ||
                            widget.showDetails)
                          ChatHistoryDetails(
                              chat: chat,
                              folder: widget.folder,
                              pinned: isPinned,
                              labels: labels,
                              favorite:
                                  (selecting || widget.archived) && favorite,
                              highlight: widget.highlight),
                        ChatDraftBadge(
                            viewModel: widget.viewModel, chatId: chat.id),
                      ],
                    ),
                  ),
                ),
                if (selecting)
                  const SizedBox(width: 12)
                else if (busy)
                  const SizedBox.square(
                      dimension: 48,
                      child: Center(
                          child: SizedBox.square(
                              dimension: 18,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2))))
                else ...[
                  if (widget.archived)
                    IconButton(
                      key: ValueKey('chat-history-restore-${chat.id}'),
                      tooltip: strings.Chat_restore,
                      onPressed: () => widget.onAction('restore'),
                      icon: Icon(Icons.unarchive_outlined,
                          color: scheme.primary, size: 22),
                    )
                  else
                    IconButton(
                      key: ValueKey('chat-favorite-${chat.id}'),
                      tooltip: favorite
                          ? strings.Chat_history_unfavorite
                          : strings.Chat_history_favorite,
                      onPressed: _saving ? null : _toggleFavorite,
                      isSelected: favorite,
                      icon: Icon(
                          favorite
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          color: favorite
                              ? (scheme.brightness == Brightness.dark
                                  ? const Color(0xffffcd57)
                                  : const Color(0xffb57200))
                              : scheme.outline,
                          size: 22),
                    ),
                  PopupMenuButton<String>(
                    key: _menu,
                    onOpened: () => FocusScope.of(context).unfocus(),
                    tooltip:
                        S.maybeOf(context)?.Chat_chat_options ?? 'Chat options',
                    padding: EdgeInsets.zero,
                    icon: Icon(Icons.more_horiz_rounded,
                        color: scheme.onSurfaceVariant),
                    onSelected: (action) {
                      if (action == 'favorite') {
                        _toggleFavorite();
                      } else {
                        widget.onAction(action);
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        key: ValueKey('chat-history-select-${chat.id}'),
                        value: 'select',
                        child: _MenuRow(
                            icon: Icons.checklist_rounded,
                            label: strings.Chat_history_select),
                      ),
                      if (widget.archived)
                        PopupMenuItem(
                          value: 'favorite',
                          child: _MenuRow(
                            icon: favorite
                                ? Icons.star_rounded
                                : Icons.star_border_rounded,
                            label: favorite
                                ? strings.Chat_history_unfavorite
                                : strings.Chat_history_favorite,
                          ),
                        ),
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
                        value: 'label',
                        child: _MenuRow(
                          icon: Icons.label_outline_rounded,
                          label: strings.Chat_history_label_edit,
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
                        key: ValueKey('chat-history-export-${widget.chat.id}'),
                        value: 'export',
                        child: _MenuRow(
                          icon: Icons.file_download_outlined,
                          label: strings.Chat_export_conversation,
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
  bool _favorites = false;
  bool _pinnedOnly = false;
  ChatCategory _category = ChatCategory.all;

  bool get _organized =>
      _favorites || _pinnedOnly || _category != ChatCategory.all;

  void _resetOrganization() {
    _favorites = false;
    _pinnedOnly = false;
    _category = ChatCategory.all;
  }

  bool _managing = false;
  String? _initialId;
  static final _activityKey = Object();
  late ChatHistoryActivity _activity;
  String _localQuery = '';
  late (String, String?, bool) _lastFilter;
  static final _browseKey = Object();
  late final Object _session;
  PageStorageBucket? _page;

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
      _showDrafts || _organized ? _draftScroll : model.chatListScrollController;

  @override
  void initState() {
    super.initState();
    _session = model.chatSessionKey;
    _activity = ChatHistoryActivity(_session);
    _lastFilter = _filter;
    _searchController.text = model.chatSearchQuery;
  }

  // Scaffold removes a closed drawer. Keep the current collection while
  // switching chats on this page, without persisting it across sessions.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_page != null) return;
    _page = PageStorage.maybeOf(context);
    final existing = _page?.readState(context, identifier: _activityKey);
    if (existing is ChatHistoryActivity && existing.session == _session) {
      _activity = existing;
    }
    final previous = _page?.readState(context, identifier: _browseKey);
    if (previous
        case (
          Object session,
          String query,
          bool favorites,
          bool pinned,
          ChatCategory category
        )
        when !_scoped &&
            session == _session &&
            query == model.chatSearchQuery) {
      _favorites = favorites;
      _pinnedOnly = pinned;
      _category = category;
    }
  }

  @override
  void deactivate() {
    _page?.writeState(
        context,
        _activity.visible &&
                !model.isDisposed &&
                _session == model.chatSessionKey
            ? _activity
            : null,
        identifier: _activityKey);
    _page?.writeState(
        context,
        _organized && !model.isDisposed && _session == model.chatSessionKey
            ? (_session, _lastFilter.$1, _favorites, _pinnedOnly, _category)
            : null,
        identifier: _browseKey);
    super.deactivate();
  }

  @override
  void didUpdateWidget(_HistoryDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A local draft can differ from the last applied query for 350ms.
    // Replace it only when the model's filter changes externally.
    if (_lastFilter == _filter) return;
    _lastFilter = _filter;
    _showDrafts = false;
    _resetOrganization();
    _managing = false;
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
    if (!_scoped && tab == ChatHistoryTab.favorites) {
      _search(_searchController.text);
      setState(() => _favorites = true);
      _returnToTop();
      return;
    }
    if (_favorites && tab == ChatHistoryTab.all) {
      setState(_resetOrganization);
      _returnToTop();
      return;
    }
    _resetDraft();
    setState(() {
      _resetOrganization();
      _showDrafts = tab == ChatHistoryTab.drafts;
      _favorites = tab == ChatHistoryTab.favorites;
    });
    if (tab == ChatHistoryTab.archived) {
      model.showArchivedChats();
    } else {
      model.clearChatFilters();
    }
    _lastFilter = _filter;
    _returnToTop();
  }

  void _filterCategory(ChatCategory category) {
    if (!mounted || model.isDisposed || _scoped) return;
    setState(() => _category = category);
    _returnToTop();
  }

  Future<void> _browseFolders() async {
    FocusScope.of(context).unfocus();
    final folder = await showChatFolderDirectory(context, model);
    if (mounted && folder != null) _openFolder(folder);
  }

  void _openFolder(ChatFolder folder) {
    _resetOrganization();
    FocusScope.of(context).unfocus();
    _resetDraft();
    model.filterChatsByFolder(folder);
    _lastFilter = _filter;
    _returnToTop();
  }

  void _select(Chat? chat) {
    _searchDebounce?.cancel();
    FocusScope.of(context).unfocus();
    openHistoryChat(context, model, chat);
  }

  void _manage([String? id]) {
    if (_activity.busy) return;
    FocusScope.of(context).unfocus();
    _search(_searchController.text);
    setState(() {
      _initialId = id;
      _managing = true;
    });
  }

  void _viewResults(bool archived) {
    if (_activity.busy) return;
    _activity.dismiss();
    setState(() => _managing = false);
    _selectTab(archived ? ChatHistoryTab.archived : ChatHistoryTab.all);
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
      case 'select':
        _manage(chat.id);
        break;
      case 'delete':
        await _activity.change(
            context, viewModel, [chat], ChatHistoryAction.delete,
            single: true);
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
      case 'export':
        await showChatExport(context, viewModel, [chat]);
        break;
      case 'share':
        await showChatShare(context, viewModel, chat);
        break;
      case 'label':
        await showChatLabels(context, viewModel, targets: [chat]);
        break;
      case 'folder':
        await showChatHistoryFolderPicker(context, viewModel, chat);
        break;
      case 'restore':
        await _activity.change(
            context, viewModel, [chat], ChatHistoryAction.restore,
            single: true);
        break;
      case 'archive':
        await _activity.change(
            context, viewModel, [chat], ChatHistoryAction.archive,
            single: true);
        break;
    }
  }

  Widget _chatTile(
      Chat chat, Set<String> pinned, RegExp? highlight, String? folder,
      {bool? checked, VoidCallback? onToggle}) {
    Object currentScope() => (
          model.chatSessionKey,
          _filter,
          _showDrafts,
          _localQuery,
          _favorites,
          _pinnedOnly,
          _category,
          _managing
        );
    final scope = currentScope();
    bool current() => mounted && !model.isDisposed && scope == currentScope();
    return _ChatListTile(
      key: ValueKey('chat-history-row-${chat.id}'),
      chat: chat,
      highlight: highlight,
      viewModel: model,
      checked: checked,
      folder: folder,
      isSelected: model.selectedChat?.id == chat.id,
      isPinned: pinned.contains(chat.id),
      showDetails: _organized
          ? (pinned.contains(chat.id) || folder != null)
          : (pinned.contains(chat.id) && folder != null),
      archived: model.showingArchivedChats,
      onSelect: onToggle ??
          () {
            if (current()) _select(chat);
          },
      onAction: (action) async {
        if (current()) await _handleChatAction(context, model, chat, action);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
        listenable: _activity,
        builder: (_, __) {
          if (!_showDrafts) return _drawer();
          return ListenableBuilder(
              listenable: model.draftChanges, builder: (_, __) => _drawer());
        });
  }

  Widget _drawer() {
    final width = (MediaQuery.sizeOf(context).width - 40).clamp(0.0, 380.0);
    final query =
        ChatHistoryQuery(_scoped ? _localQuery : model.chatSearchQuery);
    final index = model.historyIndex;
    final pinnedIds = model.pinnedChats.map((row) => row.id).toSet();
    final matches = _matchingRows(index, query, pinnedIds);
    final s = S.maybeOf(context) ?? S();
    final toolbar = ChatHistoryToolbar(
      key: _toolbarKey,
      controller: _searchController,
      onChanged: _scheduleSearch,
      onSearch: _search,
      onClear: _clearSearch,
      onNewChat: () => _select(null),
      onSwitch: () => showChatHistorySwitcher(context, model),
      onBackup: () {
        FocusScope.of(context).unfocus();
        showChatExport(context, model, const [], backupAll: true);
      },
      onManage:
          matches.isEmpty || model.isLoadingChats || model.isLoadingChatFilters
              ? null
              : _manage,
      folder: model.selectedChatFolder?.name,
      filters: _scoped
          ? null
          : ChatHistoryFilters(
              pinned: _pinnedOnly,
              category:
                  _category == ChatCategory.all ? null : _category.title(s),
              onPinned: () {
                setState(() => _pinnedOnly = !_pinnedOnly);
                _returnToTop();
              },
              onLabels: () {
                FocusScope.of(context).unfocus();
                showChatLabels(context, model,
                    active: _category, onFilter: _filterCategory);
              },
              onFolders: _browseFolders,
            ),
      activeTab: _favorites
          ? ChatHistoryTab.favorites
          : _showDrafts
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
          child: Stack(fit: StackFit.expand, children: [
            Offstage(
              offstage: _managing,
              child: LayoutBuilder(builder: (context, constraints) {
                final pinned = constraints.maxHeight > (_scoped ? 280 : 335);
                return Column(children: [
                  Expanded(
                      child: AbsorbPointer(
                          absorbing: _activity.busy,
                          child: RefreshIndicator(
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
                                _history(index, query, matches, pinnedIds),
                                const SliverToBoxAdapter(
                                    child: SizedBox(height: 16)),
                              ],
                            ),
                          ))),
                  if (!_managing && _activity.visible)
                    ConstrainedBox(
                      constraints: BoxConstraints(
                          maxHeight: constraints.maxHeight * .45),
                      child: SingleChildScrollView(
                        primary: false,
                        child: ChatHistoryNotice(
                          activity: _activity,
                          model: model,
                          chats: matches,
                          onView: _viewResults,
                          onRetry: (action, rows) =>
                              _activity.change(context, model, rows, action),
                        ),
                      ),
                    ),
                ]);
              }),
            ),
            if (_managing)
              ChatHistoryManagement(
                model: model,
                initialId: _initialId,
                activity: _activity,
                onView: _viewResults,
                chats: matches,
                onClose: () => setState(() => _managing = false),
                rowBuilder: (chat, checked, onToggle) => _chatTile(
                    chat, pinnedIds, query.highlight, index.folderOf(chat),
                    checked: checked, onToggle: onToggle),
              ),
          ]),
        ),
      ),
    );
  }

  List<Chat> _matchingRows(
      ChatHistoryIndex index, ChatHistoryQuery query, Set<String> pinned) {
    final store = model.chatCollections;
    if (_showDrafts) {
      return query.search(
          index.byId.values.where((chat) => model.hasDraft(chat.id)),
          folderOf: index.folderOf,
          labelsFor: store.labelsFor);
    }
    if (_scoped) {
      final seen = <String>{};
      return query.search(
          model.filteredChats
              .where((chat) => chat.id.isNotEmpty && seen.add(chat.id)),
          labelsFor: model.showingArchivedChats ? store.labelsFor : null);
    }
    final candidates =
        model.hasActiveChatFilter ? model.filteredChats : index.byId.values;
    return candidates
        .where((chat) =>
            (!_favorites || store.isFavorite(chat.id)) &&
            (!_pinnedOnly || pinned.contains(chat.id)) &&
            _category.includes(chat, index, store))
        .toList();
  }

  Widget _history(ChatHistoryIndex index, ChatHistoryQuery search,
      List<Chat> matches, Set<String> pinned) {
    final s = S.maybeOf(context) ?? S();
    final rows = <WidgetBuilder>[];
    final seen = <String>{};
    final highlight = search.highlight;
    void addChats(Iterable<Chat> chats) {
      for (final chat in chats) {
        rows.add(
            (_) => _chatTile(chat, pinned, highlight, index.folderOf(chat)));
      }
    }

    if (model.isLoadingChats || model.isLoadingChatFilters) {
      rows.add((_) => const Padding(
            padding: EdgeInsets.all(28),
            child: Center(child: CircularProgressIndicator()),
          ));
    } else if (_showDrafts || _organized || model.hasActiveChatFilter) {
      if (model.showingArchivedChats && search.isEmpty && matches.isNotEmpty) {
        rows.add((_) => _ArchiveSummary(count: matches.length));
      }
      final canSearchOlder =
          !_scoped && !_pinnedOnly && model.canSearchOlderChats;
      final newDraft = _showDrafts &&
          model.hasDraft(null) &&
          search.matchesTitle(s.Chat_new_chat);
      if (matches.isEmpty && !newDraft) {
        if (!search.isEmpty) {
          rows.add((_) => _EmptyHistory(
                Icons.search_off_rounded,
                canSearchOlder
                    ? s.Chat_history_no_loaded_matches
                    : s.Chat_no_matching_chats,
                help: canSearchOlder ? null : s.Chat_history_search_hint,
              ));
        } else if (_organized) {
          final onlyPins =
              _pinnedOnly && !_favorites && _category == ChatCategory.all;
          final onlyFavorites =
              _favorites && !_pinnedOnly && _category == ChatCategory.all;
          final hasSaved = model.chatCollections.favoriteCount > 0;
          final (icon, message, help) = onlyPins
              ? (
                  Icons.push_pin_outlined,
                  s.Chat_history_no_pins,
                  s.Chat_history_no_pins_hint
                )
              : onlyFavorites && !hasSaved
                  ? (
                      Icons.star_outline_rounded,
                      s.Chat_history_empty_favorites,
                      s.Chat_history_favorite_hint
                    )
                  : (
                      Icons.filter_alt_off_outlined,
                      model.allChatsLoaded || _pinnedOnly
                          ? s.Chat_no_matching_chats
                          : s.Chat_history_no_loaded_matches,
                      null
                    );
          rows.add((_) => _EmptyHistory(icon, message, help: help));
        } else if (_showDrafts) {
          rows.add((_) => _EmptyHistory(
              Icons.edit_note_rounded, s.Chat_history_empty_drafts,
              help: s.Chat_history_draft_hint));
        } else if (model.showingArchivedChats) {
          rows.add((_) => _EmptyHistory(
              Icons.archive_outlined, s.Chat_history_empty_archived,
              help: s.Chat_history_archive_info));
        } else {
          rows.add((_) =>
              _EmptyHistory(Icons.folder_outlined, s.Chat_no_folder_chats));
        }
      } else {
        if (!search.isEmpty) {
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
        if (!search.isEmpty) {
          addChats(matches);
        } else {
          _addByDate(rows, matches, s, addChats);
        }
      }
      if (_organized && matches.isEmpty) {
        rows.add((_) => Center(
            child: TextButton(
                key: const Key('chat-history-clear-filters'),
                onPressed: () {
                  _clearSearch();
                  setState(_resetOrganization);
                  _returnToTop();
                },
                child: Text(s.Chat_history_clear_filters))));
      }
      if (_organized &&
          search.isEmpty &&
          !_pinnedOnly &&
          !model.allChatsLoaded) {
        rows.add((_) => Center(
            child: TextButton(
                onPressed:
                    model.isLoadingMoreChats ? null : model.loadMoreChats,
                child: Text(s.Chat_history_more))));
      }
      if (canSearchOlder) {
        rows.add((_) => Center(
              child: TextButton.icon(
                onPressed:
                    model.isLoadingMoreChats ? null : model.searchOlderChats,
                icon: model.isLoadingMoreChats
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.history_rounded, size: 20),
                label: Text(s.Chat_search_older_chats,
                    textAlign: TextAlign.center),
              ),
            ));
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
      for (final chat in index.byId.values) {
        final id = index.membership[chat.id];
        if (id != null) (byFolder[id] ??= []).add(chat);
      }
      if (model.chatFolders.isNotEmpty) {
        rows.add((_) => _HistoryLabel(s.Chat_history_folders,
            count: model.chatFolders.length,
            expanded: _showFolders,
            onToggle: () => setState(() => _showFolders = !_showFolders)));
      }
      for (final folder in model.chatFolders) {
        final group = byFolder[folder.id] ?? const <Chat>[];
        final members = group.where((c) => seen.add(c.id)).toList();
        if (!_showFolders) continue;
        final open = _foldersOpen[folder.id] ??
            (folder.isExpanded ||
                members.any((c) => c.id == model.selectedChat?.id));
        rows.add((_) => _FolderRow(
              folder: folder,
              count: group.length,
              open: open,
              onOpen: () => _openFolder(folder),
              onToggle: members.isEmpty
                  ? null
                  : () => setState(() => _foldersOpen[folder.id] = !open),
            ));
        if (open) addChats(members);
      }
      final recent = index.byId.values.where((chat) => seen.add(chat.id));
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

class _ArchiveSummary extends StatelessWidget {
  const _ArchiveSummary({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final s = S.maybeOf(context) ?? S();
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 12, 14, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(AppRadii.md)),
      child: Row(children: [
        Icon(Icons.inventory_2_outlined, size: 22, color: colors.primary),
        const SizedBox(width: 12),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s.Chat_history_archive_count(count),
              style: theme.textTheme.titleSmall),
          const SizedBox(height: 3),
          Text(s.Chat_history_archive_info,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: colors.onSurfaceVariant)),
        ])),
      ]),
    );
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
      required this.count,
      required this.open,
      required this.onOpen,
      required this.onToggle});
  final ChatFolder folder;
  final int count;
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
        Tooltip(
            message: s.Chat_history_folder_count(count),
            child: Text('$count',
                style: theme.textTheme.labelMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant))),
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
