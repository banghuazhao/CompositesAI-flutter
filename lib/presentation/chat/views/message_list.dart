import 'dart:typed_data';

import 'package:domain/domain.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../model/chat_citation.dart';
import '../model/chat_quote.dart';
import '../viewModels/chat_view_model.dart';
import 'ai_markdown_message.dart';
import 'chat_answer_actions.dart';
import 'chat_answer_audit_sheet.dart';
import 'chat_answer_collapse_state.dart';
import 'chat_copy_exchange_button.dart';
import 'chat_edit_message.dart';
import 'chat_follow_up_questions.dart';
import 'chat_layup_previews.dart';
import 'chat_layout.dart';
import 'chat_message_timestamp.dart';
import 'chat_progress_indicator.dart';
import 'chat_quota_notice.dart';
import 'chat_reading_style.dart';
import 'chat_use_as_draft_button.dart';
import 'response_feedback_sheet.dart';

class MessageList extends StatefulWidget {
  final double bottomContentPadding;
  final VoidCallback? onBeforeReuse;
  final VoidCallback? onDraftApplied;

  const MessageList({
    super.key,
    required this.bottomContentPadding,
    this.onBeforeReuse,
    this.onDraftApplied,
  });

  @override
  _MessageListState createState() => _MessageListState();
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
  ChatViewModel? _observedModel;
  bool _rebuildScheduled = false;
  int _answerControlRevision = 0;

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
    final messages = chatViewModel.messages;
    final citations = ChatCitationResolver(messages);
    final horizontalPadding =
        ChatLayout.horizontalPaddingFor(MediaQuery.sizeOf(context).width);

    return ListView.separated(
      controller: chatViewModel.scrollController,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        16,
        horizontalPadding,
        widget.bottomContentPadding,
      ),
      itemCount: messages.length + 1,
      itemBuilder: (context, index) {
        if (index == messages.length) {
          return messageStream(chatViewModel);
        }

        final message = messages[index];
        return RepaintBoundary(
          key: ValueKey(message.id),
          child: message.role == 'user'
              ? buildUserMessage(chatViewModel, message)
              : buildAssistantMessage(chatViewModel, message, index, citations),
        );
      },
      separatorBuilder: (_, __) => const SizedBox(height: 16),
    );
  }

  Widget buildUserMessage(ChatViewModel viewModel, Message message) {
    final scheme = Theme.of(context).colorScheme;
    final style =
        ChatReadingStyle.body(context, color: scheme.onPrimaryContainer);
    final quoted = splitChatReply(message.content);
    final maxWidth =
        ChatLayout.contentWidthFor(MediaQuery.sizeOf(context).width)
            .clamp(0.0, 620.0);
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
              child: quoted == null
                  ? SelectableText(message.content, style: style)
                  : SelectionArea(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 8,
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              border: BorderDirectional(
                                start:
                                    BorderSide(color: scheme.primary, width: 3),
                              ),
                            ),
                            padding:
                                const EdgeInsetsDirectional.only(start: 10),
                            child: Text(quoted.quote,
                                style: style.copyWith(fontSize: 14)),
                          ),
                          Text(quoted.reply, style: style),
                        ],
                      ),
                    ),
            ),
          ),
        buildMessageActions(viewModel, message),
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

  Widget buildMessageActions(ChatViewModel viewModel, Message message) {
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

  Widget buildRegenerateMenuItem(ChatViewModel model, Message message,
      {String? label}) {
    final scope = _answerScope(model);
    final revision = _answerControlRevision;
    final content = message.content;
    final index = model.messages.indexWhere((item) => identical(item, message));
    return MenuItemButton(
      key: ValueKey('chat-regenerate-${message.id}'),
      onPressed: model.canRegenerate
          ? () {
              if (!_messageActionCurrent(
                      model, message, scope, revision, content, index) ||
                  !model.canRegenerate ||
                  !identical(model.messages.lastOrNull, message)) {
                return;
              }
              model.regenerateLastResponse();
            }
          : null,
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
    final index = model.messages.indexWhere((item) => identical(item, message));
    return IconButton(
      tooltip: model.isMessageCopying(message)
          ? S.maybeOf(context)?.Chat_copied ?? 'Copied'
          : S.maybeOf(context)?.Chat_copy_message ?? 'Copy message',
      icon: Icon(model.isMessageCopying(message) ? Icons.check : Icons.copy,
          size: ChatReadingStyle.iconSize),
      onPressed: model.isMessageCopying(message)
          ? null
          : () {
              if (_messageActionCurrent(
                  model, message, scope, revision, content, index)) {
                model.copyMessage(message);
              }
            },
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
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
  ) {
    final isSubmitting = viewModel.isSubmittingFeedbackFor(message);
    final isLast = viewModel.messages.isNotEmpty &&
        identical(viewModel.messages.last, message);
    final variants = viewModel.responseVariants(message);
    final variantIndex =
        variants.indexWhere((variant) => variant.id == message.id);
    final scope = _answerScope(viewModel);
    final content = message.content;
    final quoteLabel =
        S.maybeOf(context)?.Chat_quote_answer ?? 'Quote full answer';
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
        if (variants.length > 1 && variantIndex >= 0)
          _variantControl(
            viewModel,
            message,
            messageIndex,
            variants,
            variantIndex,
          ),
        if (viewModel.canActOnAnswer(message))
          ChatAnswerActions(
            key: ValueKey(('actions', scope, message, content)),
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
                  if (isLast && viewModel.canRegenerate)
                    buildRegenerateMenuItem(viewModel, message),
                  if (message.content.trim().isNotEmpty)
                    _auditMenuItem(viewModel, message, messageIndex, citations),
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
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          actions,
          if (content.isNotEmpty) buildMessageTimestamp(viewModel, message),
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
          child: Semantics(
            liveRegion: true,
            child: Text(
              strings?.Chat_response_variant(position, total) ??
                  '$position of $total',
              textAlign: TextAlign.center,
              style: ChatReadingStyle.metadata(context),
            ),
          ),
        ),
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
    ChatCitationResolver citations,
  ) {
    final isLast =
        viewModel.messages.isNotEmpty && viewModel.messages.last == message;
    final isStreaming = isLast && viewModel.isSendingMessage;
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
      isStreaming: isStreaming,
    );
    final hasVisibleActivity = isStreaming ||
        message.statusHistory.any(
          (status) =>
              !status.hidden &&
              (status.action == 'response_interrupted' ||
                  status.action == 'response_stopped'),
        );
    final quota = message.quotaError;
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

    final showFollowUps = canReply &&
        isLast &&
        !collapsed &&
        !message.statusHistory.any((status) =>
            status.action == 'response_interrupted' ||
            status.action == 'response_stopped');
    final previous =
        messageIndex > 0 ? viewModel.messages[messageIndex - 1] : null;
    final resolved = !collapsed && content.isNotEmpty
        ? citations.resolve(message)
        : const <ChatCitation>[];
    final maxContentWidth =
        ChatLayout.contentWidthFor(MediaQuery.sizeOf(context).width);

    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxContentWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            if (quota != null)
              ChatQuotaNotice(
                quota: quota,
                onRetry: isLast && viewModel.canRegenerate
                    ? viewModel.regenerateLastResponse
                    : null,
              )
            else if (hasVisibleActivity)
              activity,
            if (canFold)
              buildAnswerToggle(viewModel, message, collapsed: collapsed),
            if (message.content.isNotEmpty)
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
                          AiMarkdownMessage(
                            key: ValueKey((scope, message)),
                            markdown: content,
                            citations: resolved,
                            onCitationDraftApplied: widget.onDraftApplied,
                            onQuoteReply: canReply ? quote : null,
                          ),
                          if (!hasVisibleActivity && quota == null)
                            ChatLayupPreviews(content: message.content),
                        ],
                      ),
              ),
            if (isStreaming && message.content.isNotEmpty)
              buildMessageTimestamp(viewModel, message),
            if (!isStreaming && (quota == null || message.content.isNotEmpty))
              buildAssistantMessageActions(
                viewModel,
                message,
                messageIndex,
                citations,
                canReply ? quote : null,
              ),
            if (showFollowUps)
              ChatFollowUpQuestions(
                messageId: message.id,
                previousQuestions: viewModel.messages.reversed
                    .skip(2)
                    .where((turn) => turn.role == 'user')
                    .take(3)
                    .map((turn) => turn.content)
                    .toList(growable: false),
                question: previous != null &&
                        previous.role == 'user' &&
                        (message.parentId == null ||
                            message.parentId == previous.id)
                    ? previous.content
                    : '',
                answer: content,
                hasSources: resolved.isNotEmpty,
                onSelected: followUp,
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

  StreamBuilder<Message> messageStream(ChatViewModel viewModel) {
    return StreamBuilder<Message>(
      stream: viewModel.threadResponseController.stream,
      builder: (context, snapshot) {
        return Align(
          alignment: Alignment.centerLeft,
          child: streamWidget(snapshot, viewModel),
        );
      },
    );
  }

  Widget streamWidget(
    AsyncSnapshot<Message> snapshot,
    ChatViewModel viewModel,
  ) {
    // Thinking/knowledge status is rendered on the assistant message itself.
    if (snapshot.hasError) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 16,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(width: 8),
          Text(
            S.maybeOf(context)?.Chat_response_interrupted ??
                'Response interrupted',
          ),
        ],
      );
    }
    return const SizedBox.shrink();
  }
}
