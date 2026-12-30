import 'package:domain/chat/entities/chat.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../viewModels/chat_view_model.dart';
import 'chat_history_activity.dart';
import 'chat_history_export.dart';
import 'chat_history_folder_picker.dart';
import 'chat_history_labels.dart';

enum _Action { favorite, pin, labels, move }

enum _Selection { all, clear, invert, excludeSaved, excludeDrafts }

/// A flat list makes the selection scope explicit, even for collapsed folders.
/// The drawer keeps its existing filters and scroll position behind this view.
class ChatHistoryManagement extends StatefulWidget {
  const ChatHistoryManagement(
      {super.key,
      required this.model,
      required this.chats,
      required this.onClose,
      required this.activity,
      required this.onView,
      this.initialId,
      required this.rowBuilder});

  final ChatViewModel model;
  final List<Chat> chats;
  final VoidCallback onClose;
  final ChatHistoryActivity activity;
  final ValueChanged<bool> onView;
  final String? initialId;
  final Widget Function(Chat, bool, VoidCallback) rowBuilder;

  @override
  State<ChatHistoryManagement> createState() => _ChatHistoryManagementState();
}

class _ChatHistoryManagementState extends State<ChatHistoryManagement> {
  final _scroll = ScrollController(keepScrollOffset: false);
  final _selected = <String>{};
  final _selectionFocus = FocusNode(debugLabel: 'History selection');
  bool _working = false;
  bool _onlySelected = false;
  String? _anchor;
  bool get _locked => _working || widget.activity.busy;
  String? _feedback;
  late final Object _owner;

  @override
  void initState() {
    super.initState();
    _owner = widget.model.chatSessionKey;
    // The search field is kept offstage. Explicitly transfer focus when
    // entering management from an active search, even on a second visit.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_current && ModalRoute.isCurrentOf(context) == true) {
        _selectionFocus.requestFocus();
      }
    });
    if (widget.initialId case final id?
        when widget.chats.any((c) => c.id == id)) {
      _selected.add(id);
      _anchor = id;
    }
  }

  bool get _current =>
      mounted &&
      !widget.model.isDisposed &&
      _owner == widget.model.chatSessionKey;

  @override
  void dispose() {
    _scroll.dispose();
    _selectionFocus.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ChatHistoryManagement oldWidget) {
    super.didUpdateWidget(oldWidget);
    _selected.retainAll(widget.chats.map((c) => c.id));
    if (_selected.isEmpty) _onlySelected = false;
  }

  void _toggle(Chat chat) {
    if (!_current || _locked || !widget.chats.contains(chat)) return;
    widget.activity.dismiss();
    setState(() {
      _feedback = null;
      final range = !_onlySelected &&
          HardwareKeyboard.instance.isShiftPressed &&
          _selected.contains(_anchor);
      if (range) {
        final start = widget.chats.indexWhere((row) => row.id == _anchor);
        final end = widget.chats.indexOf(chat);
        final rows = start <= end
            ? widget.chats.getRange(start, end + 1)
            : widget.chats.getRange(end, start + 1);
        _selected.addAll(rows.map((row) => row.id));
      } else {
        if (!_selected.add(chat.id)) _selected.remove(chat.id);
        _anchor = _selected.contains(chat.id) ? chat.id : null;
      }
      if (_selected.isEmpty) _onlySelected = false;
    });
  }

  Future<void> _organize(_Action action) async {
    if (!_current || _locked || _selected.isEmpty) return;
    widget.activity.dismiss();
    final model = widget.model;
    final s = S.maybeOf(context) ?? S();
    final targets =
        widget.chats.where((c) => _selected.contains(c.id)).toList();
    if (targets.isEmpty) return;
    final store = model.chatCollections;
    final ids = targets.map((chat) => chat.id).toSet();
    setState(() {
      _working = true;
      _feedback = null;
    });
    String? feedback;
    final completed = <String>{};
    try {
      switch (action) {
        case _Action.favorite:
          final add = !ids.every(store.isFavorite);
          final pending =
              ids.where((id) => store.isFavorite(id) != add).toSet();
          if (await store.setFavorites(pending, add)) {
            completed.addAll(ids);
            feedback = add
                ? s.Chat_history_favorited_count(pending.length)
                : s.Chat_history_unfavorited_count(pending.length);
          } else {
            feedback = s.Chat_history_save_error;
          }
        case _Action.pin:
          final pins = model.pinnedChats.map((c) => c.id).toSet();
          final pin = !ids.every(pins.contains);
          final changes =
              targets.where((c) => pins.contains(c.id) != pin).toList();
          final changed = await model.setChatsPinned(changes, pinned: pin);
          completed.addAll(ids.where((id) => pins.contains(id) == pin));
          completed.addAll(changed);
          feedback = changed.length != changes.length
              ? s.Chat_history_incomplete(changes.length - changed.length)
              : pin
                  ? s.Chat_history_pinned_count(changed.length)
                  : s.Chat_history_unpinned_count(changed.length);
        case _Action.labels:
          await showChatLabels(context, model, targets: targets);
        case _Action.move:
          final moved =
              await showChatHistoryBatchFolderPicker(context, model, targets);
          if (moved == null) return;
          completed.addAll(moved);
          feedback = moved.length == targets.length
              ? s.Chat_history_moved_count(moved.length)
              : s.Chat_history_incomplete(targets.length - moved.length);
      }
    } finally {
      if (_current) {
        if (feedback != null && _scroll.hasClients) _scroll.jumpTo(0);
        setState(() {
          _working = false;
          _feedback = feedback;
          _selected.removeAll(completed);
          if (_selected.isEmpty) _onlySelected = false;
        });
      }
    }
  }

  Widget _actions(S s, ThemeData theme) {
    final model = widget.model;
    final pinned = model.pinnedChats.map((chat) => chat.id).toSet();
    final unpin = _selected.isNotEmpty && _selected.every(pinned.contains);
    final remove = _selected.isNotEmpty &&
        _selected.every(model.chatCollections.isFavorite);
    final enabled = !_locked && _selected.isNotEmpty;
    final compact = MediaQuery.textScalerOf(context).scale(12) > 16;

    Widget item(String name, IconData icon, String label, VoidCallback onTap,
        {String? tip, Color? color}) {
      return Expanded(
          child: Tooltip(
        message: tip ?? label,
        child: TextButton(
          key: ValueKey('chat-history-batch-$name'),
          style: TextButton.styleFrom(
              foregroundColor: color,
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
              minimumSize: const Size(48, 48)),
          onPressed: enabled ? onTap : null,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 22),
            if (!compact) ...[
              const SizedBox(height: 3),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, letterSpacing: 0)),
            ],
          ]),
        ),
      ));
    }

    return Material(
        color: theme.colorScheme.surfaceContainerLow,
        child: Row(children: [
          item(
              _Action.favorite.name,
              remove ? Icons.star_outline_rounded : Icons.star_rounded,
              remove ? s.Chat_history_unstar : s.Chat_history_star,
              () => _organize(_Action.favorite),
              tip:
                  remove ? s.Chat_history_unfavorite : s.Chat_history_favorite),
          if (!model.showingArchivedChats)
            item(
                _Action.pin.name,
                unpin ? Icons.push_pin_outlined : Icons.push_pin_rounded,
                unpin ? s.Chat_unpin : s.Chat_pin,
                () => _organize(_Action.pin)),
          item(_Action.labels.name, Icons.label_outline_rounded,
              s.Chat_history_labels, () => _organize(_Action.labels),
              tip: s.Chat_history_label_edit),
          if (!model.showingArchivedChats)
            item(_Action.move.name, Icons.drive_file_move_outline,
                s.Chat_history_move, () => _organize(_Action.move),
                tip: s.Chat_move_to_folder),
          item('delete', Icons.delete_outline_rounded, s.Chat_delete,
              () => _apply(ChatHistoryAction.delete),
              color: theme.colorScheme.error),
        ]));
  }

  Future<void> _apply(ChatHistoryAction action, [List<Chat>? targets]) async {
    if (!_current || _locked) return;
    final chats =
        targets ?? widget.chats.where((c) => _selected.contains(c.id)).toList();
    if (chats.isEmpty) return;
    final changed =
        await widget.activity.change(context, widget.model, chats, action);
    if (!_current || changed == null) return;
    _top();
    setState(() {
      _selected.removeAll(changed);
      if (_selected.isEmpty) _onlySelected = false;
      _feedback = null;
    });
  }

  void _top() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _changeSelection(_Selection change) {
    if (!_current || _locked) return;
    final model = widget.model;
    final pinned = model.pinnedChats.map((row) => row.id).toSet();
    final store = model.chatCollections;
    final ids = widget.chats.map((c) => c.id).toSet();
    widget.activity.dismiss();
    _top();
    setState(() {
      _feedback = null;
      _anchor = null;
      _onlySelected = false;
      switch (change) {
        case _Selection.all:
          _selected.addAll(ids);
        case _Selection.clear:
          _selected.clear();
        case _Selection.invert:
          final complement = ids.difference(_selected);
          _selected
            ..clear()
            ..addAll(complement);
        case _Selection.excludeSaved:
          _selected
              .removeWhere((id) => pinned.contains(id) || store.isFavorite(id));
        case _Selection.excludeDrafts:
          _selected.removeWhere(model.hasDraft);
      }
    });
  }

  Widget _selectionTools(S s, ThemeData theme, bool all) {
    final model = widget.model;
    final saved = _selected.isNotEmpty &&
        (_selected.any(model.chatCollections.isFavorite) ||
            model.pinnedChats.any((c) => _selected.contains(c.id)));
    final drafts = _selected.any(model.hasDraft);
    PopupMenuEntry<_Selection> option(
            _Selection choice, String key, IconData icon, String label) =>
        PopupMenuItem<_Selection>(
          key: ValueKey('chat-history-$key'),
          value: choice,
          child: Row(children: [
            Icon(icon, size: 20),
            const SizedBox(width: 12),
            Expanded(child: Text(label)),
          ]),
        );
    final selectAll = '${s.Chat_history_select_all} (${widget.chats.length})';
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 6, end: 6),
      child: Row(children: [
        if (_onlySelected)
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const Key('chat-history-selected-only'),
                onPressed: _locked
                    ? null
                    : () {
                        _top();
                        setState(() => _onlySelected = false);
                      },
                icon: const Icon(Icons.arrow_back_rounded, size: 20),
                label: Text(s.Chat_history_show_list,
                    maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
            ),
          )
        else ...[
          Expanded(
            child: InkWell(
              key: const Key('chat-history-select-all'),
              onTap: _locked
                  ? null
                  : () =>
                      _changeSelection(all ? _Selection.clear : _Selection.all),
              child: MergeSemantics(
                child: Row(children: [
                  Checkbox(
                    value: all
                        ? true
                        : _selected.isEmpty
                            ? false
                            : null,
                    tristate: true,
                    onChanged: _locked
                        ? null
                        : (_) => _changeSelection(
                            all ? _Selection.clear : _Selection.all),
                  ),
                  Expanded(
                      child: Text(selectAll,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium)),
                ]),
              ),
            ),
          ),
          IconButton(
            key: const Key('chat-history-selected-only'),
            tooltip: s.Chat_history_selected_only,
            icon: const Icon(Icons.filter_list_rounded),
            onPressed: _locked || _selected.isEmpty
                ? null
                : () {
                    _top();
                    setState(() => _onlySelected = true);
                  },
          ),
        ],
        PopupMenuButton<_Selection>(
          key: const Key('chat-history-selection-menu'),
          tooltip: s.Chat_history_selection_menu,
          enabled: !_locked,
          icon: const Icon(Icons.more_horiz_rounded),
          onSelected: _changeSelection,
          itemBuilder: (_) => [
            if (!_onlySelected)
              option(_Selection.invert, 'invert', Icons.flip_to_back_rounded,
                  s.Chat_history_invert),
            if (_selected.isNotEmpty)
              option(_Selection.clear, 'clear-selection',
                  Icons.deselect_rounded, s.Chat_history_clear_selection),
            if (saved)
              option(_Selection.excludeSaved, 'exclude-saved',
                  Icons.star_outline_rounded, s.Chat_history_exclude_saved),
            if (drafts)
              option(_Selection.excludeDrafts, 'exclude-drafts',
                  Icons.edit_note_rounded, s.Chat_history_exclude_drafts),
          ],
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.maybeOf(context) ?? S();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final archive = !widget.model.showingArchivedChats;
    final all = _selected.isNotEmpty && _selected.length == widget.chats.length;
    final label = archive ? s.Chat_archive : s.Chat_restore;
    final compact = MediaQuery.textScalerOf(context).scale(14) > 18;
    final rows = _onlySelected
        ? widget.chats.where((c) => _selected.contains(c.id)).toList()
        : widget.chats;
    final notice = ChatHistoryNotice(
      activity: widget.activity,
      model: widget.model,
      chats: widget.chats,
      onView: widget.onView,
      onRetry: _apply,
    );
    final header = Material(
        color: colors.surface,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 12, 4),
            child: Row(children: [
              IconButton(
                key: const Key('chat-history-exit-selection'),
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: _locked ? null : widget.onClose,
                icon: const Icon(Icons.close_rounded),
              ),
              Expanded(
                  child: Text(s.Chat_history_selected(_selected.length),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700))),
              IconButton(
                key: const Key('chat-history-batch-export'),
                tooltip: s.Chat_history_export_selection,
                onPressed: _locked || _selected.isEmpty
                    ? null
                    : () => showChatExport(
                          context,
                          widget.model,
                          widget.chats
                              .where((chat) => _selected.contains(chat.id))
                              .toList(),
                        ),
                icon: const Icon(Icons.download_outlined),
              ),
              const SizedBox(width: 4),
              Tooltip(
                  message: label,
                  child: FilledButton(
                    key: const Key('chat-history-apply'),
                    style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 12)),
                    onPressed: _locked || _selected.isEmpty
                        ? null
                        : () => _apply(archive
                            ? ChatHistoryAction.archive
                            : ChatHistoryAction.restore),
                    child: compact
                        ? Icon(archive
                            ? Icons.archive_outlined
                            : Icons.unarchive_outlined)
                        : Text(label),
                  )),
            ]),
          ),
          if (widget.chats.isNotEmpty) _selectionTools(s, theme, all),
          if (_working && ModalRoute.isCurrentOf(context) == true)
            const LinearProgressIndicator()
          else
            Divider(height: 1, color: colors.outlineVariant),
        ]));
    return CallbackShortcuts(
        bindings: {
          if (!_locked) ...{
            if (!_onlySelected)
              for (final shortcut in const [
                SingleActivator(LogicalKeyboardKey.keyA, control: true),
                SingleActivator(LogicalKeyboardKey.keyA, meta: true),
              ])
                shortcut: () => _changeSelection(_Selection.all),
            const SingleActivator(LogicalKeyboardKey.escape): widget.onClose,
          }
        },
        child: Focus(
            focusNode: _selectionFocus,
            child: LayoutBuilder(builder: (context, constraints) {
              final short = constraints.maxHeight < 280;
              return Column(children: [
                Expanded(
                    child: CustomScrollView(
                  key: const Key('chat-history-selection'),
                  controller: _scroll,
                  slivers: [
                    if (short)
                      SliverToBoxAdapter(child: header)
                    else
                      PinnedHeaderSliver(child: header),
                    if (!widget.activity.busy && widget.activity.visible)
                      SliverToBoxAdapter(child: notice)
                    else if (_feedback != null && !_locked)
                      SliverToBoxAdapter(
                          child: Semantics(
                              liveRegion: true,
                              child: Container(
                                color: colors.secondaryContainer,
                                padding: const EdgeInsets.all(16),
                                child: Text(_feedback!,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                        color: colors.onSecondaryContainer)),
                              )))
                    else if (widget.chats.isEmpty && !_locked)
                      SliverToBoxAdapter(
                          child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(s.Chat_no_matching_chats,
                                  textAlign: TextAlign.center))),
                    SliverList.builder(
                      itemCount: rows.length,
                      itemBuilder: (_, index) {
                        final chat = rows[index];
                        return IgnorePointer(
                            ignoring: _locked,
                            child: widget.rowBuilder(
                                chat,
                                _selected.contains(chat.id),
                                () => _toggle(chat)));
                      },
                    ),
                  ],
                )),
                if (widget.activity.busy && widget.activity.visible)
                  ConstrainedBox(
                      constraints: BoxConstraints(
                          maxHeight: constraints.maxHeight * .55),
                      child:
                          SingleChildScrollView(primary: false, child: notice))
                else if (widget.chats.isNotEmpty)
                  _actions(s, theme),
              ]);
            })));
  }
}
