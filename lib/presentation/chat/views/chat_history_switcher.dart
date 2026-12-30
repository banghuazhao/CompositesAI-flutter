import 'dart:math' as math;

import 'package:domain/chat/entities/chat.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/util/app_theme.dart';

import '../model/chat_history_groups.dart';
import '../model/chat_history_search.dart';
import '../viewModels/chat_view_model.dart';
import 'chat_history_match.dart';
import 'chat_history_sheet.dart';

/// Both entry points leave the active conversation alone on a repeated tap.
/// Changing conversations invalidates the active stream, so ask first.
Future<void> openHistoryChat(
    BuildContext context, ChatViewModel model, Chat? target) async {
  final session = model.chatSessionKey;
  final selection = model.chatSelectionRevision;
  bool current() =>
      context.mounted &&
      !model.isDisposed &&
      model.isLoggedIn &&
      model.chatSessionKey == session &&
      model.chatSelectionRevision == selection;
  if (!current()) return;
  final scaffold = Scaffold.maybeOf(context);
  final switching = target == null || model.selectedChat?.id != target.id;
  if (switching && model.isSendingMessage) {
    final s = S.maybeOf(context) ?? S();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(s.Chat_history_switch_confirm),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(s.Chat_cancel)),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(s.Chat_history_switch_action)),
        ],
      ),
    );
    if (ok != true || !current()) return;
  }
  if (target == null) {
    model.onTapNewChat();
  } else if (switching) {
    model.selectChat(target);
  }
  if (scaffold?.mounted == true && scaffold!.isDrawerOpen) {
    scaffold.closeDrawer();
  }
}

/// Temporary search is independent of drawer filters. It never fetches rows,
/// loads a chat for a preview, or holds on to a previous session's titles.
Future<void> showChatHistorySwitcher(BuildContext context, ChatViewModel model,
    {bool keyboard = false}) async {
  final id = await showHistorySheet<String>(
    context: context,
    model: model,
    trackSelection: true,
    builder: (_) => _Switcher(model: model, keyboard: keyboard),
  );
  if (id == null || !context.mounted) return;
  final chat = model.historyIndex.byId[id];
  if (chat != null) await openHistoryChat(context, model, chat);
}

class _Switcher extends StatefulWidget {
  const _Switcher({required this.model, required this.keyboard});
  final ChatViewModel model;
  final bool keyboard;

  @override
  State<_Switcher> createState() => _SwitcherState();
}

class _SwitcherState extends State<_Switcher> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  late final _focus = FocusNode(onKeyEvent: _onKey);
  int _cursor = 0;
  bool _closing = false;
  late ChatHistoryIndex _index;
  late Set<String> _pinned;
  late ChatHistoryQuery _query;
  late List<Chat> _ordered;
  late List<Chat> _matches;
  int _recentCount = 0;
  late double _extent;
  late double _labelHeight;
  int get _recent => _query.isEmpty ? _recentCount : 0;

  @override
  void initState() {
    super.initState();
    _loadRows();
  }

  @override
  void didUpdateWidget(_Switcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    _loadRows();
  }

  void _loadRows() {
    final model = widget.model;
    _index = model.historyIndex;
    _pinned = model.pinnedChats.map((chat) => chat.id).toSet();
    final others = Map.of(_index.byId)..remove(model.selectedChat?.id);
    final recent = <Chat>[
      for (final id in model.recentChatIds)
        if (others.remove(id) case final chat?) chat,
    ];
    _recentCount = recent.length;
    final store = model.chatCollections;
    final rest = groupChatHistory(others.values).values.expand((rows) => rows);
    _ordered = [
      ...recent,
      ...rest.where((chat) => store.isFavorite(chat.id)),
      ...rest.where((chat) => !store.isFavorite(chat.id)),
    ];
    _filter();
  }

  // Keep the result snapshot in sync before the next paint. A platform
  // keyboard may deliver its Go action in the same frame as the last edit.
  void _filter() {
    _query = ChatHistoryQuery(_input.text);
    _matches = _query.search(_ordered,
        folderOf: _index.folderOf,
        labelsFor: widget.model.chatCollections.labelsFor);
    _cursor = _cursor.clamp(0, math.max(0, _matches.length - 1));
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _search(String _) {
    setState(() {
      _cursor = 0;
      _filter();
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _choose(String id) {
    if (_closing || ModalRoute.of(context)?.isCurrent != true) return;
    _closing = true;
    Navigator.pop(context, id);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || !_input.value.composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      Navigator.maybePop(context);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (_matches.isNotEmpty) _choose(_matches[_cursor].id);
      return KeyEventResult.handled;
    }
    if (_matches.isEmpty ||
        (key != LogicalKeyboardKey.arrowDown &&
            key != LogicalKeyboardKey.arrowUp)) {
      return KeyEventResult.ignored;
    }
    setState(() {
      _cursor = (_cursor + (key == LogicalKeyboardKey.arrowDown ? 1 : -1))
          .clamp(0, _matches.length - 1);
    });
    if (_scroll.hasClients) {
      final position = _scroll.position;
      final top = _extent * _cursor +
          _labelHeight * (_recent > 0 && _cursor >= _recent ? 2 : 1);
      final offset = _cursor == 0
          ? 0.0
          : position.pixels.clamp(
              math.min(top, top + _extent - position.viewportDimension), top);
      _scroll.jumpTo(offset.clamp(0.0, position.maxScrollExtent).toDouble());
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final s = S.maybeOf(context) ?? S();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final scale = MediaQuery.textScalerOf(context);
    _extent = math.max(68, scale.scale(16) * 1.4 + scale.scale(12) * 1.35 + 22);
    _labelHeight = scale.scale(13) * 1.4 + 16;
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: SafeArea(
          top: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final tight = constraints.maxHeight < 310;
              return SizedBox(
                height: math.min(constraints.maxHeight, 600),
                child: Column(children: [
                  if (!tight)
                    Padding(
                      padding:
                          const EdgeInsetsDirectional.fromSTEB(20, 8, 8, 0),
                      child: Row(children: [
                        Expanded(
                            child: Text(s.Chat_history_switch,
                                style: theme.textTheme.titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w700),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis)),
                        const CloseButton(),
                      ]),
                    ),
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: TextField(
                      key: const Key('chat-switch-search'),
                      autofocus: widget.keyboard,
                      focusNode: _focus,
                      controller: _input,
                      onChanged: _search,
                      textInputAction: TextInputAction.go,
                      onSubmitted: (_) {
                        if (_matches.isNotEmpty) _choose(_matches[_cursor].id);
                      },
                      decoration: InputDecoration(
                        isDense: true,
                        filled: true,
                        fillColor: colors.surfaceContainer,
                        hintText: s.Chat_search_chats,
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _input.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: s.Chat_clear_search,
                                onPressed: () {
                                  _input.clear();
                                  _search('');
                                  _focus.requestFocus();
                                },
                                icon: const Icon(Icons.close_rounded, size: 20),
                              ),
                      ),
                    ),
                  ),
                  Expanded(child: _results(s)),
                ]),
              );
            },
          )),
    );
  }

  Widget _results(S s) {
    if (_matches.isEmpty) {
      final message = _query.isEmpty
          ? s.Chat_history_switch_empty
          : widget.model.allChatsLoaded
              ? s.Chat_no_matching_chats
              : s.Chat_history_no_loaded_matches;
      return Center(
          child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Text(message, textAlign: TextAlign.center),
      ));
    }
    final secondLabel = _recent > 0 && _recent < _matches.length;
    bool heading(int index) =>
        index == 0 || secondLabel && index == _recent + 1;
    return ListView.builder(
      controller: _scroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
      itemCount: _matches.length + (secondLabel ? 2 : 1),
      itemExtentBuilder: (i, _) => heading(i) ? _labelHeight : _extent,
      itemBuilder: (context, i) {
        if (heading(i)) {
          final title = !_query.isEmpty
              ? s.Chat_history_results
              : i == 0 && _recent > 0
                  ? s.Chat_history_recent
                  : s.Chat_history_other;
          final theme = Theme.of(context);
          return Semantics(
              header: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 13))),
              ));
        }
        return _row(i - (secondLabel && i > _recent + 1 ? 2 : 1), s);
      },
    );
  }

  Widget _row(int row, S s) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final chat = _matches[row];
    final selected = _cursor == row;
    final title =
        chat.title.trim().isEmpty ? s.Chat_untitled_chat : chat.title.trim();
    final store = widget.model.chatCollections;
    final icon = store.isFavorite(chat.id)
        ? Icons.star_rounded
        : row < _recent
            ? Icons.history_rounded
            : _pinned.contains(chat.id)
                ? Icons.push_pin_outlined
                : Icons.chat_bubble_outline_rounded;
    final content = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(chatHistoryMatch(title, _query.highlight, colors),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyLarge
                ?.copyWith(height: 1.35, fontWeight: FontWeight.w600)),
        ChatHistoryDetails(
            chat: chat,
            folder: _index.folderOf(chat),
            labels: store.labelsFor(chat.id),
            highlight: _query.highlight,
            draft: widget.model.hasDraft(chat.id) ? s.Chat_draft : null),
      ],
    );
    return Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected ? colors.primaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadii.md),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey('chat-switch-${chat.id}'),
            onTap: () => _choose(chat.id),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(children: [
                Icon(icon,
                    color: selected ? colors.primary : colors.onSurfaceVariant,
                    size: 21),
                const SizedBox(width: 12),
                Expanded(child: content),
                if (selected) ...[
                  const SizedBox(width: 8),
                  Icon(
                      widget.keyboard
                          ? Icons.subdirectory_arrow_left_rounded
                          : Icons.arrow_forward_rounded,
                      color: colors.primary,
                      size: 18),
                ],
              ]),
            ),
          ),
        ));
  }
}
