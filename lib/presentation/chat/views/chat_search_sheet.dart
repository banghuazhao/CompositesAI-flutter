import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../model/chat_message_search.dart';
import '../viewModels/chat_view_model.dart';
import 'chat_message_viewport.dart';
import 'chat_search_context.dart';

/// Finds text in the loaded conversation. This never fetches or sends messages.
Future<ChatSearchSelection?> showChatSearchSheet(
  BuildContext context,
  ChatViewModel viewModel, {
  String initialQuery = '',
  ChatMessageSearchFilter initialFilter = ChatMessageSearchFilter.all,
  ChatMessageSearchMatch? initialMatch,
  bool newestFirst = false,
}) async {
  if (!context.mounted ||
      viewModel.isDisposed ||
      !viewModel.isLoggedIn ||
      viewModel.isLoadingMessages ||
      viewModel.isChangingBranch ||
      viewModel.selectedChat == null ||
      ModalRoute.of(context)?.isCurrent != true) {
    return null;
  }
  final navigator = Navigator.of(context, rootNavigator: true);
  final lifetime = _SearchLifetime(context, viewModel, navigator);
  final route = ModalBottomSheetRoute<ChatSearchSelection>(
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    capturedThemes:
        InheritedTheme.capture(from: context, to: navigator.context),
    builder: (_) => _ChatSearchSheet(
      lifetime: lifetime,
      initialQuery: initialQuery,
      initialFilter: initialFilter,
      initialMatch: initialMatch,
      newestFirst: newestFirst,
    ),
  );
  lifetime.start(route);
  try {
    final selection = await navigator.push(route);
    if (!lifetime.available ||
        selection == null ||
        !selection.match.isCurrent(viewModel.messages)) {
      return null;
    }
    return selection;
  } finally {
    lifetime.dispose();
  }
}

class _SearchLifetime extends ChangeNotifier {
  _SearchLifetime(this.ownerContext, this.viewModel, this.navigator)
      : _session = viewModel.chatSessionKey,
        _chatId = viewModel.selectedChat?.id,
        _selection = viewModel.chatSelectionRevision;

  final BuildContext ownerContext;
  final ChatViewModel viewModel;
  final NavigatorState navigator;
  final Object _session;
  final String? _chatId;
  final int _selection;
  late final ModalBottomSheetRoute<ChatSearchSelection> route;
  bool _active = true;
  bool _closing = false;

  bool get available =>
      _active &&
      !_closing &&
      ownerContext.mounted &&
      !viewModel.isDisposed &&
      viewModel.isLoggedIn &&
      !viewModel.isLoadingMessages &&
      !viewModel.isChangingBranch &&
      viewModel.chatSessionKey == _session &&
      viewModel.selectedChat?.id == _chatId &&
      viewModel.chatSelectionRevision == _selection;

  bool get canInteract => available && route.isCurrent;

  void start(ModalBottomSheetRoute<ChatSearchSelection> value) {
    route = value;
    viewModel.addListener(_onChange);
    viewModel.responseUpdates.addListener(_onChange);
    viewModel.disposalListenable.addListener(_onChange);
    _checkOwnerAfterFrame();
  }

  void _onChange() {
    if (!available) {
      close();
    } else {
      notifyListeners();
    }
  }

  void _checkOwnerAfterFrame() {
    // Observe rendered frames without requesting idle frames or a timer. This
    // also catches removal of the caller while another route covers the sheet.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_active || _closing) return;
      if (!available) {
        close();
      } else {
        _checkOwnerAfterFrame();
      }
    });
  }

  void close() {
    if (!_active || _closing) return;
    _closing = true;
    notifyListeners();
    // Session notifications and owner disposal may happen during a build.
    // Remove only this sheet, including when another route is above it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (navigator.mounted && route.isActive) navigator.removeRoute(route);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _active = false;
    viewModel.removeListener(_onChange);
    viewModel.responseUpdates.removeListener(_onChange);
    viewModel.disposalListenable.removeListener(_onChange);
    super.dispose();
  }
}

class _ChatSearchSheet extends StatefulWidget {
  const _ChatSearchSheet({
    required this.lifetime,
    required this.initialQuery,
    required this.initialFilter,
    required this.initialMatch,
    required this.newestFirst,
  });

  final _SearchLifetime lifetime;
  final String initialQuery;
  final ChatMessageSearchFilter initialFilter;
  final ChatMessageSearchMatch? initialMatch;
  final bool newestFirst;

  @override
  State<_ChatSearchSheet> createState() => _ChatSearchSheetState();
}

class _ChatSearchSheetState extends State<_ChatSearchSheet> {
  late final _query = TextEditingController.fromValue(TextEditingValue(
    text: widget.initialQuery,
    selection: TextSelection.collapsed(offset: widget.initialQuery.length),
  ));
  late ChatMessageSearchFilter _filter = widget.initialFilter;
  late bool _newestFirst = widget.newestFirst;
  final _cache = ChatMessageSearchCache();
  final _scroll = ScrollController(keepScrollOffset: false);
  final _focus = FocusNode();
  late List<int> _turns;
  ChatMessageSearchMatch? _reading;
  int _anchor = 0;
  int _revision = 0;
  late List<ChatMessageSearchMatch> _matches;
  bool _refreshScheduled = false;

  @override
  void initState() {
    super.initState();
    _findMatches();
    _anchor = _matches
        .indexWhere(
            (match) => match.messageIndex == widget.initialMatch?.messageIndex)
        .clamp(0, _matches.length);
    widget.lifetime.addListener(_onConversationChanged);
  }

  void _onConversationChanged() {
    if (!widget.lifetime.available) _matches = const [];
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      if (_refreshScheduled) return;
      _refreshScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _refreshScheduled = false;
        if (mounted) _refresh();
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    } else {
      _refresh();
    }
  }

  void _refresh({bool reset = false}) {
    if (!mounted) return;
    setState(() {
      if (reset) {
        _anchor = 0;
        _revision++;
      }
      _findMatches();
    });
  }

  void _findMatches() {
    if (!widget.lifetime.available) {
      _matches = const [];
      _reading = null;
      return;
    }
    final messages = widget.lifetime.viewModel.messages;
    final results = _cache.find(messages, _query.text, filter: _filter);
    _matches =
        _newestFirst ? results.reversed.toList(growable: false) : results;
    var turn = 0;
    _turns = [
      for (final message in messages)
        if (message.role == 'user') ++turn else turn,
    ];
    if (_anchor >= _matches.length) _anchor = 0;
    if (_reading?.isCurrent(messages) == false) _reading = null;
  }

  void _selectFilter(ChatMessageSearchFilter filter) {
    if (!mounted ||
        !widget.lifetime.canInteract ||
        _reading != null ||
        _filter == filter) {
      return;
    }
    _filter = filter;
    _refresh(reset: true);
  }

  bool _isActive(ChatMessageSearchMatch match, int revision) =>
      mounted &&
      revision == _revision &&
      widget.lifetime.canInteract &&
      _matches.any((item) =>
          item.messageIndex == match.messageIndex &&
          item.pattern.pattern == match.pattern.pattern) &&
      match.isCurrent(widget.lifetime.viewModel.messages);

  void _jump(ChatMessageSearchMatch match, int revision) {
    if (!_isActive(match, revision)) return;
    Navigator.pop(
        context,
        ChatSearchSelection(
          query: _query.text,
          filter: _filter,
          newestFirst: _newestFirst,
          match: match,
        ));
  }

  Future<void> _copy(ChatMessageSearchMatch match, int revision) async {
    if (!_isActive(match, revision)) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final strings = S.maybeOf(context);
    try {
      await Clipboard.setData(ClipboardData(text: match.excerpt));
      if (!_isActive(match, revision)) return;
      messenger?.showSnackBar(SnackBar(
        content: Text(strings?.Chat_search_excerpt_copied ?? 'Excerpt copied'),
      ));
    } catch (_) {
      if (!_isActive(match, revision)) return;
      messenger?.showSnackBar(SnackBar(
        content: Text(
            strings?.Chat_search_copy_failed ?? 'Could not copy this excerpt.'),
      ));
    }
  }

  @override
  void dispose() {
    widget.lifetime.removeListener(_onConversationChanged);
    _matches = const [];
    _query.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _read(ChatMessageSearchMatch match, int revision) {
    if (!_isActive(match, revision) || _reading != null) return;
    _focus.unfocus();
    setState(() {
      _reading = match;
      _revision++;
    });
  }

  void _back(int revision) {
    if (!mounted || !widget.lifetime.canInteract || _revision != revision) {
      return;
    }
    setState(() {
      _reading = null;
      _revision++;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.lifetime.available) return const SizedBox.shrink();
    final strings = S.maybeOf(context);
    final scheme = Theme.of(context).colorScheme;
    final hasQuery = _query.text.trim().isNotEmpty;
    final revision = _revision;
    final reading = _reading;
    final controls = Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  strings?.Chat_find_in_chat ?? 'Find in chat',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                key: const Key('chat-search-close'),
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: widget.lifetime.close,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            key: const Key('chat-search-field'),
            controller: _query,
            focusNode: _focus,
            autofocus: widget.initialMatch == null,
            onChanged: (_) => _refresh(reset: true),
            onSubmitted: (text) {
              if (!mounted || text != _query.text || _matches.isEmpty) {
                return;
              }
              if (_reading == null) _jump(_matches.first, _revision);
            },
            decoration: InputDecoration(
              labelText: strings?.Chat_search_loaded_messages ??
                  'Search loaded messages',
              filled: true,
              fillColor: scheme.surfaceContainerLow,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _query.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: strings?.Chat_search_clear ?? 'Clear search',
                      onPressed: () {
                        if (!mounted ||
                            !widget.lifetime.canInteract ||
                            _reading != null) {
                          return;
                        }
                        _query.clear();
                        _refresh(reset: true);
                        _focus.requestFocus();
                      },
                      icon: const Icon(Icons.clear),
                    ),
            ),
            textInputAction: TextInputAction.search,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final filter in ChatMessageSearchFilter.values)
                ChoiceChip(
                  key: ValueKey('chat-search-filter-${filter.name}'),
                  showCheckmark: false,
                  selected: _filter == filter,
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  visualDensity: VisualDensity.standard,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                  labelPadding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  onSelected: (_) => _selectFilter(filter),
                  label: Text(switch (filter) {
                    ChatMessageSearchFilter.all =>
                      strings?.Chat_search_all ?? 'All',
                    ChatMessageSearchFilter.questions =>
                      strings?.Chat_search_questions ?? 'Questions',
                    ChatMessageSearchFilter.answers =>
                      strings?.Chat_search_answers ?? 'Answers',
                  }),
                ),
            ],
          ),
          if (hasQuery)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                Semantics(
                  liveRegion: true,
                  child: Text(
                    strings?.Chat_search_match_count(_matches.length) ??
                        '${_matches.length} matching messages',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                ),
                if (_matches.length > 1)
                  TextButton.icon(
                    key: const Key('chat-search-sort'),
                    style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        minimumSize: const Size(48, 48)),
                    onPressed: () {
                      if (!mounted ||
                          revision != _revision ||
                          !widget.lifetime.canInteract) {
                        return;
                      }
                      _newestFirst = !_newestFirst;
                      _refresh(reset: true);
                    },
                    icon: Icon(
                        _newestFirst
                            ? Icons.arrow_upward_rounded
                            : Icons.arrow_downward_rounded,
                        size: 16),
                    label: Text(_newestFirst
                        ? strings?.Chat_search_recent_first ?? 'Newest first'
                        : strings?.Chat_search_earliest_first ??
                            'Oldest first'),
                  ),
              ],
            ),
        ],
      ),
    );

    Widget result(BuildContext context, int index) {
      if (!widget.lifetime.available || index >= _matches.length) {
        return const SizedBox.shrink();
      }
      final item = _matches[index];
      final initial = widget.initialMatch;
      final current = initial != null &&
          initial.messageIndex == item.messageIndex &&
          initial.pattern.pattern == item.pattern.pattern &&
          initial.isCurrent(widget.lifetime.viewModel.messages);
      final match = current ? initial : item;
      return _SearchResult(
        key: ValueKey('chat-search-result-${match.messageIndex}'),
        match: match,
        turn: _turns[match.messageIndex],
        current: current,
        onJump: () => _jump(match, revision),
        onCopy: () => _copy(match, revision),
        onContext: () => _read(match, revision),
      );
    }

    // Keep the query reachable while scrolling through distant results. On a
    // short keyboard viewport, the header can scroll independently as well.
    final results = LayoutBuilder(builder: (context, constraints) {
      return Column(children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: constraints.maxHeight * .65),
          child: SingleChildScrollView(
            primary: false,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: controls,
          ),
        ),
        Expanded(
          child: _matches.isEmpty
              ? SingleChildScrollView(
                  primary: false,
                  padding:
                      const EdgeInsets.symmetric(vertical: 28, horizontal: 24),
                  child: Column(
                    children: [
                      Icon(
                          hasQuery
                              ? Icons.search_off_rounded
                              : Icons.manage_search_rounded,
                          color: scheme.onSurfaceVariant,
                          size: 32),
                      const SizedBox(height: 12),
                      Text(
                        hasQuery
                            ? strings?.Chat_search_no_matches ??
                                'No matching messages.'
                            : strings?.Chat_search_empty ??
                                'Enter text to search this conversation.',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                )
              : KeyedSubtree(
                  key: const Key('chat-search-results'),
                  child: ChatMessageViewport(
                    key:
                        ValueKey((_query.text, _filter, _newestFirst, _anchor)),
                    controller: _scroll,
                    index: _anchor,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    itemCount: _matches.length,
                    itemBuilder: result,
                  ),
                ),
        ),
      ]);
    });

    return PopScope<ChatSearchSelection>(
      canPop: reading == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && reading != null) _back(revision);
      },
      child: SafeArea(
        top: false,
        child: Padding(
          padding:
              EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * .88,
            child: Stack(fit: StackFit.expand, children: [
              Offstage(
                  offstage: reading != null,
                  child: ExcludeFocus(
                    excluding: reading != null,
                    child: results,
                  )),
              if (reading != null)
                ChatSearchContext(
                  key: ObjectKey(reading),
                  messages: widget.lifetime.viewModel.messages,
                  match: reading,
                  onBack: () => _back(revision),
                  onJump: (match) => _jump(match, revision),
                  onCopy: (match) => _copy(match, revision),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _SearchResult extends StatelessWidget {
  const _SearchResult({
    super.key,
    required this.match,
    required this.onJump,
    required this.onCopy,
    required this.turn,
    required this.current,
    required this.onContext,
  });

  final ChatMessageSearchMatch match;
  final VoidCallback onJump;
  final VoidCallback onCopy;
  final int turn;
  final bool current;
  final VoidCallback onContext;

  @override
  Widget build(BuildContext context) {
    final strings = S.maybeOf(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isUser = match.role == 'user';
    final roleColor = isUser ? colors.onSurfaceVariant : colors.primary;
    final jump = strings?.Chat_search_jump ?? 'Go to message';
    return Card.outlined(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      color: current ? colors.primary.withValues(alpha: .055) : colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
            color: current ? colors.primary : colors.outlineVariant,
            width: current ? 1.5 : 1),
      ),
      child: Semantics(
        button: true,
        selected: current,
        hint: jump,
        child: InkWell(
          key: ValueKey('chat-search-jump-${match.messageIndex}'),
          onTap: onJump,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 12, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      isUser
                          ? Icons.person_outline_rounded
                          : Icons.auto_awesome_outlined,
                      size: 18,
                      color: roleColor,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Wrap(
                        spacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            isUser
                                ? strings?.Chat_search_you ?? 'You'
                                : strings?.Chat_search_assistant ?? 'Assistant',
                            style: theme.textTheme.labelLarge
                                ?.copyWith(color: roleColor),
                          ),
                          if (turn > 0)
                            Text(
                                strings?.Chat_search_turn_number(turn) ??
                                    'Turn $turn',
                                style: theme.textTheme.labelMedium
                                    ?.copyWith(color: colors.onSurfaceVariant)),
                        ],
                      ),
                    ),
                    IconButton(
                      key: ValueKey('chat-search-copy-${match.messageIndex}'),
                      tooltip:
                          strings?.Chat_search_copy_excerpt ?? 'Copy excerpt',
                      onPressed: onCopy,
                      icon: const Icon(Icons.copy_rounded, size: 19),
                    ),
                    Tooltip(
                      message: jump,
                      excludeFromSemantics: true,
                      child: Icon(Icons.chevron_right_rounded,
                          color: colors.onSurfaceVariant),
                    ),
                  ],
                ),
                Text.rich(
                  _highlightedExcerpt(colors, MediaQuery.textScalerOf(context)),
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                ),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    TextButton.icon(
                      key:
                          ValueKey('chat-search-context-${match.messageIndex}'),
                      style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          minimumSize: const Size(48, 48)),
                      onPressed: onContext,
                      icon: const Icon(Icons.subject_rounded, size: 18),
                      label: Text(
                          strings?.Chat_search_view_context ?? 'View context'),
                    ),
                    if (current || match.occurrenceCount > 1)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          current
                              ? strings?.Chat_search_current ?? 'Current result'
                              : strings?.Chat_search_hit_count(
                                      match.occurrenceCount) ??
                                  '${match.occurrenceCount} matches',
                          style: theme.textTheme.labelMedium?.copyWith(
                              color: current
                                  ? colors.primary
                                  : colors.onSurfaceVariant),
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

  TextSpan _highlightedExcerpt(ColorScheme colors, TextScaler scaler) {
    final highlight = TextStyle(
      backgroundColor: colors.primaryContainer,
      color: colors.onPrimaryContainer,
      fontWeight: FontWeight.w700,
    );
    final text = match.excerpt;
    // Keep the active hit near the start of a short preview, including at
    // large text sizes. Copy continues to use the full, unmodified excerpt.
    final lead = scaler.scale(14) > 20 ? 12 : 32;
    final start = match.excerptMatchStart > lead + 12
        ? match.excerptMatchStart - lead
        : 0;
    var offset = CharacterRange.at(text, start).stringBeforeLength;
    // Avoid starting halfway through an English word when reducing context.
    if (offset > 0 && RegExp(r'\w').hasMatch(text[offset])) {
      final boundary = text.indexOf(RegExp(r'\s'), offset);
      if (boundary > offset && boundary < match.excerptMatchStart - 1) {
        offset = boundary + 1;
      }
    }
    final spans = <TextSpan>[if (offset > 0) const TextSpan(text: '…')];
    String compact(int start, int end) =>
        text.substring(start, end).replaceAll(RegExp(r'\s+'), ' ');
    for (final range in match.highlights) {
      if (range.start < offset) continue;
      if (offset < range.start) {
        spans.add(TextSpan(text: compact(offset, range.start)));
      }
      spans.add(TextSpan(text: range.textInside(text), style: highlight));
      offset = range.end;
    }
    if (offset < text.length) {
      spans.add(TextSpan(text: compact(offset, text.length)));
    }
    return TextSpan(children: spans);
  }
}
