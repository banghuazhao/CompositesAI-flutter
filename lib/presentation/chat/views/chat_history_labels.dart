import 'package:domain/chat/entities/chat.dart';
import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../controllers/chat_collections.dart';
import '../model/chat_history_search.dart';
import '../viewModels/chat_view_model.dart';
import 'chat_history_match.dart';
import 'chat_history_sheet.dart';

enum _Category { all, unlabeled, unfiled, label }

/// Built-in filters use distinct identities so labels may have any name.
class ChatCategory {
  const ChatCategory._(this._type, [this.name]);
  const ChatCategory.label(String name) : this._(_Category.label, name);

  static const all = ChatCategory._(_Category.all);
  static const unlabeled = ChatCategory._(_Category.unlabeled);
  static const unfiled = ChatCategory._(_Category.unfiled);
  final _Category _type;
  final String? name;

  String title(S s) => switch (_type) {
        _Category.all => s.Chat_history_all_labels,
        _Category.unlabeled => s.Chat_history_unlabeled,
        _Category.unfiled => s.Chat_history_unfiled,
        _Category.label => name!,
      };

  bool includes(Chat chat, ChatHistoryIndex index, ChatCollections store) =>
      switch (_type) {
        _Category.all => true,
        _Category.unlabeled => store.labelsFor(chat.id).isEmpty,
        _Category.unfiled => !index.membership.containsKey(chat.id),
        _Category.label => store.hasLabel(chat.id, name!),
      };
}

/// Without a selection this is the category browser. With a selection each
/// checkbox adds or removes just that label, preserving unrelated memberships.
Future<void> showChatLabels(
  BuildContext context,
  ChatViewModel model, {
  List<Chat> targets = const [],
  ChatCategory active = ChatCategory.all,
  ValueChanged<ChatCategory>? onFilter,
}) async {
  final ids = targets.map((chat) => chat.id).toSet();
  await showHistorySheet<bool>(
    context: context,
    model: model,
    showDragHandle: true,
    builder: (_) =>
        _Labels(model: model, ids: ids, active: active, onFilter: onFilter),
  );
}

class _Labels extends StatefulWidget {
  const _Labels(
      {required this.model,
      required this.ids,
      required this.active,
      this.onFilter});
  final ChatViewModel model;
  final Set<String> ids;
  final ChatCategory active;
  final ValueChanged<ChatCategory>? onFilter;
  @override
  State<_Labels> createState() => _LabelsState();
}

enum _Edit { create, rename, delete }

class _LabelsState extends State<_Labels> {
  final _name = TextEditingController();
  final _search = TextEditingController();
  final _scroll = ScrollController();
  late ChatCategory _active = widget.active;
  late final Object _session;
  @override
  void initState() {
    super.initState();
    _session = widget.model.chatSessionKey;
  }

  bool get _current =>
      mounted &&
      !widget.model.isDisposed &&
      _session == widget.model.chatSessionKey;

  bool _busy = false;
  bool _error = false;
  _Edit? _edit;
  String? _original;
  bool get _assign => widget.ids.isNotEmpty;
  ChatCollections get _store => widget.model.chatCollections;

  @override
  void dispose() {
    _name.dispose();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _top() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _open(_Edit? mode, [String? name]) {
    if (!_current || _busy) return;
    _top();
    _name.text = name ?? _search.text.trim();
    setState(() {
      _error = false;
      _edit = mode;
      _original = name;
    });
  }

  bool get _duplicate {
    final text = _name.text.trim().toLowerCase();
    return text != _original?.toLowerCase() &&
        _store.labels.any((label) => label.toLowerCase() == text);
  }

  Future<bool> _save(Future<bool> Function() change) async {
    if (!_current || _busy || ModalRoute.of(context)?.isCurrent != true) {
      return false;
    }
    setState(() {
      _busy = true;
      _error = false;
    });
    final saved = await change();
    if (!_current) return false;
    setState(() {
      _busy = false;
      _error = !saved;
    });
    if (!saved) _top();
    return saved;
  }

  Future<void> _commit() async {
    if (!_current) return;
    final name = _name.text.trim();
    final old = _original;
    final edit = _edit;
    if (edit == null || name.isEmpty || _duplicate) return;
    final saved = await _save(() => switch (edit) {
          _Edit.create => _store.setLabel(widget.ids, name, true),
          _Edit.rename => _store.renameLabel(old!, name),
          _Edit.delete => _store.deleteLabel(old!),
        });
    if (!mounted || !saved) return;
    if (old != null && old == _active.name) {
      _active =
          edit == _Edit.delete ? ChatCategory.all : ChatCategory.label(name);
      widget.onFilter?.call(_active);
    }
    _search.clear();
    _open(null);
  }

  void _filter(ChatCategory category) {
    if (!_current || _busy) return;
    widget.onFilter?.call(category);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.maybeOf(context) ?? S();
    final theme = Theme.of(context);
    final title = switch (_edit) {
      _Edit.create => s.Chat_history_label_new,
      _Edit.rename => s.Chat_history_label_rename,
      _Edit.delete => s.Chat_history_label_delete,
      null => _assign ? s.Chat_history_label_edit : s.Chat_history_labels,
    };
    return PopScope<bool>(
      canPop: _edit == null && !_busy,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !_busy) _open(null);
      },
      child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .8),
              child: CustomScrollView(
                controller: _scroll,
                shrinkWrap: true,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  SliverToBoxAdapter(
                      child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 8, 8),
                    child: Row(children: [
                      Expanded(
                          child: Semantics(
                              header: true,
                              child: Text(title,
                                  style: theme.textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.bold)))),
                      if (_edit == null && _assign)
                        TextButton(
                            key: const Key('chat-labels-done'),
                            onPressed:
                                _busy ? null : () => Navigator.pop(context),
                            child: Text(s.Chat_composer_done))
                      else if (_edit == null)
                        const CloseButton(),
                    ]),
                  )),
                  if (_error)
                    SliverToBoxAdapter(
                        child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Semantics(
                                liveRegion: true,
                                child: Text(s.Chat_history_save_error,
                                    style: TextStyle(
                                        color: theme.colorScheme.error))))),
                  if (_edit != null)
                    SliverToBoxAdapter(child: _editor(s))
                  else
                    ..._rows(s, theme),
                  const SliverToBoxAdapter(child: SizedBox(height: 16)),
                ],
              ),
            ),
          )),
    );
  }

  Widget _editor(S s) {
    final deleting = _edit == _Edit.delete;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (deleting) ...[
          Text(_original!, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(s.Chat_history_label_delete_help),
        ] else
          TextField(
            key: const Key('chat-label-name'),
            autofocus: true,
            controller: _name,
            enabled: !_busy,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() => _error = false),
            onSubmitted: (_) => _commit(),
            decoration: InputDecoration(
                labelText: s.Chat_history_label_name,
                errorText: _duplicate ? s.Chat_history_label_duplicate : null,
                errorMaxLines: 3),
          ),
        const SizedBox(height: 16),
        OverflowBar(alignment: MainAxisAlignment.end, spacing: 8, children: [
          TextButton(
              onPressed: _busy ? null : () => _open(null),
              child: Text(s.Chat_cancel)),
          FilledButton(
            key: const Key('chat-label-save'),
            style: deleting
                ? FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.error)
                : null,
            onPressed: _busy || _name.text.trim().isEmpty || _duplicate
                ? null
                : _commit,
            child: Text(deleting ? s.Chat_delete : s.Chat_save),
          ),
        ]),
      ]),
    );
  }

  List<Widget> _rows(S s, ThemeData theme) {
    final all = _store.labels;
    final query = ChatHistoryQuery(_search.text);
    final labels = all.where(query.matchesTitle).toList();
    final index = widget.model.historyIndex;
    final counts = <String, int>{};
    var unfiled = 0;
    var unlabeled = 0;
    if (!_assign) {
      for (final chat in index.byId.values) {
        if (ChatCategory.unfiled.includes(chat, index, _store)) unfiled++;
        final tags = _store.labelsFor(chat.id);
        if (tags.isEmpty) unlabeled++;
        for (final tag in tags) {
          counts[tag] = (counts[tag] ?? 0) + 1;
        }
      }
    }
    return [
      SliverToBoxAdapter(
          child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Text(
            _assign ? s.Chat_history_label_hint : s.Chat_history_labels_local,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      )),
      if (all.length > 6 || !query.isEmpty)
        SliverToBoxAdapter(
            child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: TextField(
              key: const Key('chat-label-search'),
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                  isDense: true,
                  hintText: s.Chat_history_label_search,
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: s.Chat_clear_search,
                          icon: const Icon(Icons.clear_rounded),
                          onPressed: () => setState(_search.clear)))),
        )),
      SliverToBoxAdapter(
          child: ListTile(
        key: const Key('chat-label-create'),
        enabled: !_busy,
        leading: const Icon(Icons.add_rounded),
        title: Text(s.Chat_history_label_new),
        textColor: theme.colorScheme.primary,
        iconColor: theme.colorScheme.primary,
        onTap: () => _open(_Edit.create),
      )),
      if (!_assign && query.isEmpty)
        SliverToBoxAdapter(
            child: Column(children: [
          _quick(
              s, ChatCategory.all, Icons.all_inbox_outlined, index.byId.length),
          _quick(
              s, ChatCategory.unlabeled, Icons.label_off_outlined, unlabeled),
          _quick(s, ChatCategory.unfiled, Icons.folder_off_outlined, unfiled),
        ])),
      const SliverToBoxAdapter(child: Divider(indent: 16, endIndent: 16)),
      if (labels.isEmpty)
        SliverToBoxAdapter(
            child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
              all.isEmpty
                  ? s.Chat_history_label_empty
                  : '${s.Chat_history_label_new} “${_search.text.trim()}”',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium),
        )),
      SliverList.builder(
          itemCount: labels.length,
          itemBuilder: (_, index) {
            final name = labels[index];
            final title = Text.rich(
                chatHistoryMatch(name, query.highlight, theme.colorScheme),
                maxLines: 2,
                overflow: TextOverflow.ellipsis);
            if (_assign) {
              final number =
                  widget.ids.where((id) => _store.hasLabel(id, name)).length;
              final allHave = number == widget.ids.length;
              return CheckboxListTile(
                key: ValueKey('chat-label-assign-$name'),
                title: title,
                controlAffinity: ListTileControlAffinity.leading,
                tristate: true,
                value: allHave
                    ? true
                    : number == 0
                        ? false
                        : null,
                onChanged: _busy
                    ? null
                    : (_) => _save(
                        () => _store.setLabel(widget.ids, name, !allHave)),
              );
            }
            return ListTile(
              key: ValueKey('chat-label-filter-$name'),
              selected: _active.name == name,
              onTap: () => _filter(ChatCategory.label(name)),
              leading: Icon(_active.name == name
                  ? Icons.check_circle_rounded
                  : Icons.label_outline_rounded),
              title: title,
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('${counts[name] ?? 0}'),
                PopupMenuButton<_Edit>(
                  key: ValueKey('chat-label-options-$name'),
                  tooltip: s.Chat_more_actions,
                  onSelected: (mode) => _open(mode, name),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                        value: _Edit.rename, child: Text(s.Chat_rename)),
                    PopupMenuItem(
                        value: _Edit.delete, child: Text(s.Chat_delete)),
                  ],
                ),
              ]),
            );
          }),
    ];
  }

  Widget _quick(S s, ChatCategory category, IconData icon, int count) =>
      ListTile(
        key: ValueKey('chat-label-scope-${category._type.name}'),
        leading: Icon(_active == category ? Icons.check_circle_rounded : icon),
        selected: _active == category,
        title: Text(category.title(s)),
        trailing: Text('$count'),
        onTap: () => _filter(category),
      );
}
