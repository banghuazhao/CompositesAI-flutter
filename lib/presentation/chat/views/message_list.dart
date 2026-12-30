import 'dart:typed_data';

import 'package:domain/domain.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../model/chat_citation.dart';
import '../model/chat_message_search.dart';
import '../model/chat_quote.dart';
import '../model/chat_quote_source.dart';
import '../model/chat_response_issue.dart';
import '../viewModels/chat_view_model.dart';
import 'ai_markdown_message.dart';
import 'chat_answer_actions.dart';
import 'chat_answer_audit_sheet.dart';
import 'chat_answer_collapse_state.dart';
import 'chat_answer_reader.dart';
import 'chat_copy_exchange_button.dart';
import 'chat_edit_message.dart';
import 'chat_follow_up_questions.dart';
import 'chat_layup_previews.dart';
import 'chat_layout.dart';
import 'chat_latest_button.dart';
import 'chat_message_viewport.dart';
import 'chat_message_timestamp.dart';
import 'chat_progress_indicator.dart';
import 'chat_quota_notice.dart';
import 'chat_quoted_text.dart';
import 'chat_reading_position.dart';
import 'chat_reading_style.dart';
import 'chat_response_recovery.dart';
import 'chat_response_versions.dart';
import 'chat_search_highlight.dart';
import 'chat_stream_preview.dart';
import 'chat_swipe_reply.dart';
import 'chat_turn_navigation.dart';
import 'chat_turn_sheet.dart';
import 'chat_use_as_draft_button.dart';
import 'response_feedback_sheet.dart';

class MessageList extends StatefulWidget {
  final double bottomContentPadding;
  final ChatReadingHistory? readingHistory;
  final ChatMessageSearchMatch? searchTarget;
  final int restoreReadingRevision;
  final ChatTurnNavigation? turnTarget;
  final ValueChanged<ChatTurnNavigation>? onViewSource;
  final VoidCallback? onBeforeReuse;
  final VoidCallback? onDraftApplied;

  const MessageList({
    super.key,
    required this.bottomContentPadding,
    this.readingHistory,
    this.searchTarget,
    this.restoreReadingRevision = 0,
    this.turnTarget,
    this.onViewSource,
    this.onBeforeReuse,
    this.onDraftApplied,
  });

  @override
  _MessageListState createState() => _MessageListState();
}

class _AssistantHeading extends StatelessWidget {
  const _AssistantHeading();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      header: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.primary,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child:
                  Icon(Icons.layers_rounded, color: colors.onPrimary, size: 18),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              'CompositesAI',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -.15,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageActionsMenu extends StatefulWidget {
  const _MessageActionsMenu({
    super.key,
    required this.messageId,
    required this.enabled,
    required this.isCurrent,
    required this.items,
  });

  final String messageId;
  final bool enabled;
  final bool Function() isCurrent;
  final List<Widget> Function(MenuController) items;

  @override
  State<_MessageActionsMenu> createState() => _MessageActionsMenuState();
}

class _MessageActionsMenuState extends State<_MessageActionsMenu> {
  final _controller = MenuController();

  @override
  Widget build(BuildContext context) {
    final strings = S.maybeOf(context);
    final width =
        (MediaQuery.sizeOf(context).width - 40).clamp(160.0, 360.0).toDouble();
    return MenuAnchor(
      crossAxisUnconstrained: false,
      controller: _controller,
      consumeOutsideTap: true,
      style: MenuStyle(
        maximumSize: WidgetStatePropertyAll(Size(width, double.infinity)),
      ),
      menuChildren: widget.items(_controller),
      builder: (context, controller, _) => IconButton(
        tooltip: strings?.Chat_more_actions ?? 'More actions',
        key: ValueKey('chat-message-more-${widget.messageId}'),
        onPressed: widget.enabled
            ? () {
                if (!mounted || !widget.isCurrent()) return;
                controller.isOpen ? controller.close() : controller.open();
              }
            : null,
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        icon: const Icon(Icons.more_horiz_rounded, size: 21),
      ),
    );
  }
}

class _MessageListState extends State<MessageList> {
  final _answerCollapse = ChatAnswerCollapseState();
  final _rows = ChatReadingRows();
  ({Object owner, String id, List<Message> messages})? _displayed;
  ChatReadingPosition? _beforeSearch;
  ChatMessageSearchMatch? _pendingReveal;
  ({Object scope, int index, Message message, Key key})? _origin;
  ChatViewModel? _observedModel;
  bool _rebuildScheduled = false;
  int _answerControlRevision = 0;

  @override
  void didUpdateWidget(covariant MessageList oldWidget) {
    super.didUpdateWidget(oldWidget);
    final model = _observedModel;
    if (model != null && oldWidget.searchTarget != widget.searchTarget) {
      if (oldWidget.searchTarget == null) {
        _beforeSearch = _rows.capture(_answerScope(model), model.messages);
      } else if (widget.searchTarget == null) {
        final saved = _beforeSearch;
        _pendingReveal = null;
        _beforeSearch = null;
        if (widget.turnTarget == null &&
            widget.restoreReadingRevision != oldWidget.restoreReadingRevision &&
            saved != null &&
            _canRestore(model, saved) &&
            oldWidget.searchTarget!.isCurrent(model.messages)) {
          _restorePosition(model, saved);
          return;
        }
      }
    }
    if (oldWidget.searchTarget != widget.searchTarget ||
        oldWidget.turnTarget != widget.turnTarget) {
      _revealMatch();
    }
  }

  bool _canRestore(ChatViewModel model, ChatReadingPosition saved) =>
      identical(_observedModel, model) &&
      !model.isDisposed &&
      model.isLoggedIn &&
      !model.isLoadingMessages &&
      !model.isChangingBranch &&
      saved.isCurrent(_answerScope(model), model.messages);

  void _restorePosition(ChatViewModel model, ChatReadingPosition saved) {
    final key = UniqueKey();
    _origin = (
      scope: _answerScope(model),
      index: saved.index,
      message: saved.message,
      key: key
    );
    _rows.restore(saved, model.scrollController,
        isCurrent: () =>
            mounted && _origin?.key == key && _canRestore(model, saved));
  }

  // Selection changes before the drawer's previous list is unmounted. Read
  // the last rendered path here, even if the incoming request is still loading.
  void _rememberOnSwitch(ChatViewModel model) {
    final history = widget.readingHistory;
    final previous = _displayed;
    if (history == null || previous == null) return;
    if (model.isDisposed ||
        !model.isLoggedIn ||
        previous.owner != (model, model.chatSessionKey)) {
      history.clear();
      _displayed = null;
      return;
    }
    if (previous.id != model.selectedChat?.id) {
      _displayed = null;
      final position = model.scrollController.positions.singleOrNull;
      // Readers at the end should continue following the latest message.
      if (position == null ||
          !position.hasContentDimensions ||
          position.extentAfter <= .5) {
        return;
      }
      final saved = _rows.capture(previous.owner, previous.messages);
      if (saved != null) {
        history.remember(previous.id, saved, previous.messages);
      }
    } else if (model.isChangingBranch ||
        model.isSendingMessage ||
        model.isLoadingMessages) {
      _displayed = null;
    }
  }

  void _resumeHistory(ChatViewModel model) {
    final history = widget.readingHistory;
    final id = model.selectedChat?.id;
    if (history == null ||
        !model.isLoggedIn ||
        model.isLoadingMessages ||
        id == null ||
        id.isEmpty) {
      return;
    }
    final owner = (model, model.chatSessionKey);
    history.bind(owner);
    final saved = history.take(id, _answerScope(model), model.messages);
    if (model.isChangingBranch || model.isSendingMessage) return;
    _displayed = (owner: owner, id: id, messages: model.messages);
    if (saved == null ||
        widget.searchTarget != null ||
        widget.turnTarget != null ||
        _origin != null) {
      return;
    }
    // The load requested a one-time jump to the end. Only replace it when
    // this exact path and line still exist in the reloaded conversation.
    model.cancelPendingScroll();
    _restorePosition(model, saved);
  }

  void _revealMatch() {
    final match = widget.searchTarget;
    _pendingReveal = match;
    final model = _observedModel;
    if (model == null) return;
    final turn = widget.turnTarget;
    // Closing navigation removes the highlight but retains the reading position.
    final index = turn != null && turn.isCurrent(model)
        ? turn.index
        : match != null && match.isCurrent(model.messages)
            ? match.messageIndex
            : null;
    if (index == null) return;
    final message = model.messages[index];
    if (_answerCollapse.isCollapsed(message)) _answerCollapse.toggle(message);
    _origin = (
      scope: _answerScope(model),
      index: index,
      message: message,
      key: UniqueKey()
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final model = context.read<ChatViewModel>();
    if (!identical(model, _observedModel)) {
      _stopObserving();
      _observedModel = model;
      _answerControlRevision++;
      if (!model.isDisposed) {
        model.addListener(_onConversationChanged);
        model.disposalListenable.addListener(_onConversationChanged);
      }
      _answerCollapse.clear();
      _revealMatch();
    }
    _synchronizeAnswers(model);
  }

  Object _answerScope(ChatViewModel model) => (
        model,
        model.chatSessionKey,
        model.selectedChat?.id,
        model.chatSelectionRevision,
      );

  void _synchronizeAnswers(ChatViewModel model) {
    final saved = _beforeSearch;
    if (saved != null && !_canRestore(model, saved)) _beforeSearch = null;
    final origin = _origin;
    if (origin != null &&
        (origin.scope != _answerScope(model) ||
            origin.index >= model.messages.length ||
            !identical(model.messages[origin.index], origin.message))) {
      _origin = null;
    }
    _answerCollapse.synchronize(
      scope: _answerScope(model),
      available:
          !model.isDisposed && model.isLoggedIn && !model.isLoadingMessages,
      messages: model.messages,
      streamingMessage: model.isSendingMessage && model.messages.isNotEmpty
          ? model.messages.last
          : null,
    );
  }

  void _onConversationChanged() {
    final model = _observedModel;
    if (model == null || !mounted) return;
    _rememberOnSwitch(model);
    _answerControlRevision++;
    _synchronizeAnswers(model);
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      if (_rebuildScheduled) return;
      _rebuildScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _rebuildScheduled = false;
        if (mounted) setState(() {});
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    } else {
      setState(() {});
    }
  }

  void _stopObserving() {
    _beforeSearch = null;
    _displayed = null;
    _observedModel?.removeListener(_onConversationChanged);
    _observedModel?.disposalListenable.removeListener(_onConversationChanged);
    _observedModel = null;
  }

  @override
  void dispose() {
    _stopObserving();
    _answerCollapse.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chatViewModel = context.watch<ChatViewModel>();
    _synchronizeAnswers(chatViewModel);
    if (chatViewModel.isDisposed) return const SizedBox.shrink();
    _resumeHistory(chatViewModel);
    final messages = chatViewModel.messages;
    final citations = ChatCitationResolver(messages);
    final horizontalPadding =
        ChatLayout.horizontalPaddingFor(MediaQuery.sizeOf(context).width);

    final padding = EdgeInsets.fromLTRB(
        horizontalPadding, 16, horizontalPadding, widget.bottomContentPadding);
    final primary = Theme.of(context).colorScheme.primary;
    final awaitingReply = chatViewModel.isSendingMessage &&
        !chatViewModel.isFinalizingResponse &&
        messages.lastOrNull?.role == 'user';
    final rowCount = messages.length + (awaitingReply ? 1 : 0);

    Widget buildRow(BuildContext context, int index) {
      final message = messages.elementAtOrNull(index);
      final live = index == rowCount - 1 &&
          chatViewModel.isSendingMessage &&
          !chatViewModel.isFinalizingResponse &&
          message?.role != 'user';
      if (message == null && !live) return const SizedBox.shrink();
      final turnActive = widget.turnTarget?.index == index &&
          widget.turnTarget!.isCurrent(chatViewModel);
      final active = widget.searchTarget?.messageIndex == index &&
          widget.searchTarget!.isCurrent(messages);
      final quote =
          message == null ? null : _quoteMessage(chatViewModel, message, index);
      final Widget child;
      if (live) {
        child = ListenableBuilder(
          listenable: chatViewModel.responseUpdates,
          builder: (_, __) {
            final running =
                !chatViewModel.isStoppingResponse && message?.isDone != true;
            return ChatStreamPreview(
              source: running ? message?.content ?? '' : '',
              builder: (markdown) {
                if (message == null) return _waitingReply(chatViewModel);
                return buildAssistantMessage(
                    chatViewModel, message, index, citations,
                    preview: running ? markdown : null);
              },
            );
          },
        );
      } else if (message!.role == 'user') {
        child = buildUserMessage(chatViewModel, message, index, onQuote: quote);
      } else {
        child = buildAssistantMessage(chatViewModel, message, index, citations);
      }
      return ChatReadingRow(
        rows: _rows,
        index: index,
        message: message,
        key: live
            ? ValueKey((
                chatViewModel.chatSessionKey,
                index > 0 ? messages.elementAtOrNull(index - 1) : message
              ))
            : ValueKey(message!.id),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (active || turnActive)
              Positioned(
                key: ValueKey(turnActive
                    ? 'chat-turn-highlight-$index'
                    : 'chat-search-highlight-$index'),
                top: -5,
                bottom: -5,
                left: -9,
                right: -9,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: primary.withValues(alpha: .065),
                    border: Border.all(color: primary.withValues(alpha: .48)),
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
              ),
            ChatSwipeReply(
              canStart: () => chatViewModel.canQuoteReply,
              onReply: quote,
              child: child,
            ),
          ],
        ),
      );
    }

    final origin = _origin;
    if (origin != null && origin.index > 0) {
      return ChatMessageViewport(
        key: origin.key,
        controller: chatViewModel.scrollController,
        index: origin.index,
        padding: padding,
        itemCount: rowCount,
        itemBuilder: buildRow,
      );
    }
    return ListView.separated(
      key: origin?.key,
      controller: chatViewModel.scrollController,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: padding,
      itemCount: rowCount,
      itemBuilder: buildRow,
      separatorBuilder: (_, __) => const SizedBox(height: 16),
    );
  }

  VoidCallback? _quoteMessage(ChatViewModel model, Message message, int index) {
    final content = message.content;
    if (!model.canDraftReply ||
        (message.role != 'user' && message.role != 'assistant') ||
        message.quotaError != null ||
        content.trim().isEmpty) {
      return null;
    }
    final scope = _answerScope(model);
    final revision = _answerControlRevision;
    return () {
      if (!_messageActionCurrent(
              model, message, scope, revision, content, index) ||
          !model.canQuoteReply) {
        return;
      }
      final text = message.role == 'assistant'
          ? ChatCitationParser.normalizeMarkdown(content)
          : splitChatReply(content)?.reply ?? content;
      if (model.quoteAnswer(text)) widget.onDraftApplied?.call();
    };
  }

  VoidCallback? _viewSource(
      ChatViewModel model, Message message, int index, String quote) {
    final onView = widget.onViewSource;
    if (onView == null || model.isLoadingMessages || model.isChangingBranch) {
      return null;
    }
    final source =
        chatQuoteSourceIndex(model.messages, beforeIndex: index, quote: quote);
    if (source == null) return null;
    final target = ChatTurnNavigation.source(model, source, index);
    final scope = _answerScope(model);
    final revision = _answerControlRevision;
    final content = message.content;
    return () {
      if (!_messageActionCurrent(
              model, message, scope, revision, content, index) ||
          !target.isCurrent(model) ||
          chatQuoteSourceIndex(model.messages,
                  beforeIndex: index, quote: quote) !=
              source) {
        return;
      }
      ChatLatestOverlay.preserveReadingPosition(context);
      onView(target);
    };
  }

  Widget _highlight(ChatViewModel model, int index, Widget body) {
    final match = widget.searchTarget;
    if (match == null ||
        match.messageIndex != index ||
        !match.isCurrent(model.messages)) {
      return body;
    }
    return ChatSearchHighlight(
      match: match,
      scrollController: model.scrollController,
      bottomInset: widget.bottomContentPadding,
      claimReveal: () {
        if (!mounted ||
            _pendingReveal != match ||
            widget.searchTarget != match ||
            !match.isCurrent(model.messages)) {
          return false;
        }
        _pendingReveal = null;
        return true;
      },
      child: body,
    );
  }

  Widget buildUserMessage(ChatViewModel viewModel, Message message, int index,
      {VoidCallback? onQuote}) {
    final scheme = Theme.of(context).colorScheme;
    final style =
        ChatReadingStyle.body(context, color: scheme.onPrimaryContainer);
    var (:blocks, :reply) = splitChatQuoteBlocks(message.content);
    // Send trims the trailing blank line from a quote-only draft. Restore
    // its styling only if the entire remainder quotes a known prior message.
    if (reply.startsWith('>')) {
      final candidate = '$reply\n\n';
      if (chatDraftQuoteLength(candidate) == candidate.length) {
        final body = chatQuoteBody(candidate);
        if (chatQuoteSourceIndex(viewModel.messages,
                beforeIndex: index, quote: body) !=
            null) {
          blocks.add(body);
          reply = '';
        }
      }
    }
    final contentWidth =
        ChatLayout.contentWidthFor(MediaQuery.sizeOf(context).width);
    // Keep short questions visually distinct without squeezing large text.
    final inset =
        contentWidth >= 320 && MediaQuery.textScalerOf(context).scale(16) <= 20
            ? 24.0
            : 0.0;
    final maxWidth = (contentWidth - inset).clamp(0.0, 620.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (message.files.isNotEmpty) buildAttachedFiles(viewModel, message),
        if (message.content.isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Container(
              constraints: BoxConstraints(maxWidth: maxWidth),
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: const BorderRadiusDirectional.only(
                  topStart: Radius.circular(ChatReadingStyle.messageRadius),
                  topEnd: Radius.circular(ChatReadingStyle.messageRadius),
                  bottomStart: Radius.circular(ChatReadingStyle.messageRadius),
                  bottomEnd: Radius.circular(5),
                ),
              ),
              child: _highlight(
                  viewModel,
                  index,
                  blocks.isEmpty
                      ? SelectableText(message.content, style: style)
                      : SelectionArea(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 8,
                            children: [
                              for (final (block, quote) in blocks.indexed)
                                ChatQuotedText(
                                  key: ValueKey((
                                    _answerScope(viewModel),
                                    message,
                                    block
                                  )),
                                  text: quote,
                                  style: style,
                                  onViewSource: _viewSource(
                                      viewModel, message, index, quote),
                                  searchHit: widget.searchTarget?.messageId ==
                                      message.id,
                                ),
                              if (reply.isNotEmpty) Text(reply, style: style),
                            ],
                          ),
                        )),
            ),
          ),
        buildMessageActions(viewModel, message, onQuote: onQuote),
        if (identical(viewModel.messages.lastOrNull, message) &&
            !viewModel.isSendingMessage &&
            viewModel.canRegenerate)
          _recovery(viewModel, message, viewModel.responseIssue),
      ],
    );
  }

  Widget buildMessageTimestamp(ChatViewModel viewModel, Message message) {
    return KeyedSubtree(
      // Retire any visible tooltip when its conversation/account is replaced,
      // including histories that reuse message IDs in another conversation.
      key: ValueKey((
        viewModel.chatSessionKey,
        viewModel.selectedChat?.id,
        message.id,
        message.timestamp,
      )),
      child: ChatMessageTimestamp(
        key: ValueKey('chat-message-time-${message.id}'),
        timestamp: message.timestamp,
      ),
    );
  }

  static bool _isImageFile(ChatFile file) {
    final ext = file.name.split('.').last.toLowerCase();
    return {'jpg', 'jpeg', 'png', 'gif', 'webp', 'heic', 'bmp'}.contains(ext);
  }

  Widget buildAttachedFiles(ChatViewModel viewModel, Message message) {
    final images = message.files.where(_isImageFile).toList();
    final files = message.files.where((f) => !_isImageFile(f)).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (images.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              alignment: WrapAlignment.end,
              children: images
                  .map((f) => _buildMessageImageThumb(viewModel, f))
                  .toList(),
            ),
          ),
        if (files.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              alignment: WrapAlignment.end,
              children: files
                  .map(
                    (file) => Chip(
                      avatar: Icon(_attachedFileIcon(file), size: 16),
                      label: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 220),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              file.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (_attachedFileDetail(file).isNotEmpty)
                              Text(
                                _attachedFileDetail(file),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ChatReadingStyle.metadata(context),
                              ),
                          ],
                        ),
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                  .toList(),
            ),
          ),
      ],
    );
  }

  IconData _attachedFileIcon(ChatFile file) {
    if (file.isKnowledgeCollection) return Icons.library_books_outlined;
    if (file.isKnowledgeFile) return Icons.description_outlined;
    return Icons.insert_drive_file_outlined;
  }

  String _attachedFileDetail(ChatFile file) {
    final strings = S.maybeOf(context);
    if (file.isKnowledgeCollection) {
      return strings?.Chat_knowledge_collection ?? 'Knowledge collection';
    }
    if (file.isKnowledgeFile) {
      return strings?.Chat_knowledge_file ?? 'Knowledge file';
    }
    if (file.size > 0) return _formatFileSize(file.size);
    return '';
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(kb >= 100 ? 0 : 1)} KB';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(mb >= 100 ? 0 : 1)} MB';
  }

  Widget _buildMessageImageThumb(ChatViewModel viewModel, ChatFile file) {
    final bytes = viewModel.pendingImageBytes[file.id];
    const size = Size(160, 120);
    final density = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 4.0);
    final hasImage = bytes != null && bytes.isNotEmpty;
    Widget placeholder() => Center(
          child: Icon(
            Icons.image_outlined,
            size: 36,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        );
    return GestureDetector(
      onTap: hasImage ? () => _showFullImage(bytes) : null,
      child: Container(
        width: size.width,
        height: size.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(ChatReadingStyle.codeRadius),
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(ChatReadingStyle.codeRadius),
          child: hasImage
              ? Image(
                  image: ResizeImage(
                    MemoryImage(bytes),
                    width: (size.width * density).ceil(),
                    height: (size.height * density).ceil(),
                    policy: ResizeImagePolicy.fit,
                  ),
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => placeholder(),
                )
              : placeholder(),
        ),
      ),
    );
  }

  Future<void> _showFullImage(Uint8List bytes) async {
    // Match the composer preview budget. Uploads still use the original bytes.
    final preview = ResizeImage(
      MemoryImage(bytes),
      width: 2048,
      height: 2048,
      policy: ResizeImagePolicy.fit,
    );
    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => Dialog(
          backgroundColor: Colors.transparent,
          child: GestureDetector(
            onTap: () => Navigator.pop(dialogContext),
            child: InteractiveViewer(
              child: Image(
                image: preview,
                errorBuilder: (_, __, ___) =>
                    const Icon(Icons.image_not_supported_outlined, size: 48),
              ),
            ),
          ),
        ),
      );
    } finally {
      await preview.evict();
    }
  }

  bool _messageCurrent(
    ChatViewModel model,
    Message message,
    Object scope,
    String content,
    int index,
  ) =>
      mounted &&
      identical(model, _observedModel) &&
      !model.isDisposed &&
      model.isLoggedIn &&
      !model.isLoadingMessages &&
      _answerScope(model) == scope &&
      message.content == content &&
      index >= 0 &&
      index < model.messages.length &&
      identical(model.messages[index], message);

  bool _messageActionCurrent(
    ChatViewModel model,
    Message message,
    Object scope,
    int revision,
    String content,
    int index,
  ) =>
      _messageCurrent(model, message, scope, content, index) &&
      _answerControlRevision == revision &&
      ModalRoute.of(context)?.isCurrent == true;

  Widget _moreMenu(
    ChatViewModel model,
    Message message,
    List<Widget> Function(MenuController controller) items,
  ) {
    final scope = _answerScope(model);
    final revision = _answerControlRevision;
    final content = message.content;
    final index = model.messages.indexWhere((item) => identical(item, message));
    return _MessageActionsMenu(
      key: ValueKey((_answerScope(model), message, message.content)),
      messageId: message.id,
      enabled:
          !model.isDisposed && model.isLoggedIn && !model.isLoadingMessages,
      isCurrent: () => _messageActionCurrent(
          model, message, scope, revision, content, index),
      items: items,
    );
  }

  Widget buildMessageActions(ChatViewModel viewModel, Message message,
      {VoidCallback? onQuote}) {
    final isUnansweredLast = viewModel.messages.isNotEmpty &&
        identical(viewModel.messages.last, message) &&
        viewModel.canRegenerate;
    final canBranch = viewModel.canBranchFrom(message);
    final edit = viewModel.canEditMessage(message)
        ? _editAction(viewModel, message)
        : null;
    final editLabel = S.maybeOf(context)?.Chat_edit_message ?? 'Edit message';
    final variants = viewModel.questionVariants(message);
    final variantIndex = variants.indexOf(message);
    return Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (message.content.isNotEmpty || message.files.isNotEmpty)
          buildMessageTimestamp(viewModel, message),
        if (variants.length > 1 && variantIndex >= 0)
          _variantControl(
            viewModel,
            message,
            viewModel.messages.indexOf(message),
            variants,
            variantIndex,
          ),
        buildCopyIconButton(viewModel, message),
        if (edit != null)
          IconButton(
            key: ValueKey('chat-inline-edit-${message.id}'),
            tooltip: editLabel,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: edit,
            icon: const Icon(Icons.edit_outlined,
                size: ChatReadingStyle.iconSize),
          ),
        if (isUnansweredLast ||
            message.content.trim().isNotEmpty ||
            canBranch ||
            edit != null)
          _moreMenu(
              viewModel,
              message,
              (controller) => [
                    if (isUnansweredLast)
                      buildRegenerateMenuItem(viewModel, message,
                          label: S.maybeOf(context)?.Chat_get_response ??
                              'Get response'),
                    if (onQuote != null)
                      MenuItemButton(
                        key: ValueKey('chat-quote-message-${message.id}'),
                        leadingIcon: const Icon(Icons.format_quote_rounded,
                            size: ChatReadingStyle.iconSize),
                        style: const ButtonStyle(
                            minimumSize: WidgetStatePropertyAll(Size(48, 48))),
                        onPressed: onQuote,
                        child: Text(S.maybeOf(context)?.Chat_quote_message ??
                            'Quote message'),
                      ),
                    if (edit != null)
                      MenuItemButton(
                        key: ValueKey('chat-edit-${message.id}'),
                        leadingIcon: const Icon(Icons.edit_outlined,
                            size: ChatReadingStyle.iconSize),
                        style: const ButtonStyle(
                            minimumSize: WidgetStatePropertyAll(Size(48, 48))),
                        onPressed: edit,
                        child: Text(editLabel),
                      ),
                    if (message.content.trim().isNotEmpty)
                      ChatUseAsDraftButton(
                        key: ValueKey(('reuse', message)),
                        viewModel: viewModel,
                        message: message,
                        menuItem: true,
                        onBeforeUse: widget.onBeforeReuse,
                        onApplied: () {
                          controller.close();
                          widget.onDraftApplied?.call();
                        },
                      ),
                    if (canBranch) _branchMenuItem(viewModel, message),
                  ]),
      ],
    );
  }

  VoidCallback _editAction(ChatViewModel model, Message message) {
    final scope = _answerScope(model);
    final revision = _answerControlRevision;
    final content = message.content;
    final files = List.of(message.files);
    final index = model.messages.indexOf(message);
    return () async {
      if (!_messageActionCurrent(
              model, message, scope, revision, content, index) ||
          !model.canEditMessage(message)) {
        return;
      }
      widget.onBeforeReuse?.call();
      await showChatMessageEditor(
        context,
        model: model,
        message: message,
        isCurrent: () =>
            _messageCurrent(model, message, scope, content, index) &&
            model.canDraftReply &&
            listEquals(message.files, files),
      );
    };
  }

  Widget _branchMenuItem(ChatViewModel model, Message message) {
    final scope = _answerScope(model);
    final revision = _answerControlRevision;
    final content = message.content;
    final index = model.messages.indexWhere((item) => identical(item, message));
    final strings = S.maybeOf(context);
    return MenuItemButton(
      key: ValueKey('chat-branch-${message.id}'),
      onPressed: () async {
        if (!_messageActionCurrent(
                model, message, scope, revision, content, index) ||
            !model.canBranchFrom(message)) {
          return;
        }
        final sourceTitle = model.selectedChat?.title.trim();
        final title = sourceTitle != null && sourceTitle.isNotEmpty
            ? strings?.Chat_branch_title(sourceTitle) ??
                'Branch of $sourceTitle'
            : strings?.Chat_new_chat ?? 'New chat';
        await model.branchFrom(message, title: title);
      },
      style: const ButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size(48, 48)),
      ),
      leadingIcon:
          const Icon(Icons.call_split_rounded, size: ChatReadingStyle.iconSize),
      child: Text(strings?.Chat_branch_from_here ?? 'Branch in new chat'),
    );
  }

  VoidCallback? _responseAction(ChatViewModel model, Message message,
      {bool continuing = false}) {
    bool enabled() =>
        model.canRegenerate &&
        !model.isUploadingFile &&
        !model.isSendingMessage &&
        identical(model.messages.lastOrNull, message) &&
        (!continuing || model.canContinueResponse(message));
    if (!enabled()) return null;
    final scope = _answerScope(model);
    final revision = _answerControlRevision;
    final content = message.content;
    final index = model.messages.length - 1;
    return () {
      if (!_messageActionCurrent(
              model, message, scope, revision, content, index) ||
          !enabled()) {
        return;
      }
      if (continuing) {
        final prompt = S.maybeOf(context)?.Chat_continue_prompt ??
            'Please continue from where the previous answer left off, without repeating it.';
        model.continueResponse(message, prompt);
      } else {
        model.regenerateLastResponse();
      }
    };
  }

  Widget _recovery(
      ChatViewModel model, Message message, ChatResponseIssue? issue) {
    final partial = message.content.trim().isNotEmpty &&
        ChatResponseIssue.fromHistory(message) != null;
    return ChatResponseRecovery(
      key: ValueKey('chat-recovery-${message.id}'),
      messageId: message.id,
      issue: issue,
      unsent: model.hasUnsentPrompt,
      partial: partial,
      onRetry: _responseAction(model, message),
      onContinue:
          partial ? _responseAction(model, message, continuing: true) : null,
    );
  }

  Widget buildRegenerateMenuItem(ChatViewModel model, Message message,
      {String? label}) {
    return MenuItemButton(
      key: ValueKey('chat-regenerate-${message.id}'),
      onPressed: _responseAction(model, message),
      style: const ButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size(48, 48)),
      ),
      leadingIcon:
          const Icon(Icons.refresh_rounded, size: ChatReadingStyle.iconSize),
      child: Text(label ??
          S.maybeOf(context)?.Chat_regenerate_response ??
          'Regenerate response'),
    );
  }

  Widget buildCopyIconButton(ChatViewModel model, Message message) {
    final scope = _answerScope(model);
    final revision = _answerControlRevision;
    final content = message.content;
    if (content.trim().isEmpty) return const SizedBox.shrink();
    final index = model.messages.indexWhere((item) => identical(item, message));
    final strings = S.maybeOf(context);
    final status = model.messageCopyStatus(message);
    final colors = Theme.of(context).colorScheme;
    void copy() {
      if (_messageActionCurrent(
          model, message, scope, revision, content, index)) {
        model.copyMessage(message);
      }
    }

    if (status == ChatMessageCopyStatus.failed) {
      final label = strings?.Chat_copy_message_failed ??
          'Could not copy message. Tap to retry.';
      return Semantics(
        liveRegion: true,
        child: Tooltip(
          message: label,
          excludeFromSemantics: true,
          child: TextButton.icon(
            onPressed: copy,
            style: TextButton.styleFrom(
              foregroundColor: colors.error,
              minimumSize: const Size(48, 48),
            ),
            icon: const Icon(Icons.refresh_rounded, size: 20),
            label: Text(label),
          ),
        ),
      );
    }
    final copying = status == ChatMessageCopyStatus.copying;
    final copied = status == ChatMessageCopyStatus.copied;
    return Semantics(
      liveRegion: status != null,
      child: IconButton(
        key: ValueKey('chat-copy-message-${message.id}'),
        tooltip: copying
            ? strings?.Chat_copying_message ?? 'Copying message…'
            : copied
                ? strings?.Chat_copied ?? 'Copied'
                : strings?.Chat_copy_message ?? 'Copy message',
        icon: copying
            ? const SizedBox.square(
                dimension: ChatReadingStyle.iconSize,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(copied ? Icons.check : Icons.copy,
                size: ChatReadingStyle.iconSize),
        disabledColor: copied ? colors.primary : null,
        onPressed: copying || copied ? null : copy,
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      ),
    );
  }

  Widget _feedbackMenuItem(
    ChatViewModel model,
    Message message,
    int messageIndex, {
    required bool good,
  }) {
    final scope = _answerScope(model);
    final revision = _answerControlRevision;
    final content = message.content;
    final strings = S.maybeOf(context);
    final selected = message.feedbackRating == (good ? 1 : -1);
    final label = good
        ? selected
            ? strings?.Chat_edit_positive_feedback ?? 'Edit positive feedback'
            : strings?.Chat_good_response ?? 'Good response'
        : selected
            ? strings?.Chat_edit_negative_feedback ?? 'Edit negative feedback'
            : strings?.Chat_bad_response ?? 'Bad response';
    return MenuItemButton(
      key: ValueKey(
          'chat-feedback-${good ? 'positive' : 'negative'}-${message.id}'),
      onPressed: model.isSubmittingFeedbackFor(message)
          ? null
          : () async {
              if (!_messageActionCurrent(
                  model, message, scope, revision, content, messageIndex)) {
                return;
              }
              await showResponseFeedbackSheet(
                context: context,
                viewModel: model,
                message: message,
                initialIsGood: good,
                messageIndex: messageIndex,
              );
            },
      style: const ButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size(48, 48)),
      ),
      leadingIcon: Icon(
        good
            ? selected
                ? Icons.thumb_up_alt_rounded
                : Icons.thumb_up_alt_outlined
            : selected
                ? Icons.thumb_down_alt_rounded
                : Icons.thumb_down_alt_outlined,
        size: ChatReadingStyle.iconSize,
        color: selected ? Theme.of(context).colorScheme.primary : null,
      ),
      child: Text(label),
    );
  }

  Widget buildAssistantMessageActions(
    ChatViewModel viewModel,
    Message message,
    int messageIndex,
    ChatCitationResolver citations,
    ValueChanged<String>? onQuote,
    VoidCallback? onRead, {
    required bool showRegenerate,
    required VoidCallback? onFollowUp,
  }) {
    final strings = S.maybeOf(context);
    final isSubmitting = viewModel.isSubmittingFeedbackFor(message);
    final isLast = viewModel.messages.isNotEmpty &&
        identical(viewModel.messages.last, message);
    final variants = viewModel.responseVariants(message);
    final variantIndex =
        variants.indexWhere((variant) => variant.id == message.id);
    final scope = _answerScope(viewModel);
    final content = message.content;
    final quoteLabel = strings?.Chat_quote_answer ?? 'Quote full answer';
    void quoteAnswer() =>
        onQuote?.call(ChatCitationParser.normalizeMarkdown(content));
    bool canAct() =>
        _messageCurrent(viewModel, message, scope, content, messageIndex) &&
        viewModel.canActOnAnswer(message);
    final actions = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        buildCopyIconButton(viewModel, message),
        if (onQuote != null)
          IconButton(
            key: ValueKey('chat-inline-quote-${message.id}'),
            tooltip: quoteLabel,
            onPressed: quoteAnswer,
            icon: const Icon(Icons.format_quote_rounded, size: 21),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          ),
        if (onFollowUp != null)
          IconButton(
            key: ValueKey('chat-follow-up-answer-${message.id}'),
            tooltip:
                strings?.Chat_follow_up_answer ?? 'Follow up on this answer',
            onPressed: onFollowUp,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: Icon(Icons.forum_outlined,
                size: ChatReadingStyle.iconSize,
                color: Theme.of(context).colorScheme.primary),
          ),
        if (showRegenerate)
          IconButton(
            key: ValueKey('chat-inline-regenerate-${message.id}'),
            tooltip: strings?.Chat_regenerate_response ?? 'Regenerate response',
            onPressed: _responseAction(viewModel, message),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.refresh_rounded,
                size: ChatReadingStyle.iconSize),
          ),
        if (viewModel.canActOnAnswer(message))
          ChatAnswerActions(
            key: ValueKey(('actions', scope, message, content)),
            compact: (showRegenerate || onFollowUp != null) &&
                ChatLayout.contentWidthFor(MediaQuery.sizeOf(context).width) <
                    29 * MediaQuery.textScalerOf(context).scale(14),
            messageId: message.id,
            isCurrent: canAct,
            onAction: (instruction) {
              if (!canAct() || ModalRoute.of(context)?.isCurrent != true) {
                return;
              }
              widget.onBeforeReuse?.call();
              viewModel.sendAnswerAction(message, instruction);
            },
          ),
        _moreMenu(
            viewModel,
            message,
            (_) => [
                  ChatCopyExchangeButton(
                    key: ValueKey(('exchange', message)),
                    viewModel: viewModel,
                    answer: message,
                    menuItem: true,
                  ),
                  if (onQuote != null)
                    MenuItemButton(
                      key: ValueKey('chat-quote-answer-${message.id}'),
                      leadingIcon: const Icon(Icons.format_quote_rounded,
                          size: ChatReadingStyle.iconSize),
                      style: const ButtonStyle(
                        minimumSize: WidgetStatePropertyAll(Size(48, 48)),
                      ),
                      onPressed: quoteAnswer,
                      child: Text(quoteLabel),
                    ),
                  if (isLast &&
                      viewModel.canRegenerate &&
                      message.quotaError == null)
                    buildRegenerateMenuItem(viewModel, message),
                  if (message.content.trim().isNotEmpty)
                    _auditMenuItem(viewModel, message, messageIndex, citations),
                  if (onRead != null)
                    MenuItemButton(
                      key: ValueKey('chat-read-menu-${message.id}'),
                      leadingIcon: const Icon(Icons.menu_book_rounded,
                          size: ChatReadingStyle.iconSize),
                      style: const ButtonStyle(
                        minimumSize: WidgetStatePropertyAll(Size(48, 48)),
                      ),
                      onPressed: onRead,
                      child: Text(S.maybeOf(context)?.Chat_read_answer ??
                          'Reading mode'),
                    ),
                  if (viewModel.canBranchFrom(message))
                    _branchMenuItem(viewModel, message),
                  _feedbackMenuItem(viewModel, message, messageIndex,
                      good: true),
                  _feedbackMenuItem(viewModel, message, messageIndex,
                      good: false),
                ]),
        if (isSubmitting)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: SizedBox.square(
              dimension: ChatReadingStyle.iconSize,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        if (message.feedbackId != null)
          Tooltip(
            message: S.maybeOf(context)?.Chat_feedback_submitted ??
                'Feedback submitted',
            child: Icon(Icons.check_circle_outline_rounded,
                size: ChatReadingStyle.iconSize,
                color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
      ],
    );
    final hasVersions = variants.length > 1 && variantIndex >= 0;
    return SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (hasVersions)
                _variantControl(
                    viewModel, message, messageIndex, variants, variantIndex)
              else
                actions,
              if (content.isNotEmpty) buildMessageTimestamp(viewModel, message),
            ],
          ),
          if (hasVersions) actions,
        ],
      ),
    );
  }

  Widget _auditMenuItem(
    ChatViewModel model,
    Message message,
    int index,
    ChatCitationResolver citations,
  ) {
    final scope = _answerScope(model);
    final revision = _answerControlRevision;
    final content = message.content;
    return MenuItemButton(
      key: ValueKey('chat-audit-${message.id}'),
      leadingIcon: const Icon(
        Icons.fact_check_outlined,
        size: ChatReadingStyle.iconSize,
      ),
      style: const ButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size(48, 48)),
      ),
      onPressed: () async {
        if (!_messageActionCurrent(
            model, message, scope, revision, content, index)) {
          return;
        }
        final parent = index > 0 ? model.messages[index - 1] : null;
        final parentContent = parent?.content;
        final solverQuantities = parent != null &&
                parent.id == message.parentId &&
                parent.role == 'user'
            ? parent.calculatorQuantities
            : const <ChatCalculatorQuantity>[];
        await showChatAnswerAuditSheet(
          context,
          markdown: content,
          citations: citations.resolve(message),
          solverQuantities: solverQuantities,
          isCurrent: () =>
              _messageCurrent(model, message, scope, content, index) &&
              (parent == null ||
                  (identical(parent, model.messages[index - 1]) &&
                      parent.content == parentContent)),
          changes: Listenable.merge([model, model.disposalListenable]),
          onDraftApplied: widget.onDraftApplied,
        );
      },
      child: Text(S.maybeOf(context)?.Chat_audit_title ?? 'Audit answer'),
    );
  }

  Widget _variantControl(
    ChatViewModel model,
    Message message,
    int messageIndex,
    List<Message> variants,
    int variantIndex,
  ) {
    final scope = _answerScope(model);
    final revision = _answerControlRevision;
    final content = message.content;
    final strings = S.maybeOf(context);
    final position = variantIndex + 1;
    final total = variants.length;
    final question = message.role == 'user';
    final kind = question ? 'question' : 'response';

    Future<void> select(int index) async {
      if (_messageActionCurrent(
              model, message, scope, revision, content, messageIndex) &&
          model.canSelectResponseVariant) {
        if (question) {
          await model.selectQuestionVariant(message, variants[index]);
        } else {
          await model.selectResponseVariant(message, variants[index]);
        }
      }
    }

    Future<void> chooseVersion() async {
      if (!_messageActionCurrent(
              model, message, scope, revision, content, messageIndex) ||
          !model.canSelectResponseVariant) {
        return;
      }
      final choice = await showChatResponseVersions(context,
          model: model, displayed: message, versions: variants);
      if (!mounted || choice == null) return;
      final index = variants.indexOf(choice);
      if (index >= 0 && index != variantIndex) await select(index);
    }

    final count = Semantics(
      liveRegion: true,
      child: Text(
        strings?.Chat_response_variant(position, total) ??
            '$position of $total',
        textAlign: TextAlign.center,
        style: ChatReadingStyle.metadata(context),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          key: ValueKey('chat-$kind-previous-${message.id}'),
          tooltip: question
              ? strings?.Chat_previous_question ?? 'Previous message version'
              : strings?.Chat_previous_response ?? 'Previous response',
          onPressed: model.canSelectResponseVariant && variantIndex > 0
              ? () => select(variantIndex - 1)
              : null,
          icon: const Icon(Icons.chevron_left_rounded,
              size: ChatReadingStyle.iconSize),
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        ),
        Flexible(
            child: question
                ? count
                : Tooltip(
                    message:
                        strings?.Chat_response_versions ?? 'Response versions',
                    child: TextButton(
                      key: ValueKey('chat-response-versions-${message.id}'),
                      onPressed:
                          model.canSelectResponseVariant ? chooseVersion : null,
                      style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 6)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Flexible(child: count),
                        const Icon(Icons.expand_more_rounded, size: 18),
                      ]),
                    ),
                  )),
        IconButton(
          key: ValueKey('chat-$kind-next-${message.id}'),
          tooltip: question
              ? strings?.Chat_next_question ?? 'Next message version'
              : strings?.Chat_next_response ?? 'Next response',
          onPressed: model.canSelectResponseVariant && variantIndex < total - 1
              ? () => select(variantIndex + 1)
              : null,
          icon: const Icon(Icons.chevron_right_rounded,
              size: ChatReadingStyle.iconSize),
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        ),
      ],
    );
  }

  Widget buildAssistantMessage(
    ChatViewModel viewModel,
    Message message,
    int messageIndex,
    ChatCitationResolver citations, {
    String? preview,
  }) {
    final isLast =
        viewModel.messages.isNotEmpty && viewModel.messages.last == message;
    final isStreaming = isLast && viewModel.isSendingMessage;
    final stopping = isStreaming && viewModel.isStoppingResponse;
    final writing = isStreaming &&
        !stopping &&
        !message.isDone &&
        !viewModel.isFinalizingResponse;
    // Loaded legacy messages may omit `done`; use the same terminal-display
    // policy as message actions rather than hiding folding from those histories.
    final canFold = !viewModel.isDisposed &&
        viewModel.isLoggedIn &&
        !viewModel.isLoadingMessages &&
        !isStreaming &&
        ChatAnswerCollapseState.isLongAnswer(message);
    final collapsed = canFold && _answerCollapse.isCollapsed(message);
    final activity = ChatResponseActivity(
      message: message,
      isStreaming: writing,
      attempt: viewModel.responseAttempt,
    );
    final hasVisibleActivity = isStreaming ||
        message.statusHistory.any(
          (status) =>
              !status.hidden &&
              (status.action == 'response_interrupted' ||
                  status.action == 'response_stopped'),
        );
    final quota = message.quotaError;
    final issue =
        isLast && !isStreaming && quota == null && viewModel.canRegenerate
            ? viewModel.responseIssue ?? ChatResponseIssue.fromHistory(message)
            : null;
    if (message.content.isEmpty && !hasVisibleActivity && quota == null) {
      return const SizedBox.shrink();
    }

    final content = message.content;
    final scope = _answerScope(viewModel);
    final revision = _answerControlRevision;
    final canReply = viewModel.canDraftReply &&
        message.role == 'assistant' &&
        quota == null &&
        content.trim().isNotEmpty;
    bool current() => _messageActionCurrent(
        viewModel, message, scope, revision, content, messageIndex);

    void quote(String selection) {
      if (current() && viewModel.quoteAnswer(selection)) {
        widget.onDraftApplied?.call();
      }
    }

    void followUp(String question) {
      if (current() &&
          identical(viewModel.messages.lastOrNull, message) &&
          viewModel.draftFollowUp(question)) {
        widget.onDraftApplied?.call();
      }
    }

    final canFollowUp = canReply &&
        issue == null &&
        !message.statusHistory.any((status) =>
            status.action == 'response_interrupted' ||
            status.action == 'response_stopped');
    final showFollowUps = canFollowUp && isLast && !collapsed;
    final messages = viewModel.messages;
    final parentId = message.parentId;
    final parentIndex = parentId == null
        ? messageIndex - 1
        : messages.lastIndexWhere(
            (turn) => turn.id == parentId, messageIndex - 1);
    final parent = parentIndex >= 0 && messages[parentIndex].role == 'user'
        ? messages[parentIndex]
        : null;
    final prompt = parent?.content ?? '';
    List<String> recentQuestions() => messages.reversed
        .where((turn) => turn.role == 'user' && !identical(turn, parent))
        .take(6)
        .map((turn) => turn.content)
        .toList(growable: false);
    bool samePrompt() =>
        parentId == message.parentId &&
        (parent == null ||
            (identical(
                    viewModel.messages.elementAtOrNull(parentIndex), parent) &&
                parent.content == prompt));
    final resolved = !collapsed && content.isNotEmpty
        ? citations.resolve(message)
        : const <ChatCitation>[];

    Future<void> followUpEarlier() async {
      bool available() =>
          _messageCurrent(viewModel, message, scope, content, messageIndex) &&
          !identical(viewModel.messages.lastOrNull, message) &&
          samePrompt() &&
          viewModel.canQuoteReply &&
          message.quotaError == null &&
          ChatResponseIssue.fromHistory(message) == null;
      if (!current() || !available()) return;
      final source = ChatCitationParser.normalizeMarkdown(content);
      if (source.trim().isEmpty) return;
      ChatLatestOverlay.preserveReadingPosition(context);
      final suggestion = await showChatFollowUpSheet(
        context,
        model: viewModel,
        isCurrent: available,
        messageId: message.id,
        question: prompt,
        previousQuestions: recentQuestions(),
        answer: source,
        hasSources:
            (collapsed ? citations.resolve(message) : resolved).isNotEmpty,
      );
      if (suggestion == null ||
          !mounted ||
          !available() ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      final applied = suggestion.isEmpty
          ? viewModel.quoteAnswer(source)
          : viewModel.draftFollowUp(suggestion, source: source);
      if (applied) widget.onDraftApplied?.call();
    }

    final canRead = !isStreaming &&
        message.role == 'assistant' &&
        quota == null &&
        viewModel.isLoggedIn &&
        !viewModel.isLoadingMessages &&
        content.trim().isNotEmpty;
    void read() {
      if (!current()) return;
      ChatLatestOverlay.preserveReadingPosition(context);
      showChatAnswerReader(
        context,
        model: viewModel,
        markdown: content,
        citations: collapsed ? citations.resolve(message) : resolved,
        isCurrent: () =>
            _messageCurrent(viewModel, message, scope, content, messageIndex) &&
            !(viewModel.isSendingMessage &&
                identical(viewModel.messages.lastOrNull, message)),
        onDraftApplied: widget.onDraftApplied,
      );
    }

    final showReader =
        canRead && (content.length >= 180 || content.contains('\n'));
    final maxContentWidth =
        ChatLayout.contentWidthFor(MediaQuery.sizeOf(context).width);

    final showHeading =
        maxContentWidth >= 14 * MediaQuery.textScalerOf(context).scale(14);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxContentWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            if ((content.isNotEmpty || writing || stopping) &&
                message.role == 'assistant' &&
                (showHeading || canFold || showReader))
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (showHeading)
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: const Center(
                            widthFactor: 1, child: _AssistantHeading()),
                      ),
                    if (canFold || showReader)
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (canFold)
                            buildAnswerToggle(viewModel, message,
                                collapsed: collapsed),
                          if (showReader)
                            IconButton(
                              key: ValueKey('chat-read-${message.id}'),
                              tooltip: S.maybeOf(context)?.Chat_read_answer ??
                                  'Reading mode',
                              onPressed: read,
                              icon:
                                  const Icon(Icons.menu_book_rounded, size: 21),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            if (quota != null)
              ChatQuotaNotice(
                quota: quota,
                onRetry: _responseAction(viewModel, message),
              )
            else if (stopping && content.trim().isEmpty)
              const ChatWritingStatus(stopping: true)
            else if (hasVisibleActivity && issue == null)
              activity,
            if (content.trim().isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: collapsed
                    ? Text(
                        '${message.content.characters.take(280).toString().replaceAll(RegExp(r'\s+'), ' ').trim()}…',
                        key: ValueKey('chat-answer-preview-${message.id}'),
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: ChatReadingStyle.body(context),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _highlight(
                              viewModel,
                              messageIndex,
                              AiMarkdownMessage(
                                key: ValueKey((scope, message)),
                                markdown: preview ?? content,
                                citations: resolved,
                                onCitationDraftApplied: widget.onDraftApplied,
                                onQuoteReply: canReply ? quote : null,
                              )),
                          if (!hasVisibleActivity && quota == null)
                            ChatLayupPreviews(content: message.content),
                        ],
                      ),
              ),
            if (isStreaming && content.trim().isNotEmpty)
              Container(
                constraints: const BoxConstraints(minHeight: 48),
                alignment: AlignmentDirectional.centerStart,
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  children: [
                    if (stopping ||
                        (writing &&
                            message.statusHistory.lastOrNull?.done != false))
                      ChatWritingStatus(
                          stopping: stopping, revision: preview?.length ?? 0),
                    buildMessageTimestamp(viewModel, message),
                  ],
                ),
              ),
            if (issue != null) _recovery(viewModel, message, issue),
            if (!isStreaming && (quota == null || message.content.isNotEmpty))
              buildAssistantMessageActions(
                viewModel,
                message,
                messageIndex,
                citations,
                canReply ? quote : null,
                canRead ? read : null,
                onFollowUp: canFollowUp && !isLast ? followUpEarlier : null,
                showRegenerate: isLast &&
                    viewModel.canRegenerate &&
                    quota == null &&
                    issue == null,
              ),
            if (showFollowUps)
              ChatFollowUpQuestions(
                messageId: message.id,
                previousQuestions: recentQuestions(),
                question: prompt,
                answer: content,
                hasSources: resolved.isNotEmpty,
                onSelected: (question) {
                  if (samePrompt()) followUp(question);
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget buildAnswerToggle(
    ChatViewModel model,
    Message message, {
    required bool collapsed,
  }) {
    final scope = _answerScope(model);
    final revision = _answerControlRevision;
    final content = message.content;
    final strings = S.maybeOf(context);
    final label = collapsed
        ? strings?.Chat_expand_answer ?? 'Expand answer'
        : strings?.Chat_collapse_answer ?? 'Collapse answer';

    return Align(
      alignment: AlignmentDirectional.centerStart,
      widthFactor: 1,
      child: Semantics(
        expanded: !collapsed,
        child: TextButton.icon(
          key: ValueKey('chat-answer-toggle-${message.id}'),
          onPressed: () {
            if (!mounted ||
                !identical(model, _observedModel) ||
                model.isDisposed ||
                !model.isLoggedIn ||
                model.isLoadingMessages ||
                _answerControlRevision != revision ||
                _answerScope(model) != scope ||
                ModalRoute.of(context)?.isCurrent != true ||
                !model.messages.any((current) => identical(current, message)) ||
                message.content != content ||
                (model.isSendingMessage &&
                    identical(model.messages.lastOrNull, message)) ||
                !ChatAnswerCollapseState.isLongAnswer(message)) {
              return;
            }
            if (collapsed) ChatLatestOverlay.preserveReadingPosition(context);
            setState(() => _answerCollapse.toggle(message));
          },
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            tapTargetSize: MaterialTapTargetSize.padded,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          ),
          icon: Icon(collapsed ? Icons.expand_more : Icons.expand_less),
          label: Text(label, textAlign: TextAlign.start),
        ),
      ),
    );
  }

  Widget _waitingReply(ChatViewModel model) {
    final width = ChatLayout.contentWidthFor(MediaQuery.sizeOf(context).width);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            if (width >= 14 * MediaQuery.textScalerOf(context).scale(14))
              const SizedBox(
                height: 48,
                child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _AssistantHeading()),
              ),
            if (model.isStoppingResponse)
              const ChatWritingStatus(stopping: true)
            else
              ChatResponseActivity.waiting(attempt: model.responseAttempt),
          ],
        ),
      ),
    );
  }
}
