import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_folder.dart';
import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/util/app_theme.dart';

import '../model/chat_history_search.dart';
import '../viewModels/chat_view_model.dart';
import 'chat_history_match.dart';
import 'chat_history_sheet.dart';

typedef _Destination = ({
  String? folderId,
  String? newName,
  Set<String> unpins,
});

Map<String, int> chatFolderCounts(ChatViewModel model) {
  final counts = {for (final folder in model.chatFolders) folder.id: 0};
  for (final id in model.chatFolderMembership.values) {
    if (counts.containsKey(id)) counts[id] = counts[id]! + 1;
  }
  return counts;
}

Map<String, String?> _sources(ChatViewModel model, List<Chat> targets) {
  if (targets.isEmpty) return const {};
  final membership = model.chatFolderMembership;
  return {
    for (final chat in targets)
      chat.id: chat.folderId?.isNotEmpty == true
          ? chat.folderId
          : membership[chat.id],
  };
}

Future<_Destination?> _pick(
  BuildContext context,
  ChatViewModel model,
  List<Chat> targets,
) =>
    showHistorySheet<_Destination>(
      context: context,
      model: model,
      showDragHandle: true,
      builder: (_) => _FolderPicker(model: model, targets: targets),
    );

Future<ChatFolder?> _resolveFolder(
    ChatViewModel model, _Destination choice) async {
  final name = choice.newName;
  if (name != null) return model.createChatFolder(name);
  return model.chatFolders
      .where((folder) => folder.id == choice.folderId)
      .firstOrNull;
}

/// Directory browsing never moves a chat or changes the caller's active filter.
Future<ChatFolder?> showChatFolderDirectory(
  BuildContext context,
  ChatViewModel viewModel,
) async {
  final session = viewModel.chatSessionKey;
  bool current() =>
      context.mounted &&
      !viewModel.isDisposed &&
      session == viewModel.chatSessionKey;
  final choice = await _pick(context, viewModel, const []);
  if (choice == null || !current()) return null;
  final folder = await _resolveFolder(viewModel, choice);
  return current() ? folder : null;
}

/// Folder choice and creation share one route and one account lifetime.
Future<void> showChatHistoryFolderPicker(
  BuildContext context,
  ChatViewModel viewModel,
  Chat chat,
) async {
  await showChatHistoryBatchFolderPicker(context, viewModel, [chat]);
}

/// Returns the chat IDs now at the requested destination, including unchanged
/// members. Cancellation never submits a folder creation or a move.
Future<Set<String>?> showChatHistoryBatchFolderPicker(
  BuildContext context,
  ChatViewModel viewModel,
  List<Chat> chats,
) async {
  final session = viewModel.chatSessionKey;
  bool current() =>
      context.mounted &&
      !viewModel.isDisposed &&
      session == viewModel.chatSessionKey;
  final seen = <String>{};
  final targets =
      chats.where((chat) => chat.id.isNotEmpty && seen.add(chat.id)).toList();
  if (targets.isEmpty) return null;
  final choice = await _pick(context, viewModel, targets);
  if (choice == null || !current()) return null;
  if (choice.newName != null && !targets.any(viewModel.canOrganizeChat)) {
    return const <String>{};
  }
  String? destination;
  if (choice.folderId != null || choice.newName != null) {
    final folder = await _resolveFolder(viewModel, choice);
    if (!current()) return null;
    if (folder == null || folder.id.isEmpty) return const <String>{};
    destination = folder.id;
  }
  // Creating a folder can take time. A newly pinned row has not been
  // confirmed for unpinning and should remain available for review.
  final pinned = viewModel.pinnedChats.map((chat) => chat.id).toSet();
  final sources = _sources(viewModel, targets);
  final done = <String>{};
  final moves = <Chat>[];
  for (final chat in targets) {
    if (sources[chat.id] == destination) {
      if (viewModel.canOrganizeChat(chat)) done.add(chat.id);
    } else if (!pinned.contains(chat.id) || choice.unpins.contains(chat.id)) {
      moves.add(chat);
    }
  }
  if (moves.isNotEmpty) {
    done.addAll(await viewModel.moveChatsToFolder(moves, destination));
  }
  return current() ? done : null;
}

class _FolderPicker extends StatefulWidget {
  _FolderPicker({required this.model, required this.targets});

  final ChatViewModel model;
  final List<Chat> targets;
  bool get directory => targets.isEmpty;
  late final sources = _sources(model, targets);
  late final sourceIds = sources.values.toSet();
  late final counts = chatFolderCounts(model);
  late final folders = List.of(model.chatFolders)
    ..sort((a, b) {
      final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return byName == 0 ? a.id.compareTo(b.id) : byName;
    });
  late final names = {for (final folder in folders) folder.id: folder.name};

  @override
  State<_FolderPicker> createState() => _FolderPickerState();
}

class _FolderPickerState extends State<_FolderPicker> {
  final _search = TextEditingController();
  final _name = TextEditingController();
  final _scroll = ScrollController();
  bool _creating = false;
  _Destination? _pending;

  @override
  void dispose() {
    _search.dispose();
    _name.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _finish(_Destination choice) {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    Navigator.pop<_Destination>(context, choice);
  }

  void _choose({String? folderId, String? newName}) {
    if (!mounted ||
        _pending != null ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final unpins = <String>{
      for (final pinned in widget.model.pinnedChats)
        if (widget.sources.containsKey(pinned.id) &&
            (newName != null || widget.sources[pinned.id] != folderId))
          pinned.id,
    };
    final choice = (folderId: folderId, newName: newName, unpins: unpins);
    if (unpins.isEmpty) return _finish(choice);
    FocusScope.of(context).unfocus();
    _scroll.jumpTo(0);
    setState(() => _pending = choice);
  }

  void _back() {
    if (_pending == null) return _showEditor(false);
    setState(() => _pending = null);
  }

  void _create() {
    final name = _name.text.trim();
    if (_creating && name.isNotEmpty) _choose(newName: name);
  }

  void _showEditor(bool value) {
    if (value) _name.text = _search.text.trim();
    _scroll.jumpTo(0);
    setState(() => _creating = value);
  }

  void _filter({bool clear = false}) {
    if (_scroll.offset > 0) _scroll.jumpTo(0);
    setState(() {
      if (clear) _search.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = S.maybeOf(context) ?? S();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final title = widget.targets.singleOrNull?.title.trim();
    final pending = _pending;
    final heading = pending != null
        ? s.Chat_history_move
        : _creating
            ? s.Chat_new_folder
            : widget.directory
                ? s.Chat_history_folders
                : s.Chat_move_to_folder;
    return PopScope<_Destination>(
      canPop: !_creating && pending == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: SafeArea(
        top: false,
        child: Padding(
          padding:
              EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .78),
            child: CustomScrollView(
              shrinkWrap: true,
              controller: _scroll,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverToBoxAdapter(
                    child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 8, 12),
                  child: Row(children: [
                    Expanded(
                        child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                            header: true,
                            child: Text(
                              heading,
                              style: theme.textTheme.titleLarge,
                            )),
                        if (!widget.directory) ...[
                          const SizedBox(height: 4),
                          Text(
                            title == null
                                ? s.Chat_history_selected(widget.targets.length)
                                : title.isEmpty
                                    ? s.Chat_untitled_chat
                                    : title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium
                                ?.copyWith(color: colors.onSurfaceVariant),
                          ),
                        ],
                      ],
                    )),
                    CloseButton(onPressed: () {
                      if (ModalRoute.of(context)?.isCurrent == true) {
                        Navigator.pop(context);
                      }
                    }),
                  ]),
                )),
                if (pending != null)
                  SliverToBoxAdapter(child: _confirmation(s, pending))
                else if (_creating)
                  SliverToBoxAdapter(child: _editor(s))
                else
                  ..._destinations(s, colors),
                const SliverToBoxAdapter(child: SizedBox(height: 16)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _confirmation(S s, _Destination choice) {
    final destination = choice.newName ?? widget.names[choice.folderId];
    final valid = choice.folderId == null || destination != null;
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (valid) ...[
          ListTile(
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadii.md)),
            tileColor: colors.surfaceContainer,
            leading: Icon(destination == null
                ? Icons.folder_off_outlined
                : Icons.drive_file_move_outline),
            title: Text(destination ?? s.Chat_remove_from_folder),
          ),
          const SizedBox(height: 16),
          Text(s.Chat_history_move_unpin(choice.unpins.length)),
        ] else
          Text(s.Chat_no_matching_folders),
        const SizedBox(height: 16),
        OverflowBar(
            alignment: MainAxisAlignment.end,
            overflowAlignment: OverflowBarAlignment.end,
            spacing: 8,
            children: [
              TextButton(onPressed: _back, child: Text(s.Chat_cancel)),
              FilledButton(
                key: const Key('chat-folder-confirm'),
                onPressed: valid
                    ? () {
                        if (_pending == choice) _finish(choice);
                      }
                    : null,
                child: Text(s.Chat_history_move_confirm,
                    textAlign: TextAlign.center),
              ),
            ]),
      ]),
    );
  }

  Widget _editor(S s) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
        child: Column(children: [
          TextField(
            key: const Key('chat-folder-name'),
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: s.Chat_folder_name),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _create(),
          ),
          const SizedBox(height: 16),
          OverflowBar(
            alignment: MainAxisAlignment.end,
            overflowAlignment: OverflowBarAlignment.end,
            spacing: 8,
            children: [
              TextButton(
                  onPressed: () => _showEditor(false),
                  child: Text(s.Chat_cancel)),
              FilledButton(
                onPressed: _name.text.trim().isEmpty ? null : _create,
                child: Text(s.Chat_save),
              ),
            ],
          ),
        ]),
      );

  List<Widget> _destinations(S s, ColorScheme colors) {
    final folders = widget.folders;
    final sources = widget.sourceIds;
    final current = sources.singleOrNull;
    final names = widget.names;
    final query = ChatHistoryQuery(_search.text);
    final matches = query.isEmpty
        ? folders
        : folders
            .where((folder) => query
                .matchesTitle('${folder.name} ${names[folder.parentId] ?? ''}'))
            .toList();
    return [
      if (folders.isNotEmpty)
        PinnedHeaderSliver(
            child: Material(
          color: colors.surface,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: TextField(
              key: const Key('chat-folder-search'),
              controller: _search,
              textInputAction: TextInputAction.search,
              onChanged: (_) => _filter(),
              decoration: InputDecoration(
                hintText: s.Chat_search_folders,
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: s.Chat_clear_search,
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => _filter(clear: true),
                      ),
                isDense: true,
                fillColor: colors.surfaceContainer,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        )),
      SliverToBoxAdapter(
          child: Column(children: [
        ListTile(
          key: const Key('chat-folder-create'),
          leading: const Icon(Icons.create_new_folder_outlined),
          textColor: colors.primary,
          iconColor: colors.primary,
          title: Text(s.Chat_new_folder),
          onTap: () => _showEditor(true),
        ),
        if (sources.any((id) => id != null) && query.isEmpty)
          ListTile(
            key: const Key('chat-folder-remove'),
            leading: const Icon(Icons.folder_off_outlined),
            title: Text(s.Chat_remove_from_folder),
            onTap: () => _choose(),
          ),
        const Divider(height: 12, indent: 16, endIndent: 16),
        if (matches.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              folders.isEmpty ? s.Chat_no_folders : s.Chat_no_matching_folders,
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
          ),
      ])),
      SliverList.builder(
        itemCount: matches.length,
        itemBuilder: (_, index) {
          final folder = matches[index];
          final parent = names[folder.parentId];
          final selected = current == folder.id;
          final count = widget.directory ? widget.counts[folder.id] : null;
          return ListTile(
            key: ValueKey('chat-folder-destination-${folder.id}'),
            selected: selected,
            selectedTileColor: colors.primaryContainer,
            selectedColor: colors.onPrimaryContainer,
            leading:
                Icon(selected ? Icons.folder_rounded : Icons.folder_outlined),
            title: Text.rich(
                chatHistoryMatch(folder.name, query.highlight, colors),
                maxLines: 2,
                overflow: TextOverflow.ellipsis),
            subtitle: parent == null
                ? null
                : Text.rich(chatHistoryMatch(parent, query.highlight, colors),
                    maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: count != null
                ? Tooltip(
                    message: s.Chat_history_folder_count(count),
                    child: Container(
                      key: ValueKey('chat-folder-count-${folder.id}'),
                      constraints: const BoxConstraints(maxWidth: 80),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                      ),
                      child: Text('$count',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium
                              ?.copyWith(color: colors.onSurfaceVariant)),
                    ))
                : selected
                    ? const Icon(Icons.check_rounded)
                    : null,
            onTap: selected ? null : () => _choose(folderId: folder.id),
          );
        },
      ),
    ];
  }
}
