import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../model/chat_quote.dart';
import '../viewModels/chat_view_model.dart';
import 'ai_markdown_message.dart';
import 'chat_clear_draft_button.dart';
import 'chat_composer_more_menu.dart';
import 'chat_layout.dart';
import 'chat_reading_style.dart';

final _expandedComposers = Expando<_ExpandedComposerLifetime>();

/// Edits the current in-memory draft directly, without sending or copying it.
///
/// The caller manages the inline editor's focus and voice-input availability.
Future<void> showExpandedChatComposer(
  BuildContext context,
  ChatViewModel viewModel,
) async {
  final existing = _expandedComposers[viewModel];
  if (existing != null) {
    await existing.closed.future;
    return;
  }
  if (!context.mounted ||
      viewModel.isDisposed ||
      !viewModel.isLoggedIn ||
      ModalRoute.of(context)?.isCurrent != true) {
    return;
  }

  final navigator = Navigator.of(context, rootNavigator: true);
  final lifetime = _ExpandedComposerLifetime(
    context,
    viewModel,
    navigator,
    viewModel.composerTextController,
  );
  // Reserve synchronously so direct, rapid calls cannot create two editors.
  _expandedComposers[viewModel] = lifetime;
  final route = DialogRoute<void>(
    context: context,
    builder: (_) => _ExpandedComposer(lifetime: lifetime),
  );
  lifetime.start(route);
  try {
    await navigator.push(route);
    lifetime.retire();
    // Keep duplicate-open ownership until the route has unmounted its editor.
    await route.completed;
  } finally {
    lifetime.dispose();
    if (identical(_expandedComposers[viewModel], lifetime)) {
      _expandedComposers[viewModel] = null;
    }
    lifetime.closed.complete();
  }
}

class _ExpandedComposerLifetime extends ChangeNotifier {
  _ExpandedComposerLifetime(
    this.ownerContext,
    this.viewModel,
    this.navigator,
    this.controller,
  )   : _session = viewModel.chatSessionKey,
        _chatId = viewModel.selectedChat?.id,
        _selection = viewModel.chatSelectionRevision,
        _ownerRoute = ModalRoute.of(ownerContext);

  final BuildContext ownerContext;
  final ChatViewModel viewModel;
  final NavigatorState navigator;
  final TextEditingController controller;
  final Object _session;
  final String? _chatId;
  final int _selection;
  final ModalRoute<dynamic>? _ownerRoute;
  final closed = Completer<void>();
  late final DialogRoute<void> route;
  bool _active = true;
  bool _closing = false;
  bool _observing = false;

  bool get available =>
      _active &&
      !_closing &&
      ownerContext.mounted &&
      _ownerRoute?.isActive == true &&
      !viewModel.isDisposed &&
      viewModel.isLoggedIn &&
      viewModel.chatSessionKey == _session &&
      viewModel.selectedChat?.id == _chatId &&
      viewModel.chatSelectionRevision == _selection;

  void start(DialogRoute<void> value) {
    route = value;
    _observing = true;
    viewModel.addListener(_checkCurrent);
    viewModel.disposalListenable.addListener(_checkCurrent);
    // Selection may restore another draft before the general VM notification.
    controller.addListener(_checkCurrent);
    _checkOwnerAfterFrame();
  }

  void _stopObserving() {
    if (!_observing) return;
    _observing = false;
    viewModel.removeListener(_checkCurrent);
    viewModel.disposalListenable.removeListener(_checkCurrent);
    controller.removeListener(_checkCurrent);
  }

  void _checkCurrent() {
    if (!available) close();
  }

  void _checkOwnerAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_active || _closing) return;
      if (!available) {
        close();
      } else {
        // Observe existing frames without creating idle animation or timers.
        _checkOwnerAfterFrame();
      }
    });
  }

  void retire() {
    if (!_active || _closing) return;
    _closing = true;
    _stopObserving();
    notifyListeners();
  }

  void close() {
    if (!_active || _closing) return;
    retire();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (navigator.mounted && route.isActive) navigator.removeRoute(route);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void done() {
    if (!available) {
      close();
      return;
    }
    if (!route.isCurrent) return;
    retire();
    navigator.pop();
  }

  @override
  void dispose() {
    _active = false;
    _stopObserving();
    super.dispose();
  }
}

class _ExpandedComposer extends StatefulWidget {
  const _ExpandedComposer({required this.lifetime});

  final _ExpandedComposerLifetime lifetime;

  @override
  State<_ExpandedComposer> createState() => _ExpandedComposerState();
}

class _ExpandedComposerState extends State<_ExpandedComposer> {
  final _focus = FocusNode();
  bool _refreshPending = false;
  bool _previewing = false;
  String _countedText = '';
  int _count = 0;

  bool get _active =>
      mounted && widget.lifetime.available && widget.lifetime.route.isCurrent;

  bool get _canPreview {
    final value = widget.lifetime.controller.value;
    return (!value.composing.isValid || value.composing.isCollapsed) &&
        value.text.trim().isNotEmpty;
  }

  void _setPreview(bool preview) {
    if (!_active || _previewing == preview || (preview && !_canPreview)) return;
    if (preview) _focus.unfocus();
    setState(() => _previewing = preview);
    if (!preview) {
      // The editor accepts focus again after its offstage frame ends.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_active && !_previewing) _focus.requestFocus();
      });
    }
  }

  @override
  void initState() {
    super.initState();
    widget.lifetime.addListener(_onScopeChanged);
  }

  void _onScopeChanged() {
    if (!widget.lifetime.available) _focus.unfocus();
    if (_refreshPending) return;
    _refreshPending = true;
    // Session changes may originate in the owner's build or disposal.
    scheduleMicrotask(() {
      _refreshPending = false;
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    widget.lifetime.removeListener(_onScopeChanged);
    _focus.dispose();
    // The VM owns the shared text controller, including after this route closes.
    super.dispose();
  }

  Widget _draftBody(BuildContext context) {
    final lifetime = widget.lifetime;
    final hint = S.maybeOf(context)?.Chat_composer_hint ??
        'Ask about composites engineering…';
    final colors = Theme.of(context).colorScheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        // Leave the raw editor mounted so its scroll offset and the shared
        // controller's selection survive a round trip through the preview.
        Offstage(
          offstage: _previewing,
          child: TextField(
            key: const Key('chat-expanded-composer'),
            style: ChatReadingStyle.body(context),
            controller: lifetime.controller,
            focusNode: _focus,
            autofocus: true,
            readOnly: _previewing,
            canRequestFocus: !_previewing,
            selectAllOnFocus: false,
            expands: true,
            minLines: null,
            maxLines: null,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            onTapOutside: (_) {
              if (_active) _focus.unfocus();
            },
            inputFormatters: [
              TextInputFormatter.withFunction(
                (oldValue, newValue) =>
                    _active && !_previewing ? newValue : oldValue,
              ),
            ],
            textAlignVertical: TextAlignVertical.top,
            decoration: InputDecoration(
              hintText: hint,
              hintMaxLines: 3,
              filled: true,
              fillColor: colors.surfaceContainerLow,
              contentPadding: const EdgeInsets.all(16),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        if (_previewing)
          SingleChildScrollView(
            key: const Key('chat-expanded-draft-preview'),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: lifetime.controller.text.trim().isEmpty
                ? Text(hint, style: ChatReadingStyle.body(context))
                : _preview(context, lifetime.controller.text),
          ),
      ],
    );
  }

  Widget _preview(BuildContext context, String text) {
    final end = chatDraftQuoteLength(text);
    if (end == 0) return AiMarkdownMessage(markdown: text);
    final colors = Theme.of(context).colorScheme;
    final reply = text.substring(end);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.format_quote_rounded,
                        size: 20, color: colors.primary),
                    const SizedBox(width: 6),
                    Expanded(
                        child: Text(
                      S.maybeOf(context)?.Chat_quote_header ?? 'Quoted message',
                      style: Theme.of(context)
                          .textTheme
                          .labelLarge
                          ?.copyWith(color: colors.primary),
                    )),
                  ],
                ),
                const SizedBox(height: 8),
                AiMarkdownMessage(
                    markdown: chatQuoteBody(text.substring(0, end))),
              ],
            ),
          ),
        ),
        if (reply.trim().isNotEmpty) ...[
          const SizedBox(height: 16),
          AiMarkdownMessage(markdown: reply),
        ],
      ],
    );
  }

  Widget _toolbar(
    BuildContext context,
    VoidCallback? onClear,
    Widget? removeQuote,
  ) {
    final strings = S.maybeOf(context);
    final text = widget.lifetime.controller.text;
    // Caret moves and unrelated chat updates should not rescan a long draft.
    if (_countedText != text) {
      _countedText = text;
      _count = text.characters.length;
    }
    final preview = !_previewing;
    final label = preview
        ? strings?.Chat_preview_draft ?? 'Preview draft'
        : strings?.Chat_edit_draft ?? 'Edit draft';
    return Row(
      children: [
        Expanded(
          child: Text(
            strings?.Chat_draft_length(_count) ?? '$_count characters',
            key: const Key('chat-expanded-composer-count'),
            style: ChatReadingStyle.metadata(context),
          ),
        ),
        if (removeQuote != null) removeQuote,
        ChatComposerMoreMenu(onClear: onClear),
        IconButton.filledTonal(
          key: Key(preview
              ? 'chat-expanded-composer-preview'
              : 'chat-expanded-composer-edit'),
          tooltip: label,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed:
              preview && !_canPreview ? null : () => _setPreview(preview),
          icon: Icon(preview ? Icons.visibility_outlined : Icons.edit_outlined),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final lifetime = widget.lifetime;
    if (!lifetime.available) return const SizedBox.shrink();
    final strings = S.maybeOf(context);
    return Dialog.fullscreen(
      key: const Key('chat-expanded-composer-dialog'),
      child: ScaffoldMessenger(
        child: ChatClearDraftButton(
          viewModel: lifetime.viewModel,
          isAvailable: () => _active,
          onDraftChanged: () {
            if (!_active) return;
            if (_previewing) {
              _setPreview(false);
            } else {
              _focus.requestFocus();
            }
          },
          composerBuilder: (context, onClear, removeQuote, undoNotice) {
            if (!lifetime.available) return const SizedBox.shrink();
            return Scaffold(
              appBar: AppBar(
                automaticallyImplyLeading: false,
                centerTitle: false,
                toolbarHeight: 64,
                titleSpacing: 12,
                actionsPadding: EdgeInsets.zero,
                title: Text(
                  _previewing
                      ? strings?.Chat_preview_draft ?? 'Preview draft'
                      : strings?.Chat_expanded_composer ?? 'Edit question',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        letterSpacing: 0,
                        height: 1.35,
                      ),
                  softWrap: true,
                  maxLines: 2,
                ),
                actions: [
                  TextButton(
                    key: const Key('chat-expanded-composer-done'),
                    onPressed: lifetime.done,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                    child: Text(strings?.Chat_composer_done ?? 'Done'),
                  ),
                ],
              ),
              body: SafeArea(
                top: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                        maxWidth: ChatLayout.maximumContentWidth),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (undoNotice != null) ...[
                            undoNotice,
                            const SizedBox(height: 12),
                          ],
                          Expanded(child: _draftBody(context)),
                          const SizedBox(height: 8),
                          _toolbar(context, onClear, removeQuote),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
