import 'dart:async';
import 'dart:math' as math;

import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_file.dart';
import 'package:domain/chat/entities/chat_model.dart';
import 'package:domain/chat/entities/chat_quota.dart';
import 'package:domain/chat/entities/chat_source.dart';
import 'package:domain/chat/entities/chat_stream_event.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter/foundation.dart';

import '../../../util/chat_limiter.dart';
import '../../../util/feedback_id_cache.dart';
import '../model/chat_error.dart';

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
    required ChatErrorCallback onError,
    required ChatScrollCallback onScrollRequested,
    ChatLimiter? chatLimiter,
  })  : _chatUseCase = chatUseCase,
        _onChatCreated = onChatCreated,
        _onError = onError,
        _onScrollRequested = onScrollRequested,
        _chatLimiter = chatLimiter;

  static const Duration _streamUpdateInterval = Duration(milliseconds: 40);

  final ChatUseCase _chatUseCase;
  final ChatCreatedCallback _onChatCreated;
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

  List<Message> messages = <Message>[];
  bool isSendingMessage = false;
  bool isLoadingMessages = false;
  bool isSubmittingFeedback = false;
  String? copyingMessageId;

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
      final loadedMessages = await _chatUseCase.fetchMessages(chat);
      if (_isDisposed || requestId != _selectedChatRequestId) return;

      for (final message in loadedMessages) {
        final cachedFeedbackId =
            FeedbackIdCache.getFeedbackId(chat.id, message.id);
        if (cachedFeedbackId != null) {
          message.feedbackId = cachedFeedbackId;
        }
      }
      messages = List<Message>.from(loadedMessages);
      final last = messages.lastOrNull;
      if (last != null &&
          last.role == 'assistant' &&
          last.quotaError == null &&
          !last.isDone &&
          last.content.isEmpty &&
          last.statusHistory.isEmpty) {
        // A pre-saved placeholder may be left behind after a disconnect.
        // The prompt and its attachments are already in the saved history.
        _removeAssistantMessage(last);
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
        retry: () => selectChat(chat),
      );
    } finally {
      if (!_isDisposed && requestId == _selectedChatRequestId) {
        isLoadingMessages = false;
        notifyListeners();
        _onScrollRequested(force: true);
      }
    }
  }

  Future<void> sendMessage({
    required String text,
    required List<ChatFile> attachments,
    required List<String> toolIds,
    ChatModel? model,
    VoidCallback? onMessageAccepted,
    bool Function()? isCurrentRequest,
  }) async {
    if (_isDisposed ||
        isSendingMessage ||
        isLoadingMessages ||
        _sendAdmissionInProgress ||
        isCurrentRequest?.call() == false) {
      return;
    }
    if (_showActiveQuota()) return;

    final admission = ++_admissionId;
    final operation = _operationId;
    final selection = _selectionRevision;
    bool currentAdmission() =>
        _isCurrentAdmission(admission, operation, selection) &&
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
        retry: () async {
          if (!currentAdmission()) return;
          await sendMessage(
            text: text,
            attachments: attachments,
            toolIds: toolIds,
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
    );

    final previous = messages.lastOrNull;
    if (previous?.quotaError != null && previous!.content.isEmpty) {
      _removeAssistantMessage(previous);
    }

    if (selectedChat != null && messages.isNotEmpty) {
      userMessage.parentId = messages.last.id;
      messages.last.childrenIds = <String>[userMessage.id];
    }
    messages.add(userMessage);
    _setSendingMessage(true);
    _onScrollRequested(force: true);

    try {
      if (selectedChat == null) {
        final newChat = await _chatUseCase.createChat(userMessage);
        if (operationId != _operationId || isCurrentRequest?.call() == false) {
          return;
        }
        _setSelectedChat(newChat, preserveOperation: true);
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
      );
    } catch (error) {
      if (operationId != _operationId || isCurrentRequest?.call() == false) {
        return;
      }
      if (kDebugMode) debugPrint('sendMessage error: $error');
      _setSendingMessage(false);
      _onError(
        ChatErrorMapper.from(
          error,
          operation: ChatOperation.sendMessage,
        ),
      );
    }
  }

  /// Whether the last assistant reply (or an unanswered last prompt) can be
  /// requested again.
  bool get canRegenerate {
    if (isSendingMessage ||
        isLoadingMessages ||
        selectedChat == null ||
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
    if (_isDisposed || !isSendingMessage) return;
    _stopRequestedOperationId = _operationId;
    final completer = _activeResponseCompleter;
    if (completer != null && !completer.isCompleted) completer.complete();
  }

  /// Replaces the last assistant reply with a freshly generated one, or
  /// answers the last user prompt if its reply was stopped or failed.
  Future<void> regenerateLastResponse({
    required List<String> toolIds,
    ChatModel? model,
  }) async {
    if (_isDisposed || !canRegenerate || _sendAdmissionInProgress) return;
    if (_showActiveQuota()) return;
    final chat = selectedChat!;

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
        selectedChat?.id != chat.id) {
      return;
    }

    if (messages.last.role == 'assistant') {
      messages.removeLast();
    }
    messages.last.childrenIds = <String>[];

    final operationId = ++_operationId;
    _setSendingMessage(true);
    _onScrollRequested(force: false);

    try {
      await _requestResponse(
        chat: chat,
        toolIds: toolIds,
        model: model,
        operationId: operationId,
      );
    } catch (error) {
      if (operationId != _operationId) return;
      if (kDebugMode) debugPrint('regenerate error: $error');
      _setSendingMessage(false);
      _onError(
        ChatErrorMapper.from(
          error,
          operation: ChatOperation.sendMessage,
        ),
        retry: () => regenerateLastResponse(toolIds: toolIds, model: model),
      );
    }
  }

  Future<void> _requestResponse({
    required Chat chat,
    required List<String> toolIds,
    required ChatModel? model,
    required int operationId,
  }) async {
    final messagesForRequest = List<Message>.from(messages);
    final assistantMessage = Message(role: 'assistant');
    if (model != null) {
      assistantMessage
        ..model = model.id
        ..modelName = model.name;
    }
    if (messages.isNotEmpty) {
      assistantMessage.parentId = messages.last.id;
      messages.last.childrenIds = <String>[assistantMessage.id];
    }
    messages.add(assistantMessage);
    chat.updatedAt = _nowTimestamp();
    notifyListeners();

    // The backend needs the new message's parent link before it can allocate
    // citation IDs or save failures on the correct turn.
    var historyPrepared = false;
    try {
      await _chatUseCase.persistMessages(List<Message>.from(messages), chat);
      historyPrepared = true;
    } catch (error) {
      // Keep chat usable on a transient history failure. The final save still
      // has a complete snapshot and exposes a retry if it also fails.
      if (kDebugMode) debugPrint('prepare chat history error: $error');
    }
    if (operationId != _operationId) return;
    if (_stopRequestedOperationId == operationId) {
      await _finishStoppedResponse(assistantMessage, chat, operationId);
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
            _stopRequestedOperationId = operationId;
            responseCompleter.complete();
            return;
          }
          if (response.error != null) throw Exception(response.error);
          if (response.quotaNotice case final quota?) {
            _rememberQuota(quota);
            _onError(ChatFailure.quotaReached(quota));
          }

          final status = response.status;
          if (status != null && !status.hidden) {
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
            if (!responseController.isClosed) {
              responseController.add(
                Message(role: 'assistant', content: response.content),
              );
            }
          }
          if (response.quotaError case final quota?) throw quota;
          _scheduleStreamUpdate(operationId);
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
    if (_stopRequestedOperationId == operationId) {
      responseCompleter.complete();
    }

    try {
      await responseCompleter.future;
      if (operationId != _operationId) return;

      if (_stopRequestedOperationId == operationId) {
        // Wait for remote task cancellation before saving our partial answer
        // to avoid racing the server's final save.
        await responseSubscription.cancel();
        if (operationId != _operationId) return;
        await _finishStoppedResponse(assistantMessage, chat, operationId);
        return;
      }

      if (assistantMessage.content.trim().isEmpty &&
          assistantMessage.statusHistory.isEmpty) {
        throw StateError('No response received from the chat service.');
      }

      await _chatLimiter?.incrementChatCount();
      if (operationId != _operationId) return;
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

      await _persistResponse(chat, operationId);
    } catch (error) {
      if (operationId != _operationId) return;
      if (error is ChatQuotaException) {
        assistantMessage
          ..quotaError = error
          ..isDone = true;
        _rememberQuota(error);
        _onError(ChatFailure.quotaReached(error));
        if (!historyPrepared || error.kind == ChatQuotaKind.queries) {
          // A failed pre-save cannot establish the turn's parent link, and
          // the query guard runs before the backend writes the quota error.
          await _persistResponse(chat, operationId, reportError: false);
        }
        return;
      }
      final hasPartialResponse = assistantMessage.content.trim().isNotEmpty ||
          assistantMessage.statusHistory.isNotEmpty;
      _handleInterruptedResponse(assistantMessage);
      if (!responseController.isClosed) {
        responseController.addError(error);
      }
      if (kDebugMode) debugPrint('response stream error: $error');
      _onError(
        hasPartialResponse
            ? ChatFailure.interrupted()
            : ChatErrorMapper.from(
                error,
                operation: ChatOperation.sendMessage,
              ),
      );
    } finally {
      if (identical(_activeResponseSubscription, responseSubscription)) {
        _activeResponseSubscription = null;
      }
      if (identical(_activeResponseCompleter, responseCompleter)) {
        _activeResponseCompleter = null;
      }
      await responseSubscription.cancel();
      if (!responseController.isClosed) await responseController.close();
      if (operationId == _operationId) {
        _flushStreamUpdate(operationId);
        _setSendingMessage(false);
      }
    }
  }

  Future<void> _finishStoppedResponse(
    Message assistantMessage,
    Chat chat,
    int operationId,
  ) async {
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
      _removeAssistantMessage(assistantMessage);
    }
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
    final snapshot = List<Message>.from(messages);
    try {
      // This history update also saves the message and retains server-owned
      // execution state. A separate message edit would reset that state.
      await _chatUseCase.persistMessages(snapshot, chat);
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

  void _removeAssistantMessage(Message assistantMessage) {
    messages.removeWhere((message) => message.id == assistantMessage.id);
    final parentId = assistantMessage.parentId;
    if (parentId == null) return;
    final parentIndex =
        messages.indexWhere((message) => message.id == parentId);
    if (parentIndex >= 0) messages[parentIndex].childrenIds = <String>[];
  }

  void _handleInterruptedResponse(Message assistantMessage) {
    if (assistantMessage.content.trim().isNotEmpty ||
        assistantMessage.statusHistory.isNotEmpty) {
      assistantMessage.statusHistory.add(
        const ToolStatus(
          action: 'response_interrupted',
          description: 'Response interrupted',
          done: true,
        ),
      );
      assistantMessage.isDone = true;
      return;
    }

    _removeAssistantMessage(assistantMessage);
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

  void _scheduleStreamUpdate(int operationId) {
    if (operationId != _operationId) return;
    if (_streamUpdateTimer?.isActive == true) return;
    _streamUpdateTimer = Timer(_streamUpdateInterval, () {
      if (operationId != _operationId) return;
      notifyListeners();
      _onScrollRequested(force: false);
    });
  }

  void _flushStreamUpdate(int operationId) {
    if (operationId != _operationId) return;
    _streamUpdateTimer?.cancel();
    _streamUpdateTimer = null;
    notifyListeners();
    _onScrollRequested(force: false);
  }

  void _invalidateActiveOperation() {
    _operationId++;
    _admissionId++;
    _sendAdmissionInProgress = false;
    _streamUpdateTimer?.cancel();
    _streamUpdateTimer = null;
    final completer = _activeResponseCompleter;
    if (completer != null && !completer.isCompleted) completer.complete();
    final subscription = _activeResponseSubscription;
    _activeResponseCompleter = null;
    _activeResponseSubscription = null;
    if (subscription != null) unawaited(subscription.cancel());
    isSendingMessage = false;
  }

  bool _isCurrentAdmission(int admission, int operation, int selection) =>
      !_isDisposed &&
      admission == _admissionId &&
      operation == _operationId &&
      selection == _selectionRevision;

  void _setSendingMessage(bool value) {
    if (isSendingMessage == value) return;
    isSendingMessage = value;
    if (!_isDisposed) notifyListeners();
  }

  bool isMessageCopying(Message message) => copyingMessageId == message.id;

  void setCopyingMessage(String? messageId) {
    if (_isDisposed) return;
    copyingMessageId = messageId;
    notifyListeners();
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
        _submittingFeedbackMessageIds.contains(message.id)) {
      return false;
    }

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
      if (_isDisposed) return false;
      message
        ..feedbackId = feedbackId
        ..feedbackRating = goodBadRating
        ..feedbackDetailsRating = detailsRating
        ..feedbackReasons = List<String>.from(reasons)
        ..feedbackComment = comment;
      await FeedbackIdCache.setFeedbackId(chat.id, message.id, feedbackId);
      await _chatUseCase.persistMessages(messages, chat);
      if (_isDisposed) return false;
      notifyListeners();
      return true;
    } catch (error) {
      if (_isDisposed) return false;
      if (kDebugMode) debugPrint('submitMessageFeedback error: $error');
      _onError(
        ChatErrorMapper.from(
          error,
          operation: ChatOperation.submitFeedback,
        ),
        retry: () async {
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
      _submittingFeedbackMessageIds.remove(message.id);
      isSubmittingFeedback = _submittingFeedbackMessageIds.isNotEmpty;
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<void> reset() async {
    _invalidateActiveOperation();
    _activeQuota = null;
    _selectedChatRequestId++;
    selectedChat = null;
    messages = <Message>[];
    isSendingMessage = false;
    isLoadingMessages = false;
    isSubmittingFeedback = false;
    copyingMessageId = null;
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
    if (!threadResponseController.isClosed) {
      threadResponseController.close();
    }
    super.dispose();
  }
}
