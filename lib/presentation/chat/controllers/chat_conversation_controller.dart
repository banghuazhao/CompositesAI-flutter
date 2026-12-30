import 'dart:async';
import 'dart:math' as math;

import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_calculator_quantity.dart';
import 'package:domain/chat/entities/chat_file.dart';
import 'package:domain/chat/entities/chat_history.dart';
import 'package:domain/chat/entities/chat_model.dart';
import 'package:domain/chat/entities/chat_quota.dart';
import 'package:domain/chat/entities/chat_source.dart';
import 'package:domain/chat/entities/chat_stream_event.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../util/chat_limiter.dart';
import '../../../util/feedback_id_cache.dart';
import '../model/chat_error.dart';
import '../model/chat_response_issue.dart';

typedef ChatCreatedCallback = Future<void> Function(Chat chat);
typedef ChatErrorCallback = void Function(
  ChatFailure failure, {
  AsyncCallback? retry,
});
typedef ChatScrollCallback = void Function({required bool force});

/// Owns the lifecycle of the active conversation.
///
/// Chat library organization, attachments, authentication, and UI-only state
/// deliberately remain outside this controller. This keeps streaming and
/// message persistence testable without rebuilding the entire chat screen.
class ChatConversationController extends ChangeNotifier {
  ChatConversationController({
    required ChatUseCase chatUseCase,
    required ChatCreatedCallback onChatCreated,
    ChatCreatedCallback? onChatBranched,
    required ChatErrorCallback onError,
    required ChatScrollCallback onScrollRequested,
    ChatLimiter? chatLimiter,
  })  : _chatUseCase = chatUseCase,
        _onChatCreated = onChatCreated,
        _onChatBranched = onChatBranched ?? onChatCreated,
        _onError = onError,
        _onScrollRequested = onScrollRequested,
        _chatLimiter = chatLimiter;

  static const Duration _streamUpdateInterval = Duration(milliseconds: 40);

  final ChatUseCase _chatUseCase;
  final ChatCreatedCallback _onChatCreated;
  final ChatCreatedCallback _onChatBranched;
  final ChatErrorCallback _onError;
  final ChatScrollCallback _onScrollRequested;
  final ChatLimiter? _chatLimiter;
  ChatQuotaException? _activeQuota;

  Chat? _selectedChat;
  Chat? get selectedChat => _selectedChat;
  set selectedChat(Chat? chat) => _setSelectedChat(chat);

  int _selectionRevision = 0;
  int get selectionRevision => _selectionRevision;

  void _setSelectedChat(Chat? chat, {bool preserveOperation = false}) {
    if (_selectedChat?.id != chat?.id) {
      _selectionRevision++;
      _selectedChatRequestId++;
      isLoadingMessages = false;
      if (!preserveOperation) _invalidateActiveOperation();
    }
    _selectedChat = chat;
  }

  List<Message> _messages = <Message>[];
  final Set<Message> _activeQuestions = {};
  final List<Message> _rootQuestions = [];
  final Map<String, Message> _allMessages = {};
  String? _historyChatId;
  final Map<String, String> _preferredChildren = {};
  final Map<String, Future<void>> _pendingHistoryWrites = {};
  int _historySession = 0;

  List<Message> get messages => _messages;
  set messages(List<Message> value) => _loadHistory(ChatHistory.linear(value));

  bool _isChangingBranch = false;
  bool get isChangingBranch => _isChangingBranch;

  bool isSendingMessage = false;
  bool isFinalizingResponse = false;
  ChatResponseAttempt _attempt = ChatResponseAttempt.initial;
  ChatResponseAttempt get responseAttempt => _attempt;
  ChatResponseIssue? _responseIssue;
  ChatResponseIssue? get responseIssue =>
      identical(_responseIssue?.target, messages.lastOrNull)
          ? _responseIssue
          : null;
  bool get hasUnsentPrompt =>
      selectedChat == null &&
      responseIssue?.target.role == 'user' &&
      !isSendingMessage;
  bool get isStoppingResponse =>
      isSendingMessage &&
      !isFinalizingResponse &&
      _stopRequestedOperationId == _operationId;

  // Only the live answer and open search results need intermediate frames.
  // The message is mutable, so publish revisions instead of comparing it.
  final _responseUpdates = ValueNotifier<int>(0);
  Listenable get responseUpdates => _responseUpdates;

  bool isLoadingMessages = false;
  bool isSubmittingFeedback = false;

  final Set<String> _submittingFeedbackMessageIds = <String>{};
  int _selectedChatRequestId = 0;
  int _operationId = 0;
  int? _stopRequestedOperationId;
  bool _sendAdmissionInProgress = false;
  int _admissionId = 0;
  bool _isDisposed = false;
  Timer? _streamUpdateTimer;
  StreamSubscription<ChatStreamEvent>? _activeResponseSubscription;
  Completer<void>? _activeResponseCompleter;

  StreamController<Message> threadResponseController =
      StreamController<Message>.broadcast();

  ChatHistoryUseCase? get _historyUseCase {
    final useCase = _chatUseCase;
    return useCase is ChatHistoryUseCase ? useCase as ChatHistoryUseCase : null;
  }

  void startNewChat() {
    if (_isDisposed) return;
    _invalidateActiveOperation();
    _selectedChatRequestId++;
    selectedChat = null;
    messages = <Message>[];
    notifyListeners();
  }

  Future<void> selectChat(Chat chat) async {
    if (_isDisposed) return;
    _invalidateActiveOperation();
    selectedChat = chat;
    final requestId = ++_selectedChatRequestId;
    isLoadingMessages = true;
    notifyListeners();

    try {
      final pendingWrite = _pendingHistoryWrites[chat.id];
      if (pendingWrite != null) {
        try {
          await pendingWrite;
        } catch (_) {
          // Reload the latest saved history even if an earlier write failed.
        }
      }
      if (_isDisposed || requestId != _selectedChatRequestId) return;
      final history = await (_historyUseCase?.fetchChatHistory(chat) ??
          _chatUseCase.fetchMessages(chat).then(ChatHistory.linear));
      if (_isDisposed || requestId != _selectedChatRequestId) return;

      for (final message in history.messagesById.values) {
        final cachedFeedbackId =
            FeedbackIdCache.getFeedbackId(chat.id, message.id);
        if (cachedFeedbackId != null) {
          message.feedbackId = cachedFeedbackId;
        }
      }
      _loadHistory(history);
      final last = messages.lastOrNull;
      if (last != null && _isEmptyAssistantPlaceholder(last)) {
        // A pre-saved placeholder may be left behind after a disconnect.
        // Restore an earlier reply when this was a regeneration.
        final siblings = _siblingReplies(last);
        final preferredId = history.preferredChildren[last.parentId];
        final previous =
            siblings.where((reply) => reply.id == preferredId).firstOrNull ??
                siblings.lastOrNull;
        _removeAssistantMessage(last, restoreFrom: previous);
        if (messages.isNotEmpty &&
            (messages.last.role == 'user' ||
                identical(messages.last, previous))) {
          _responseIssue = ChatResponseIssue(messages.last,
              failure: ChatFailure.interrupted(), restored: previous != null);
        }
      }
    } catch (error) {
      if (_isDisposed || requestId != _selectedChatRequestId) return;
      if (kDebugMode) debugPrint('selectChat error: $error');
      messages = <Message>[];
      _onError(
        ChatErrorMapper.from(
          error,
          operation: ChatOperation.loadConversation,
        ),
        retry: () async {
          if (_isDisposed || requestId != _selectedChatRequestId) return;
          await selectChat(selectedChat!);
        },
      );
    } finally {
      if (!_isDisposed && requestId == _selectedChatRequestId) {
        isLoadingMessages = false;
        notifyListeners();
        _onScrollRequested(force: true);
      }
    }
  }

  void _loadHistory(ChatHistory history) {
    _historyChatId = selectedChat?.id;
    _allMessages
      ..clear()
      ..addAll(history.messagesById);
    _preferredChildren
      ..clear()
      ..addAll(history.preferredChildren);
    final childrenByParent = <String, Set<String>>{};
    _rootQuestions.clear();
    for (final message in _allMessages.values) {
      final parentId = message.parentId;
      if (parentId == null && message.role == 'user') {
        _rootQuestions.add(message);
      } else if (parentId != null && parentId != message.id) {
        (childrenByParent[parentId] ??= {}).add(message.id);
      }
    }
    for (final message in _allMessages.values) {
      final children = childrenByParent[message.id] ?? const <String>{};
      message.childrenIds = {
        ...message.childrenIds.where(children.contains),
        ...children,
      }.toList();
    }
    _setActivePath(history.activeMessages);
    _preferredChildren.addAll(_choicesForPath(_messages));
  }

  void _setActivePath(List<Message> path) {
    _responseIssue = null;
    _messages = path;
    _activeQuestions
      ..clear()
      ..addAll(path.where((message) => message.role == 'user'));
  }

  Map<String, String> _choicesForPath(List<Message> path) => {
        for (var i = 1; i < path.length; i++) path[i - 1].id: path[i].id,
      };

  List<Message> _pathTo(String messageId) => ChatHistory(
        messages: _allMessages.values,
        currentId: messageId,
      ).activeMessages;

  ChatHistory _historySnapshot({String? currentId, Message? fallbackReply}) {
    final selectedId = currentId ?? messages.lastOrNull?.id;
    final active = selectedId == null ? const <Message>[] : _pathTo(selectedId);
    return ChatHistory(
      messages: _allMessages.values,
      currentId: selectedId,
      preferredChildren: {
        ..._preferredChildren, ..._choicesForPath(active),
        // A pending version is the current server turn, but the last chosen
        // version is still the fallback if the app closes before any text.
        if (fallbackReply?.parentId case final parentId?)
          parentId: fallbackReply!.id,
      },
    );
  }

  void _appendMessage(Message message) {
    if (_allMessages.isEmpty) _historyChatId = selectedChat?.id;
    final parent = messages.lastOrNull;
    if (message.role == 'user') {
      _activeQuestions.add(message);
      if (parent == null) _rootQuestions.add(message);
    }
    if (parent != null) {
      message.parentId = parent.id;
      parent.childrenIds = [...parent.childrenIds, message.id];
      _preferredChildren[parent.id] = message.id;
    }
    _allMessages[message.id] = message;
    messages.add(message);
  }

  bool canReadForExport(Chat chat) =>
      !_isDisposed &&
      !_pendingHistoryWrites.containsKey(chat.id) &&
      (chat.id != selectedChat?.id ||
          (canSelectResponseVariant && !isFinalizingResponse));

  /// Read a detached graph without selecting the row or applying UI recovery
  /// (e.g. restoring a previous answer over an unfinished generation).
  Future<ChatHistory?> historyForExport(Chat chat) async {
    if (!canReadForExport(chat)) return null;
    final ChatHistory history;
    if (selectedChat?.id == chat.id &&
        _historyChatId == chat.id &&
        _allMessages.isNotEmpty) {
      history = _historySnapshot();
    } else if (_historyUseCase case final useCase?) {
      history = await useCase.fetchChatHistory(chat);
    } else {
      // ChatHistory.linear rewrites parent/child IDs on the input messages.
      final turns = await _chatUseCase.fetchMessages(chat);
      return ChatHistory.linear(_exportTurns(turns));
    }
    return ChatHistory(
      messages: _exportTurns(history.messagesById.values),
      currentId: history.currentId,
      preferredChildren: history.preferredChildren,
    );
  }

  // Detect upload-backed citations before dropping file URLs. Some historical
  // responses identify a file only by its URL, without a separate file ID.
  static List<Message> _exportTurns(Iterable<Message> turns) {
    final uploads = {
      for (final turn in turns)
        for (final file in turn.files)
          if (file.url.isNotEmpty) file.url: file.name,
    };
    ChatSource sourceForExport(ChatSource source) {
      final upload = uploads[source.url];
      if (upload == null &&
          source.fileId == null &&
          source.location?.fileId == null) {
        return source;
      }
      return ChatSource(
        citationId: source.citationId,
        name: upload ?? source.name,
        fileId: 'attachment',
      );
    }

    return [
      for (final message in turns)
        Message.fromJson({
          'id': message.id,
          'role': message.role,
          'content': message.content,
          'timestamp': message.timestamp,
          'parentId': message.parentId,
          'childrenIds': message.childrenIds,
          'modelName': message.modelName,
        })
          ..sources = message.sources.map(sourceForExport).toList()
          ..files = [
            for (final file in message.files)
              ChatFile(id: '', name: file.name, url: ''),
          ],
    ];
  }

  Future<void> _persistHistory(ChatHistory history, Chat chat) async {
    final useCase = _historyUseCase;
    final snapshot = ChatHistory(
      messages: history.messagesById.values
          .map((message) => Message.fromJson(message.toJson())),
      currentId: history.currentId,
      preferredChildren: history.preferredChildren,
    );
    final previousWrite = _pendingHistoryWrites[chat.id];
    final session = _historySession;
    final write = () async {
      if (previousWrite != null) {
        try {
          await previousWrite;
        } catch (_) {
          // The newer snapshot can still be saved independently.
        }
      }
      if (_isDisposed || session != _historySession) return;
      if (useCase == null) {
        await _chatUseCase.persistMessages(snapshot.activeMessages, chat);
      } else {
        await useCase.persistChatHistory(
          snapshot,
          chat,
          isActive: () => !_isDisposed && session == _historySession,
        );
      }
    }();
    _pendingHistoryWrites[chat.id] = write;
    try {
      await write;
    } finally {
      if (identical(_pendingHistoryWrites[chat.id], write)) {
        _pendingHistoryWrites.remove(chat.id);
      }
    }
  }

  bool get canSelectResponseVariant =>
      !_isDisposed &&
      selectedChat != null &&
      !isLoadingMessages &&
      !isSendingMessage &&
      !isSubmittingFeedback &&
      !_sendAdmissionInProgress &&
      !isChangingBranch;

  bool _isReplyVariant(Message message) =>
      message.role == 'assistant' && message.content.trim().isNotEmpty;

  bool _isEmptyAssistantPlaceholder(Message message) =>
      message.role == 'assistant' &&
      message.quotaError == null &&
      message.content.trim().isEmpty;

  List<Message> _siblingReplies(Message message) {
    final parent = _allMessages[message.parentId];
    if (parent == null || parent.role != 'user') return const [];
    return [
      for (final id in parent.childrenIds)
        if (_allMessages[id] case final child?)
          if (_isReplyVariant(child)) child,
    ];
  }

  List<Message> responseVariants(Message message) {
    if (!_isReplyVariant(message) ||
        !messages.any((turn) => turn.id == message.id)) {
      return const [];
    }
    return _siblingReplies(message);
  }

  bool _isActiveQuestion(Message message) =>
      _historyUseCase != null &&
      _activeQuestions.contains(message) &&
      (message.parentId == null || _allMessages.containsKey(message.parentId));

  bool canEditMessage(Message message) =>
      canSelectResponseVariant && _isActiveQuestion(message);

  List<Message> questionVariants(Message message) {
    if (!_isActiveQuestion(message)) return const [];
    final parent = _allMessages[message.parentId];
    // The first question has no parent to carry an ordered children list.
    if (parent == null) return List.unmodifiable(_rootQuestions);
    return [
      for (final id in parent.childrenIds)
        if (_allMessages[id] case final child?)
          if (child.role == 'user') child,
    ];
  }

  Message _preferredLeaf(Message root) {
    var current = root;
    final visited = <String>{root.id};
    while (true) {
      final children = current.childrenIds
          .map((id) => _allMessages[id])
          .whereType<Message>()
          .where((message) =>
              !_isEmptyAssistantPlaceholder(message) &&
              (message.quotaError == null || _isReplyVariant(message)) &&
              !visited.contains(message.id))
          .toList();
      if (children.isEmpty) return current;
      final preferred = _preferredChildren[current.id];
      current = children.firstWhere(
        (message) => message.id == preferred,
        orElse: () => children.last,
      );
      visited.add(current.id);
    }
  }

  Future<void> selectQuestionVariant(Message displayed, Message variant) =>
      _selectVariant(displayed, variant, questionVariants);

  Future<void> selectResponseVariant(Message displayed, Message variant) =>
      _selectVariant(displayed, variant, responseVariants);

  Future<void> _selectVariant(Message displayed, Message variant,
      List<Message> Function(Message) variants) async {
    final chat = selectedChat;
    if (!canSelectResponseVariant ||
        chat == null ||
        displayed.id == variant.id ||
        !variants(displayed).contains(variant)) {
      return;
    }
    final leaf = _preferredLeaf(variant);
    final history = _historySnapshot(currentId: leaf.id);
    final operation = ++_operationId;
    _isChangingBranch = true;
    notifyListeners();
    try {
      await _persistHistory(history, chat);
      if (_isDisposed || operation != _operationId) return;
      _setActivePath(_pathTo(leaf.id));
      _preferredChildren.addAll(history.preferredChildren);
      _selectionRevision++;
      _isChangingBranch = false;
      notifyListeners();
    } catch (error) {
      if (_isDisposed || operation != _operationId) return;
      if (kDebugMode) debugPrint('select message variant error: $error');
      _onError(
        ChatFailure.persistence(),
        retry: () => _selectVariant(displayed, variant, variants),
      );
    } finally {
      if (!_isDisposed && operation == _operationId && _isChangingBranch) {
        _isChangingBranch = false;
        notifyListeners();
      }
    }
  }

  bool canBranchFrom(Message message) =>
      _historyUseCase != null &&
      canSelectResponseVariant &&
      messages.any((turn) => turn.id == message.id) &&
      (message.role == 'user' ||
          (_isReplyVariant(message) &&
              message.quotaError == null &&
              !message.statusHistory.any((status) =>
                  status.action == 'response_stopped' ||
                  status.action == 'response_interrupted')));

  Future<bool> branchFrom(
    Message message, {
    required String title,
    bool Function()? isCurrentRequest,
  }) async {
    final useCase = _historyUseCase;
    if (!canBranchFrom(message) ||
        useCase == null ||
        title.trim().isEmpty ||
        isCurrentRequest?.call() == false) {
      return false;
    }
    final operation = ++_operationId;
    bool currentRequest() =>
        !_isDisposed &&
        operation == _operationId &&
        isCurrentRequest?.call() != false;
    final prefix = ChatHistory.linear([
      for (final turn in _pathTo(message.id))
        Message.fromJson(turn.toJson()
          ..['id'] = const Uuid().v4()
          ..remove('feedbackId')
          ..remove('feedbackRating')
          ..remove('feedbackDetailsRating')
          ..remove('feedbackReasons')
          ..remove('feedbackComment')),
    ]);
    _isChangingBranch = true;
    notifyListeners();
    try {
      final chat = await useCase.createChatBranch(
        title,
        prefix.activeMessages,
        isActive: currentRequest,
      );
      if (!currentRequest()) return false;
      _setSelectedChat(chat);
      _loadHistory(prefix);
      notifyListeners();
      _onScrollRequested(force: true);
      await _onChatBranched(chat);
      return !_isDisposed && selectedChat?.id == chat.id;
    } catch (error) {
      if (!currentRequest()) return false;
      _onError(
          ChatErrorMapper.from(error, operation: ChatOperation.updateChat));
      return false;
    } finally {
      if (!_isDisposed && operation == _operationId && _isChangingBranch) {
        _isChangingBranch = false;
        notifyListeners();
      }
    }
  }

  Future<void> sendMessage({
    required String text,
    required List<ChatFile> attachments,
    required List<String> toolIds,
    List<ChatCalculatorQuantity> calculatorQuantities = const [],
    ChatModel? model,
    VoidCallback? onMessageAccepted,
    bool Function()? isCurrentRequest,
  }) =>
      _submitMessage(
        text: text,
        attachments: attachments,
        toolIds: toolIds,
        calculatorQuantities: calculatorQuantities,
        model: model,
        onMessageAccepted: onMessageAccepted,
        isCurrentRequest: isCurrentRequest,
      );

  /// Revising a sent question creates a sibling with its own answer history.
  /// Keep the attachment references. Calculator evidence belongs only to the
  /// exact original report, so it stays on the original question.
  Future<void> editMessage(
    Message message,
    String text, {
    required List<String> toolIds,
    ChatModel? model,
    VoidCallback? onMessageAccepted,
    bool Function()? isCurrentRequest,
  }) =>
      _submitMessage(
        editing: message,
        text: text,
        attachments: message.files,
        toolIds: toolIds,
        model: model,
        onMessageAccepted: onMessageAccepted,
        isCurrentRequest: isCurrentRequest,
      );

  Future<void> _submitMessage({
    Message? editing,
    required String text,
    required List<ChatFile> attachments,
    required List<String> toolIds,
    List<ChatCalculatorQuantity> calculatorQuantities = const [],
    ChatModel? model,
    VoidCallback? onMessageAccepted,
    bool Function()? isCurrentRequest,
  }) async {
    if (editing != null &&
        (!canEditMessage(editing) ||
            text.trim().isEmpty ||
            text.trim() == editing.content.trim())) {
      return;
    }
    if (_isDisposed ||
        isSendingMessage ||
        isLoadingMessages ||
        isChangingBranch ||
        _sendAdmissionInProgress ||
        isCurrentRequest?.call() == false) {
      return;
    }
    if (_showActiveQuota()) return;

    final admission = ++_admissionId;
    final operation = _operationId;
    final selection = _selectionRevision;
    final originalText = editing?.content;
    bool currentAdmission() =>
        _isCurrentAdmission(admission, operation, selection) &&
        (editing == null ||
            (!isSubmittingFeedback &&
                editing.content == originalText &&
                _isActiveQuestion(editing))) &&
        isCurrentRequest?.call() != false;
    _sendAdmissionInProgress = true;
    try {
      final limited = await _chatLimiter?.reachChatLimit() ?? false;
      if (!currentAdmission()) return;
      if (limited) {
        _onError(ChatFailure.dailyLimit());
        return;
      }
    } catch (error) {
      if (!currentAdmission()) return;
      if (kDebugMode) debugPrint('chat limit check error: $error');
      _onError(
        ChatErrorMapper.from(
          error,
          operation: ChatOperation.sendMessage,
          fallbackMessage:
              'Unable to start a chat right now. Please try again.',
        ),
        // Edits are retried in the dialog that owns the unsent revision.
        retry: editing != null
            ? null
            : () async {
                if (!currentAdmission()) return;
                await sendMessage(
                  text: text,
                  attachments: attachments,
                  toolIds: toolIds,
                  calculatorQuantities: calculatorQuantities,
                  model: model,
                  onMessageAccepted: onMessageAccepted,
                  isCurrentRequest: isCurrentRequest,
                );
              },
      );
      return;
    } finally {
      if (admission == _admissionId) _sendAdmissionInProgress = false;
    }
    if (!currentAdmission()) return;

    final prompt =
        text.trim().isEmpty ? _attachmentOnlyPrompt(attachments) : text.trim();
    if (prompt.isEmpty) return;

    final operationId = ++_operationId;
    onMessageAccepted?.call();
    if (_isDisposed ||
        operationId != _operationId ||
        selection != _selectionRevision ||
        isCurrentRequest?.call() == false) {
      return;
    }
    final userMessage = Message(
      role: 'user',
      content: prompt,
      files: List<ChatFile>.from(attachments),
      calculatorQuantities: calculatorQuantities,
    );

    if (editing != null) {
      if (!canEditMessage(editing) || editing.content != originalText) return;
      // Only switch the visible path. All original turns and their preferred
      // continuations remain in the saved graph.
      _setActivePath(messages.sublist(0, messages.indexOf(editing)));
      _selectionRevision++;
    } else if (hasUnsentPrompt) {
      // A new submission supersedes a failed first turn. It must never send
      // that turn or its attachments along with the new prompt.
      messages = [];
    } else {
      final previous = messages.lastOrNull;
      if (previous?.quotaError != null && previous!.content.isEmpty) {
        _removeAssistantMessage(previous);
      }
    }

    _appendMessage(userMessage);
    _setSendingMessage(true);
    _onScrollRequested(force: true);

    await _respondToQuestion(
      userMessage: userMessage,
      operationId: operationId,
      toolIds: toolIds,
      model: model,
      isCurrentRequest: isCurrentRequest,
    );
  }

  Future<void> _respondToQuestion({
    required Message userMessage,
    required int operationId,
    required List<String> toolIds,
    required ChatModel? model,
    bool Function()? isCurrentRequest,
    Message? restoreOnFailure,
  }) async {
    try {
      if (selectedChat == null) {
        final newChat = await _chatUseCase.createChat(userMessage);
        if (operationId != _operationId || isCurrentRequest?.call() == false) {
          return;
        }
        _setSelectedChat(newChat, preserveOperation: true);
        _historyChatId = newChat.id;
        await _onChatCreated(newChat);
        if (operationId != _operationId || isCurrentRequest?.call() == false) {
          return;
        }
      }

      final chat = selectedChat;
      if (chat == null ||
          operationId != _operationId ||
          isCurrentRequest?.call() == false) {
        return;
      }
      await _requestResponse(
        chat: chat,
        toolIds: toolIds,
        model: model,
        operationId: operationId,
        restoreOnFailure: restoreOnFailure,
      );
    } catch (error) {
      if (operationId != _operationId || isCurrentRequest?.call() == false) {
        return;
      }
      if (kDebugMode) debugPrint('request response error: $error');
      final pending = messages.lastOrNull;
      if (pending != null &&
          pending.role == 'assistant' &&
          !pending.isDone &&
          pending.content.trim().isEmpty) {
        _removeAssistantMessage(pending, restoreFrom: restoreOnFailure);
      }
      final failure =
          ChatErrorMapper.from(error, operation: ChatOperation.sendMessage);
      _responseIssue = ChatResponseIssue(messages.last,
          failure: failure, restored: restoreOnFailure != null);
      _setSendingMessage(false);
      _onError(failure);
    }
  }

  /// Whether the last assistant reply (or an unanswered last prompt) can be
  /// requested again.
  bool get canRegenerate {
    if (isSendingMessage ||
        isLoadingMessages ||
        isChangingBranch ||
        isSubmittingFeedback ||
        (selectedChat == null && !hasUnsentPrompt) ||
        messages.isEmpty) {
      return false;
    }
    final last = messages.last;
    if (last.role == 'user') return true;
    return last.role == 'assistant' &&
        messages.length >= 2 &&
        messages[messages.length - 2].role == 'user';
  }

  /// Stops the response that is currently streaming. Content received so far
  /// is kept and saved; an empty reply is discarded so it can be regenerated.
  void stopGenerating() {
    if (_isDisposed ||
        !isSendingMessage ||
        isStoppingResponse ||
        isFinalizingResponse ||
        _activeResponseCompleter?.isCompleted == true) {
      return;
    }
    _stopRequestedOperationId = _operationId;
    final completer = _activeResponseCompleter;
    completer?.complete();
    _streamUpdateTimer?.cancel();
    notifyListeners();
  }

  /// Generates another reply for the last prompt while keeping earlier replies.
  Future<void> regenerateLastResponse({
    required List<String> toolIds,
    ChatModel? model,
  }) async {
    if (_isDisposed || !canRegenerate || _sendAdmissionInProgress) return;
    if (_showActiveQuota()) return;
    final chat = selectedChat;
    final target = messages.last;

    final admission = ++_admissionId;
    final operation = _operationId;
    final selection = _selectionRevision;
    _sendAdmissionInProgress = true;
    try {
      final limited = await _chatLimiter?.reachChatLimit() ?? false;
      if (!_isCurrentAdmission(admission, operation, selection)) return;
      if (limited) {
        _onError(ChatFailure.dailyLimit());
        return;
      }
    } catch (error) {
      if (!_isCurrentAdmission(admission, operation, selection)) return;
      if (kDebugMode) debugPrint('chat limit check error: $error');
      _onError(
        ChatErrorMapper.from(
          error,
          operation: ChatOperation.sendMessage,
          fallbackMessage:
              'Unable to regenerate the response right now. Please try again.',
        ),
        retry: () async {
          if (!_isCurrentAdmission(admission, operation, selection)) return;
          await regenerateLastResponse(toolIds: toolIds, model: model);
        },
      );
      return;
    } finally {
      if (admission == _admissionId) _sendAdmissionInProgress = false;
    }
    if (!_isCurrentAdmission(admission, operation, selection) ||
        !canRegenerate ||
        selectedChat?.id != chat?.id ||
        !identical(messages.lastOrNull, target)) {
      return;
    }

    final last = messages.last;
    Message? previousReply;
    if (last.role == 'assistant') {
      if (_isReplyVariant(last)) {
        previousReply = last;
        messages.removeLast();
      } else {
        previousReply = _siblingReplies(last).lastOrNull;
        _removeAssistantMessage(last);
      }
    }

    final operationId = ++_operationId;
    _setSendingMessage(true,
        attempt: previousReply == null
            ? ChatResponseAttempt.retry
            : ChatResponseAttempt.regenerate);
    await _respondToQuestion(
      userMessage: messages.last,
      operationId: operationId,
      toolIds: toolIds,
      model: model,
      restoreOnFailure: previousReply,
    );
  }

  Future<void> _requestResponse({
    required Chat chat,
    required List<String> toolIds,
    required ChatModel? model,
    required int operationId,
    Message? restoreOnFailure,
  }) async {
    final messagesForRequest = List<Message>.from(messages);
    final assistantMessage = Message(role: 'assistant');
    if (model != null) {
      assistantMessage
        ..model = model.id
        ..modelName = model.name;
    }
    _appendMessage(assistantMessage);
    chat.updatedAt = _nowTimestamp();
    notifyListeners();

    // The backend needs the new message's parent link before it can allocate
    // citation IDs or save failures on the correct turn.
    var historyPrepared = false;
    try {
      await _persistHistory(
          _historySnapshot(fallbackReply: restoreOnFailure), chat);
      historyPrepared = true;
    } catch (error) {
      // Keep chat usable on a transient history failure. The final save still
      // has a complete snapshot and exposes a retry if it also fails.
      if (kDebugMode) debugPrint('prepare chat history error: $error');
    }
    if (operationId != _operationId) return;
    if (_stopRequestedOperationId == operationId) {
      await _finishStoppedResponse(
        assistantMessage,
        chat,
        operationId,
        restoreOnFailure: restoreOnFailure,
      );
      if (operationId == _operationId) _setSendingMessage(false);
      return;
    }

    Stream<ChatStreamEvent> stream;
    try {
      stream = _chatUseCase.sendMessages(
        messagesForRequest,
        chat,
        assistantMessage.id,
        toolIds: List<String>.from(toolIds),
        model: model,
      );
    } catch (error, stack) {
      stream = Stream<ChatStreamEvent>.error(error, stack);
    }

    await _processResponseStream(
      stream: stream,
      chat: chat,
      assistantMessage: assistantMessage,
      historyPrepared: historyPrepared,
      operationId: operationId,
      restoreOnFailure: restoreOnFailure,
    );
  }

  String _attachmentOnlyPrompt(List<ChatFile> attachments) {
    if (attachments.isEmpty) return '';
    final names = attachments
        .map((file) => file.name.trim())
        .where((name) => name.isNotEmpty)
        .toList(growable: false);
    if (names.isEmpty) return 'Please review the attached file(s).';
    return 'Please review the attached file(s): ${names.join(', ')}.';
  }

  Future<void> _processResponseStream({
    required Stream<ChatStreamEvent> stream,
    required Chat chat,
    required Message assistantMessage,
    required bool historyPrepared,
    required int operationId,
    Message? restoreOnFailure,
  }) async {
    final responseController =
        await _replaceResponseController(operationId: operationId);
    if (_isDisposed ||
        responseController == null ||
        operationId != _operationId) {
      return;
    }

    final responseCompleter = Completer<void>();
    late final StreamSubscription<ChatStreamEvent> responseSubscription;
    responseSubscription = stream.listen(
      (response) {
        if (operationId != _operationId || responseCompleter.isCompleted) {
          return;
        }
        try {
          if (response.cancelled) {
            stopGenerating();
            return;
          }
          if (response.error != null) throw Exception(response.error);
          if (response.quotaNotice case final quota?) {
            _rememberQuota(quota);
            _onError(ChatFailure.quotaReached(quota));
          }

          final status = response.status;
          final visibleStatus = status != null && !status.hidden;
          final firstUpdate =
              (visibleStatus && assistantMessage.statusHistory.isEmpty) ||
                  (response.hasContent && assistantMessage.content.isEmpty);
          if (visibleStatus) {
            assistantMessage.statusHistory.add(status);
          }

          if (response.hasSources) {
            assistantMessage.sources = ChatSource.merge(
              assistantMessage.sources,
              response.sources,
            );
          }

          if (response.hasContent) {
            if (response.replacesContent) {
              assistantMessage.content = response.content;
            } else {
              assistantMessage.content += response.content;
            }
            if (responseController.hasListener &&
                !responseController.isClosed) {
              responseController.add(
                Message(role: 'assistant', content: response.content),
              );
            }
          }
          if (response.quotaError case final quota?) throw quota;
          if (response.hasContent || response.hasSources || visibleStatus) {
            _scheduleStreamUpdate(operationId, immediate: firstUpdate);
          }
        } catch (error, stackTrace) {
          responseCompleter.completeError(error, stackTrace);
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!responseCompleter.isCompleted) {
          responseCompleter.completeError(error, stackTrace);
        }
      },
      onDone: () {
        if (!responseCompleter.isCompleted) responseCompleter.complete();
      },
      cancelOnError: true,
    );
    _activeResponseSubscription = responseSubscription;
    _activeResponseCompleter = responseCompleter;
    Future<void> cancelSubscription() async {
      if (!identical(_activeResponseSubscription, responseSubscription)) return;
      _activeResponseSubscription = null;
      await responseSubscription.cancel();
    }

    if (_stopRequestedOperationId == operationId) {
      responseCompleter.complete();
    }

    try {
      await responseCompleter.future;
      if (operationId != _operationId) return;

      if (_stopRequestedOperationId == operationId) {
        // Wait for remote task cancellation before saving our partial answer
        // to avoid racing the server's final save.
        await cancelSubscription();
        if (operationId != _operationId) return;
        await _finishStoppedResponse(
          assistantMessage,
          chat,
          operationId,
          restoreOnFailure: restoreOnFailure,
        );
        return;
      }

      if (assistantMessage.content.trim().isEmpty) {
        throw StateError('No response received from the chat service.');
      }

      assistantMessage
        ..thinkingElapsed = math.max(
          0,
          (DateTime.now().millisecondsSinceEpoch -
                  assistantMessage.timestamp) ~/
              1000,
        )
        ..isDone = true;
      chat.updatedAt = _nowTimestamp();
      _flushStreamUpdate(operationId);

      await _chatLimiter?.incrementChatCount();
      await _persistResponse(chat, operationId);
    } catch (error) {
      if (operationId != _operationId) return;
      if (error is ChatQuotaException) {
        assistantMessage
          ..quotaError = error
          ..isDone = true;
        _rememberQuota(error);
        if (restoreOnFailure != null) {
          _removeAssistantMessage(assistantMessage,
              restoreFrom: restoreOnFailure);
        }
        _flushStreamUpdate(operationId);
        _onError(ChatFailure.quotaReached(error));
        if (restoreOnFailure != null) {
          await cancelSubscription();
          await _persistResponse(chat, operationId, reportError: false);
        } else if (!historyPrepared || error.kind == ChatQuotaKind.queries) {
          // A failed pre-save cannot establish the turn's parent link, and
          // the query guard runs before the backend writes the quota error.
          await _persistResponse(chat, operationId, reportError: false);
        }
        return;
      }
      final hasPartialResponse = assistantMessage.content.trim().isNotEmpty;
      if (hasPartialResponse) {
        _markInterruptedResponse(assistantMessage);
      } else {
        _removeAssistantMessage(assistantMessage,
            restoreFrom: restoreOnFailure);
      }
      final reason =
          ChatErrorMapper.from(error, operation: ChatOperation.sendMessage);
      final failure =
          hasPartialResponse && reason.type != ChatErrorType.unauthorized
              ? ChatFailure.interrupted()
              : reason;
      _responseIssue = ChatResponseIssue(messages.last,
          failure: failure,
          restored: !hasPartialResponse && restoreOnFailure != null);
      _flushStreamUpdate(operationId);
      if (responseController.hasListener && !responseController.isClosed) {
        responseController.addError(error);
      }
      if (kDebugMode) debugPrint('response stream error: $error');
      _onError(failure);
      // Resolve the pre-saved placeholder, including on the very first turn.
      // Wait for server cleanup before writing the partial or restored path.
      await cancelSubscription();
      await _persistResponse(chat, operationId, reportError: false);
    } finally {
      if (identical(_activeResponseCompleter, responseCompleter)) {
        _activeResponseCompleter = null;
      }
      await cancelSubscription();
      if (!responseController.isClosed) await responseController.close();
      if (operationId == _operationId) {
        _setSendingMessage(false);
      }
    }
  }

  Future<void> _finishStoppedResponse(
    Message assistantMessage,
    Chat chat,
    int operationId, {
    Message? restoreOnFailure,
  }) async {
    final hasContent = assistantMessage.content.trim().isNotEmpty;
    if (hasContent) {
      assistantMessage
        ..statusHistory.add(
          const ToolStatus(
            action: 'response_stopped',
            description: 'Response stopped',
            done: true,
          ),
        )
        ..thinkingElapsed = math.max(
          0,
          (DateTime.now().millisecondsSinceEpoch -
                  assistantMessage.timestamp) ~/
              1000,
        )
        ..isDone = true;
      chat.updatedAt = _nowTimestamp();
    } else {
      _removeAssistantMessage(assistantMessage, restoreFrom: restoreOnFailure);
    }
    _responseIssue = ChatResponseIssue(messages.last,
        restored: !hasContent && restoreOnFailure != null);
    _flushStreamUpdate(operationId);

    if (hasContent) await _chatLimiter?.incrementChatCount();
    await _persistResponse(chat, operationId);
  }

  Future<void> _persistResponse(
    Chat chat,
    int operationId, {
    bool reportError = true,
  }) async {
    if (operationId != _operationId || messages.isEmpty) return;
    final snapshot = _historySnapshot();
    try {
      // This history update also saves the message and retains server-owned
      // execution state. A separate message edit would reset that state.
      await _persistHistory(snapshot, chat);
    } catch (error) {
      if (operationId != _operationId || !reportError) return;
      if (kDebugMode) debugPrint('persist response error: $error');
      _onError(
        ChatFailure.persistence(),
        retry: () => _persistResponse(chat, operationId),
      );
    }
  }

  void _rememberQuota(ChatQuotaException quota) {
    final resetAt = quota.resetAt;
    if (resetAt == null || !resetAt.isAfter(DateTime.now())) return;
    final previousReset = _activeQuota?.resetAt;
    if (previousReset == null || resetAt.isAfter(previousReset)) {
      _activeQuota = quota;
    }
  }

  bool _showActiveQuota() {
    final quota = _activeQuota;
    if (quota == null) return false;
    if (quota.resetAt?.isAfter(DateTime.now()) != true) {
      _activeQuota = null;
      return false;
    }
    _onError(ChatFailure.quotaReached(quota));
    return true;
  }

  void _removeAssistantMessage(Message assistantMessage,
      {Message? restoreFrom}) {
    messages.removeWhere((message) => message.id == assistantMessage.id);
    _allMessages.remove(assistantMessage.id);
    final parentId = assistantMessage.parentId;
    final parent = _allMessages[parentId];
    if (parent != null) {
      parent.childrenIds =
          parent.childrenIds.where((id) => id != assistantMessage.id).toList();
    }
    if (_preferredChildren[parentId] == assistantMessage.id) {
      _preferredChildren.remove(parentId);
    }
    _preferredChildren.remove(assistantMessage.id);
    if (restoreFrom != null) {
      _setActivePath(_pathTo(_preferredLeaf(restoreFrom).id));
      _preferredChildren.addAll(_choicesForPath(_messages));
    }
  }

  void _markInterruptedResponse(Message assistantMessage) {
    assistantMessage
      ..statusHistory.add(
        const ToolStatus(
          action: 'response_interrupted',
          description: 'Response interrupted',
          done: true,
        ),
      )
      ..isDone = true;
  }

  Future<StreamController<Message>?> _replaceResponseController({
    int? operationId,
  }) async {
    final previousController = threadResponseController;
    if (!previousController.isClosed) {
      await previousController.close();
    }
    if (operationId != null && operationId != _operationId) return null;

    final nextController = StreamController<Message>.broadcast();
    threadResponseController = nextController;
    return nextController;
  }

  void _scheduleStreamUpdate(int operationId, {required bool immediate}) {
    if (operationId != _operationId) return;
    if (immediate) {
      _streamUpdateTimer?.cancel();
      _responseUpdates.value++;
      return;
    }
    if (_streamUpdateTimer?.isActive == true) return;
    _streamUpdateTimer = Timer(_streamUpdateInterval, () {
      if (operationId != _operationId) return;
      _responseUpdates.value++;
    });
  }

  void _flushStreamUpdate(int operationId) {
    if (operationId != _operationId) return;
    _streamUpdateTimer?.cancel();
    _streamUpdateTimer = null;
    isFinalizingResponse = true;
    notifyListeners();
  }

  void _invalidateActiveOperation() {
    _operationId++;
    _responseIssue = null;
    _attempt = ChatResponseAttempt.initial;
    _admissionId++;
    _sendAdmissionInProgress = false;
    _isChangingBranch = false;
    _streamUpdateTimer?.cancel();
    _streamUpdateTimer = null;
    final completer = _activeResponseCompleter;
    if (completer != null && !completer.isCompleted) completer.complete();
    final subscription = _activeResponseSubscription;
    _activeResponseCompleter = null;
    _activeResponseSubscription = null;
    if (subscription != null) unawaited(subscription.cancel());
    isSendingMessage = false;
    isFinalizingResponse = false;
  }

  bool _isCurrentAdmission(int admission, int operation, int selection) =>
      !_isDisposed &&
      admission == _admissionId &&
      operation == _operationId &&
      selection == _selectionRevision;

  void _setSendingMessage(bool value,
      {ChatResponseAttempt attempt = ChatResponseAttempt.initial}) {
    if (isSendingMessage == value) return;
    if (value) _responseIssue = null;
    _attempt = attempt;
    isSendingMessage = value;
    isFinalizingResponse = false;
    if (!_isDisposed) notifyListeners();
  }

  bool isSubmittingFeedbackFor(Message message) {
    return _submittingFeedbackMessageIds.contains(message.id);
  }

  Future<bool> submitMessageFeedback({
    required Message message,
    required int goodBadRating,
    required int detailsRating,
    required List<String> reasons,
    String? comment,
    required int messageIndex,
  }) async {
    final chat = selectedChat;
    if (_isDisposed ||
        chat == null ||
        isChangingBranch ||
        _submittingFeedbackMessageIds.contains(message.id)) {
      return false;
    }
    final session = _historySession;
    final selection = _selectedChatRequestId;
    bool currentSelection() =>
        !_isDisposed &&
        session == _historySession &&
        selection == _selectedChatRequestId &&
        chat.id == selectedChat?.id;

    _submittingFeedbackMessageIds.add(message.id);
    isSubmittingFeedback = true;
    notifyListeners();

    try {
      final feedbackId = await _chatUseCase.submitMessageFeedback(
        chat: chat,
        message: message,
        goodBadRating: goodBadRating,
        detailsRating: detailsRating,
        reasons: reasons,
        comment: comment,
        messageIndex: messageIndex,
      );
      if (_isDisposed || session != _historySession) return false;
      await FeedbackIdCache.setFeedbackId(chat.id, message.id, feedbackId);
      if (!currentSelection()) return false;
      message
        ..feedbackId = feedbackId
        ..feedbackRating = goodBadRating
        ..feedbackDetailsRating = detailsRating
        ..feedbackReasons = List<String>.from(reasons)
        ..feedbackComment = comment;
      await _persistHistory(_historySnapshot(), chat);
      if (!currentSelection()) return false;
      notifyListeners();
      return true;
    } catch (error) {
      if (!currentSelection()) return false;
      if (kDebugMode) debugPrint('submitMessageFeedback error: $error');
      _onError(
        ChatErrorMapper.from(
          error,
          operation: ChatOperation.submitFeedback,
        ),
        retry: () async {
          if (!currentSelection()) return;
          await submitMessageFeedback(
            message: message,
            goodBadRating: goodBadRating,
            detailsRating: detailsRating,
            reasons: reasons,
            comment: comment,
            messageIndex: messageIndex,
          );
        },
      );
      return false;
    } finally {
      if (!_isDisposed && session == _historySession) {
        _submittingFeedbackMessageIds.remove(message.id);
        isSubmittingFeedback = _submittingFeedbackMessageIds.isNotEmpty;
        notifyListeners();
      }
    }
  }

  Future<void> reset() async {
    _invalidateActiveOperation();
    _historySession++;
    _pendingHistoryWrites.clear();
    _activeQuota = null;
    _selectedChatRequestId++;
    selectedChat = null;
    messages = <Message>[];
    isSendingMessage = false;
    isLoadingMessages = false;
    isSubmittingFeedback = false;
    _submittingFeedbackMessageIds.clear();
    await _replaceResponseController();
    notifyListeners();
  }

  int _nowTimestamp() =>
      DateTime.now().microsecondsSinceEpoch ~/
      Duration.microsecondsPerMillisecond;

  @override
  void dispose() {
    _isDisposed = true;
    _selectedChatRequestId++;
    _invalidateActiveOperation();
    _responseUpdates.dispose();
    if (!threadResponseController.isClosed) {
      threadResponseController.close();
    }
    super.dispose();
  }
}
