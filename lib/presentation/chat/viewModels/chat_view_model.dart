import 'dart:async';

import 'package:image_picker/image_picker.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/domain.dart';
import 'package:domain/auth/entities/user.dart';
import 'package:domain/auth/use_cases/auth_use_case.dart';
import 'package:domain/auth/use_cases/user_use_case.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/chat_attachment_controller.dart';
import '../controllers/chat_backup_discovery.dart';
import '../controllers/chat_collections.dart';
import '../controllers/chat_composer_controller.dart';
import '../controllers/chat_conversation_controller.dart';
import '../model/chat_citation.dart';
import '../model/chat_error.dart';
import '../model/chat_export_bundle.dart';
import '../model/chat_history_search.dart';
import '../model/chat_quote.dart';
import '../model/chat_response_issue.dart';
import '../../../util/chat_limiter.dart';

/// An opaque snapshot of the source question and the draft it may replace.
class ChatDraftReuseRequest {
  const ChatDraftReuseRequest._({
    required Object session,
    required int selection,
    required String chatId,
    required Message source,
    required String text,
    required ChatComposerTicket composer,
  })  : _session = session,
        _selection = selection,
        _chatId = chatId,
        _source = source,
        _text = text,
        _composer = composer;

  final Object _session;
  final int _selection;
  final String _chatId;
  final Message _source;
  final String _text;
  final ChatComposerTicket _composer;

  bool get replacesDraft => _composer.value.text.isNotEmpty;
}

/// Identifies all leading quotes, or one of them, even if the caret moves.
class ChatDraftQuoteRemoval {
  const ChatDraftQuoteRemoval._(
      this._session, this._selection, this._draft, this._ranges);

  final Object _session;
  final int _selection;
  final ChatComposerTicket _draft;
  final List<({int start, int end})> _ranges;

  int get count => _ranges.length;

  String textAt(int index) {
    final range = _ranges[index];
    return chatQuoteBody(_draft.value.text.substring(range.start, range.end));
  }

  /// Keep the original draft ticket, including for identical quotations.
  ChatDraftQuoteRemoval only(int index) =>
      ChatDraftQuoteRemoval._(_session, _selection, _draft, [_ranges[index]]);
}

/// One temporary snapshot for undoing a draft clear or quote removal.
class ChatDraftClearUndo {
  const ChatDraftClearUndo._(
    this._session,
    this._selection,
    this._chatId,
    this._original,
    this._cleared,
    this.removedQuote,
  );

  final Object _session;
  final int _selection;
  final String? _chatId;
  final ChatComposerTicket _original;
  final ChatComposerTicket _cleared;
  final bool removedQuote;
}

/// A starting question and the exact unsent draft it is allowed to replace.
class ChatSuggestedDraftRequest {
  const ChatSuggestedDraftRequest._(
    this._session,
    this._selection,
    this._index,
    this._source,
    this._text,
    this._composer,
  );

  final Object _session;
  final int _selection;
  final int _index;
  final String _source;
  final String _text;
  final ChatComposerTicket _composer;

  bool get replacesDraft => _composer.value.text.isNotEmpty;
}

enum ChatMessageCopyStatus { copying, copied, failed }

/// Clipboard writes can outlive the active account, branch or message text.
class _MessageCopy {
  _MessageCopy(ChatViewModel model, this.message, this.index)
      : session = model.chatSessionKey,
        selection = model.chatSelectionRevision,
        text = message.content;

  final Object session;
  final int selection;
  final Message message;
  final int index;
  final String text;
  ChatMessageCopyStatus status = ChatMessageCopyStatus.copying;
  Timer? reset;

  bool isCurrent(ChatViewModel model) =>
      !model.isDisposed &&
      model.isLoggedIn &&
      !model.isLoadingMessages &&
      session == model.chatSessionKey &&
      selection == model.chatSelectionRevision &&
      index < model.messages.length &&
      identical(model.messages[index], message) &&
      text == message.content;
}

enum ChatHistoryAction { archive, restore, delete }

class ChatViewModel extends ChangeNotifier {
  /// Matches backend: skip = (page - 1) * 60, limit 60 when page is set.
  static const int chatListPageSize = 60;
  static const int suggestedQuestionCount = 5;
  static const String _nonAdminDefaultModelId = ChatModel.defaultModelId;
  static const String _fallbackDefaultModelId = 'gpt-4.1';
  static const List<String> _fallbackDefaultQuestions = [
    'What are the main differences between carbon-fiber and glass-fiber composites?',
    "How do I estimate a unidirectional composite's longitudinal Young's modulus using the rule of mixtures?",
    'What causes delamination in composite laminates, and how can it be prevented?',
    'How do fiber orientation and stacking sequence affect laminate performance?',
    'Which CompositesAI calculator should I use for my composite analysis?',
  ];

  final ChatUseCase _chatUseCase;
  final AuthUseCase _authUseCase;
  final UserUseCase _userUserCase;
  late final ChatConversationController _conversation;
  late final ChatAttachmentController _attachments;
  final _composer = ChatComposerController();
  final _collections = ChatCollections();
  Future<void>? _loadingCollections;
  Object? _collectionSession;
  final _backup = ChatBackupDiscovery();
  final _shareRequests = <(Object, String), Future<String>>{};
  Object? _composerSessionKey;
  final _disposalNotifier = ValueNotifier(false);
  int _composerReplacementRevision = 0;
  ChatDraftClearUndo? _draftClearUndo;

  bool get isDisposed => _isDisposed;
  ValueListenable<bool> get disposalListenable => _disposalNotifier;
  int get composerReplacementRevision => _composerReplacementRevision;

  bool isLoggedIn = false;
  User? user;

  final ScrollController scrollController = ScrollController();

  /// Sidebar chat history list (separate from message [scrollController]).
  final ScrollController chatListScrollController = ScrollController();

  bool isLoadingChats = false;
  bool isLoadingChatFilters = false;
  bool isLoadingTools = false;

  /// Appending next page for GET /chats/?page=n (infinite scroll).
  bool isLoadingMoreChats = false;

  /// After first page: false if last page had [chatListPageSize] items (may have more).
  bool allChatsLoaded = true;
  int _nextChatListPage = 2;
  int _chatListRevision = 0;

  List<Chat> chats = [];
  List<Chat> pinnedChats = [];
  List<Chat> filteredChats = [];
  List<Chat> archivedChats = [];
  List<ChatFolder> chatFolders = [];
  List<ChatTool> tools = [];
  List<ChatModel> models = [];
  ChatModel? selectedModel;
  String chatSearchQuery = '';
  ChatFolder? selectedChatFolder;
  bool showingArchivedChats = false;
  int _chatFilterRequestId = 0;
  // Pin and archive are server toggles. Reserve a row until reconciliation
  // completes so repeated taps cannot silently reverse a successful change.
  final _pendingHistoryToggles = <(Object, String)>{};
  final _uncertainArchives = <(Object, String)>{};
  Object? _archiveUndoSession;
  Set<String> _archiveUndoIds = {};

  bool get canUndoChatArchive =>
      !_isDisposed &&
      isLoggedIn &&
      _archiveUndoSession == chatSessionKey &&
      _archiveUndoIds.any((id) => !isOrganizingChat(id));

  // An older list response may finish after a completed history mutation.
  // Keep only IDs and revisions for the current session, never message text.
  int _historyRevision = 0;
  final _changedAt = <String, int>{};

  List<Chat> _freshHistory(List<Chat> rows, int revision) =>
      revision == _historyRevision
          ? rows
          : rows.where((row) => (_changedAt[row.id] ?? 0) <= revision).toList();

  final _pendingFolderNames = <(Object, String)>{};
  int _folderRevision = 0;

  bool isOrganizingChat(String id) =>
      !_isDisposed && _pendingHistoryToggles.contains((chatSessionKey, id));

  bool canOrganizeChat(Chat chat) =>
      !_isDisposed &&
      isLoggedIn &&
      !isOrganizingChat(chat.id) &&
      _canChangeArchive(chat, archived: true);

  /// Pinned, recent and nested summaries may overlap. Explicit folder IDs
  /// take precedence over the folder that supplied a partial summary.
  Map<String, String> get chatFolderMembership {
    final membership = <String, String>{};
    void include(Chat chat, [String? fallback]) {
      if (chat.id.isEmpty) return;
      final id = chat.folderId;
      if (id != null && id.isNotEmpty) {
        membership[chat.id] = id;
      } else if (fallback != null) {
        membership.putIfAbsent(chat.id, () => fallback);
      }
    }

    for (final folder in chatFolders) {
      for (final member in folder.chats) {
        include(member, folder.id);
      }
    }
    final active = selectedChatFolder;
    if (active != null && !isLoadingChatFilters) {
      for (final member in filteredChats) {
        include(member, active.id);
      }
    }
    for (final chat in chats.followedBy(pinnedChats)) {
      include(chat);
    }
    return membership;
  }

  String? chatFolderId(Chat chat, {Map<String, String>? membership}) =>
      chat.folderId?.isNotEmpty == true
          ? chat.folderId
          : (membership ?? chatFolderMembership)[chat.id];

  Set<String> selectedToolIds = <String>{};
  ChatConfiguration _chatConfiguration = const ChatConfiguration(
    defaultModelIds: [_fallbackDefaultModelId],
    defaultPrompts: _fallbackDefaultQuestions,
  );
  ChatErrorNotice? _activeError;
  AsyncCallback? _activeErrorRetry;
  int _nextErrorId = 0;
  bool _isDisposed = false;
  int _authRequestId = 0;
  int _sessionGeneration = 0;
  String? _sessionOwner;

  final assistantId = "asst_pxUDI3A9Q8afCqT9cqgUkWQP";

  List<String> defaultQuestions = List.of(_fallbackDefaultQuestions);

  ChatViewModel({
    required ChatUseCase chatUseCase,
    required AuthUseCase authUseCase,
    required UserUseCase userUserCase,
    ChatLimiter? chatLimiter,
  })  : _chatUseCase = chatUseCase,
        _authUseCase = authUseCase,
        _userUserCase = userUserCase {
    _conversation = ChatConversationController(
      chatUseCase: chatUseCase,
      onChatCreated: updateNewChat,
      onChatBranched: (chat) => _updateNewChat(chat, adoptDraft: false),
      onError: _reportError,
      onScrollRequested: ({required force}) => scrollToBottom(force: force),
      chatLimiter: chatLimiter,
    )..addListener(_forwardConversationChange);
    _attachments = ChatAttachmentController(
      chatUseCase: chatUseCase,
      canUseChat: () => isLoggedIn,
      onError: _reportError,
    )..addListener(_forwardAttachmentChange);
    chatListScrollController.addListener(_onChatListScroll);
    _collections.addListener(_onCollectionsChanged);
    _composerSessionKey = chatSessionKey;
    _composer.textController.addListener(_onComposerDraftEdited);
  }

  bool get isSendingMessage => _conversation.isSendingMessage;
  bool get hasUnsentPrompt => _conversation.hasUnsentPrompt;
  ChatResponseAttempt get responseAttempt => _conversation.responseAttempt;
  ChatResponseIssue? get responseIssue => _conversation.responseIssue;
  bool get isStoppingResponse => _conversation.isStoppingResponse;
  bool get isFinalizingResponse => _conversation.isFinalizingResponse;
  Listenable get responseUpdates => _conversation.responseUpdates;
  bool get isLoadingMessages => _conversation.isLoadingMessages;
  bool get isChangingBranch => _conversation.isChangingBranch;
  bool get isSubmittingFeedback => _conversation.isSubmittingFeedback;
  Chat? get selectedChat => _conversation.selectedChat;
  set selectedChat(Chat? value) {
    if (_isDisposed) return;
    _syncComposerSession();
    if (selectedChat?.id != value?.id) _draftClearUndo = null;
    _conversation.selectedChat = value;
    _rememberChat(value);
    _composer.selectChat(value?.id);
  }

  /// Value equality is stable within the same account/session, including for
  /// test fakes that assign public authentication fields directly.
  Object get chatSessionKey =>
      (_sessionGeneration, isLoggedIn, _userIdentity(user));

  /// Invalidates UI scoped to a selection even after a switch away and back.
  int get chatSelectionRevision => _conversation.selectionRevision;

  TextEditingController get composerTextController {
    if (!_isDisposed) _syncComposerState();
    return _composer.textController;
  }

  Listenable get draftChanges => _composer.draftChanges;

  /// Only load local organization when history is actually used.
  ChatCollections get chatCollections {
    if (!_isDisposed && _collectionSession != chatSessionKey) {
      _collectionSession = chatSessionKey;
      _loadingCollections =
          _collections.bind(isLoggedIn ? _userIdentity(user) : null);
    }
    return _collections;
  }

  void _onCollectionsChanged() {
    if (_isDisposed || _collectionSession != chatSessionKey) return;
    _refreshLocalSearch();
    notifyListeners();
  }

  bool hasDraft(String? chatId) =>
      !_isDisposed &&
      isLoggedIn &&
      _composerSessionKey == chatSessionKey &&
      _composer.hasDraft(chatId);

  void _syncComposerSession() {
    final key = chatSessionKey;
    if (_composerSessionKey == key) return;
    _composerSessionKey = key;
    _draftClearUndo = null;
    _composer.clear();
  }

  void _syncComposerState() {
    _syncComposerSession();
    _composer.selectChat(selectedChat?.id);
  }

  bool get canClearComposerDraft =>
      !_isDisposed &&
      isLoggedIn &&
      !isSendingMessage &&
      !isLoadingMessages &&
      _composerSessionKey == chatSessionKey &&
      _composer.textController.text.isNotEmpty;

  void _onComposerDraftEdited() {
    final undo = _draftClearUndo;
    if (undo != null && !isDraftClearUndoCurrent(undo)) _draftClearUndo = null;
  }

  bool get _canEditQuote {
    final composing = _composer.textController.value.composing;
    return !isChangingBranch && (!composing.isValid || composing.isCollapsed);
  }

  ChatDraftQuoteRemoval? prepareQuoteRemoval() {
    if (!canClearComposerDraft || !_canEditQuote) return null;
    final ranges = chatQuoteRanges(_composer.textController.text);
    if (ranges.isEmpty) return null;
    return ChatDraftQuoteRemoval._(
        chatSessionKey, chatSelectionRevision, _composer.takeTicket(), ranges);
  }

  bool isQuoteRemovalCurrent(ChatDraftQuoteRemoval quote) =>
      canClearComposerDraft &&
      _canEditQuote &&
      chatSessionKey == quote._session &&
      chatSelectionRevision == quote._selection &&
      _composer.isCurrent(quote._draft);

  ChatDraftClearUndo? clearComposerDraft() => _clearDraft();

  ChatDraftClearUndo? removeComposerQuote(ChatDraftQuoteRemoval quote) =>
      _clearDraft(quote: quote);

  ChatDraftClearUndo? _clearDraft({ChatDraftQuoteRemoval? quote}) {
    if (!canClearComposerDraft) return null;
    _syncComposerState();
    if (quote != null && !isQuoteRemovalCurrent(quote)) return null;
    final session = chatSessionKey;
    final selection = chatSelectionRevision;
    final chatId = selectedChat?.id;
    final original = _composer.takeTicket();
    _draftClearUndo = null;
    _composerReplacementRevision++;
    if (quote == null) {
      if (!_composer.replaceIfCurrent(original, '')) return null;
    } else {
      final start = quote._ranges.first.start;
      final end = quote._ranges.last.end;
      final reply = original.value.text.replaceRange(start, end, '');
      final range = original.value.selection;
      int shift(int offset) => offset - (offset - start).clamp(0, end - start);
      final value = TextEditingValue(
        text: reply,
        selection: range.copyWith(
          baseOffset: shift(range.baseOffset),
          extentOffset: shift(range.extentOffset),
        ),
      );
      if (!_composer.replaceValueIfCurrent(original, value)) return null;
    }
    if (_isDisposed ||
        chatSessionKey != session ||
        chatSelectionRevision != selection ||
        selectedChat?.id != chatId) {
      return null;
    }
    final undo = ChatDraftClearUndo._(
      session,
      selection,
      chatId,
      original,
      _composer.takeTicket(),
      quote != null,
    );
    _draftClearUndo = undo;
    notifyListeners();
    return isDraftClearUndoCurrent(undo) ? undo : null;
  }

  bool isDraftClearUndoCurrent(ChatDraftClearUndo undo) =>
      !_isDisposed &&
      identical(_draftClearUndo, undo) &&
      isLoggedIn &&
      !isSendingMessage &&
      !isLoadingMessages &&
      (!undo.removedQuote || _canEditQuote) &&
      chatSessionKey == undo._session &&
      chatSelectionRevision == undo._selection &&
      selectedChat?.id == undo._chatId &&
      _composerSessionKey == chatSessionKey &&
      _composer.isCurrent(undo._cleared);

  bool undoClearComposerDraft(ChatDraftClearUndo undo) {
    if (!isDraftClearUndoCurrent(undo)) return false;
    _draftClearUndo = null;
    _composerReplacementRevision++;
    if (!_composer.restoreIfCurrent(undo._cleared, undo._original)) {
      return false;
    }
    notifyListeners();
    return true;
  }

  void discardDraftClearUndo(ChatDraftClearUndo undo) {
    if (identical(_draftClearUndo, undo)) _draftClearUndo = null;
  }

  bool canUseMessageAsDraft(Message message) =>
      !_isDisposed &&
      isLoggedIn &&
      !isSendingMessage &&
      !isLoadingMessages &&
      selectedChat != null &&
      message.role == 'user' &&
      message.content.trim().isNotEmpty &&
      messages.any((current) => identical(current, message));

  ChatDraftReuseRequest? prepareMessageAsDraft(Message message) {
    if (!canUseMessageAsDraft(message)) return null;
    _syncComposerState();
    return ChatDraftReuseRequest._(
      session: chatSessionKey,
      selection: _conversation.selectionRevision,
      chatId: selectedChat!.id,
      source: message,
      text: message.content,
      composer: _composer.takeTicket(),
    );
  }

  bool isDraftReuseCurrent(ChatDraftReuseRequest request) =>
      canUseMessageAsDraft(request._source) &&
      chatSessionKey == request._session &&
      selectedChat?.id == request._chatId &&
      _conversation.selectionRevision == request._selection &&
      request._source.content == request._text &&
      _composer.isCurrent(request._composer);

  bool applyMessageAsDraft(ChatDraftReuseRequest request) {
    if (!isDraftReuseCurrent(request)) return false;
    // Retire pending voice results before publishing the replacement text.
    _composerReplacementRevision++;
    if (!_composer.replaceIfCurrent(request._composer, request._text)) {
      return false;
    }
    notifyListeners();
    return true;
  }

  bool get canDraftReply =>
      !_isDisposed &&
      isLoggedIn &&
      selectedChat != null &&
      !isLoadingMessages &&
      !isSendingMessage &&
      !isChangingBranch;

  bool get canQuoteReply => canDraftReply && _canEditQuote;

  /// Keep the quotation separate from the user's own question, including when
  /// it spans multiple paragraphs. The draft stays editable until Send.
  bool quoteAnswer(String selection) {
    if (!canQuoteReply || selection.trim().isEmpty) return false;
    return _editReplyDraft((draft) => _withQuote(draft, selection));
  }

  TextEditingValue _withQuote(TextEditingValue draft, String source) {
    final prefix = '${chatBlockquote(source)}\n\n';
    // A second source may already have been placed above this quotation.
    if (chatQuoteRanges(draft.text).any((range) =>
        draft.text.substring(range.start, range.end).replaceAll('\r\n', '\n') ==
        prefix)) {
      return draft;
    }
    return TextEditingValue(
      text: '$prefix${draft.text}',
      selection: draft.selection.isValid
          ? draft.selection.copyWith(
              baseOffset: prefix.length + draft.selection.baseOffset,
              extentOffset: prefix.length + draft.selection.extentOffset,
            )
          : TextSelection.collapsed(offset: prefix.length + draft.text.length),
    );
  }

  /// Earlier answers need explicit context. Apply both parts in one edit so
  /// listeners, calculator evidence and pending attachments see one draft.
  bool draftFollowUp(String question, {String? source}) {
    final text = question.trim();
    if (!canQuoteReply || text.isEmpty || source?.trim().isEmpty == true) {
      return false;
    }
    return _editReplyDraft((draft) {
      final value = source == null ? draft : _withQuote(draft, source);
      final existing = value.text;
      final body = existing.substring(chatDraftQuoteLength(existing));
      if (body.split(RegExp(r'\r?\n')).any((line) => line.trim() == text)) {
        return value;
      }
      final separator = existing.isEmpty || existing.endsWith('\n\n')
          ? ''
          : existing.endsWith('\n')
              ? '\n'
              : '\n\n';
      final next = '$existing$separator$text';
      return TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
    });
  }

  /// Add source context to the latest draft in the active conversation.
  bool appendCitationToDraft({
    required String question,
    required String passage,
  }) {
    if (question.trim().isEmpty || passage.trim().isEmpty) return false;
    return _editReplyDraft((draft) {
      final hasDraft = draft.text.trim().isNotEmpty;
      final prefix = hasDraft ? draft.text : question;
      return TextEditingValue(
        text: '$prefix\n\n$passage',
        selection: hasDraft
            ? draft.selection
            : TextSelection.collapsed(offset: question.length),
      );
    });
  }

  bool _editReplyDraft(TextEditingValue Function(TextEditingValue) edit) {
    if (!canDraftReply) return false;
    final session = chatSessionKey;
    final selection = chatSelectionRevision;
    _syncComposerState();
    if (!canDraftReply ||
        chatSessionKey != session ||
        chatSelectionRevision != selection) {
      return false;
    }
    final ticket = _composer.takeTicket();
    final replacement = edit(ticket.value);
    if (replacement == ticket.value) return true;
    _composerReplacementRevision++;
    _draftClearUndo = null;
    if (!_composer.replaceValueIfCurrent(ticket, replacement)) return false;
    notifyListeners();
    return true;
  }

  /// Custom workspace prompts keep their own wording instead of receiving an
  /// unrelated engineering category when the server changes their order.
  int? suggestedQuestionTaskIndex(int index) {
    if (index < 0 || index >= defaultQuestions.length) return null;
    final task = _fallbackDefaultQuestions.indexOf(defaultQuestions[index]);
    return task < 0 ? null : task;
  }

  bool _canPrepareSuggestion(int index) =>
      !_isDisposed &&
      isLoggedIn &&
      !isSendingMessage &&
      !isLoadingMessages &&
      selectedChat == null &&
      index >= 0 &&
      index < defaultQuestions.length &&
      defaultQuestions[index].trim().isNotEmpty;

  ChatSuggestedDraftRequest? prepareSuggestedDraft(
    int index, {
    String? displayedText,
  }) {
    if (!_canPrepareSuggestion(index)) return null;
    _syncComposerState();
    return ChatSuggestedDraftRequest._(
      chatSessionKey,
      _conversation.selectionRevision,
      index,
      defaultQuestions[index],
      displayedText ?? defaultQuestions[index],
      _composer.takeTicket(),
    );
  }

  bool isSuggestedDraftCurrent(ChatSuggestedDraftRequest request) =>
      _canPrepareSuggestion(request._index) &&
      chatSessionKey == request._session &&
      _conversation.selectionRevision == request._selection &&
      defaultQuestions[request._index] == request._source &&
      _composer.isCurrent(request._composer);

  bool applySuggestedDraft(ChatSuggestedDraftRequest request) {
    if (!isSuggestedDraftCurrent(request)) return false;
    // Invalidate pending recognition before publishing a deliberate replacement.
    _composerReplacementRevision++;
    _draftClearUndo = null;
    if (!_composer.replaceIfCurrent(request._composer, request._text)) {
      return false;
    }
    notifyListeners();
    return true;
  }

  bool get canDraftCalculatorExplanation =>
      !_isDisposed &&
      isLoggedIn &&
      !isSendingMessage &&
      !isLoadingMessages &&
      !isUploadingFile;

  /// Stage the calculation in New chat without creating a server conversation.
  bool draftCalculatorExplanation(
    String text, {
    String calculatorReportText = '',
    List<ChatCalculatorQuantity> calculatorQuantities = const [],
  }) {
    if (!canDraftCalculatorExplanation || text.trim().isEmpty) return false;
    final session = chatSessionKey;
    if (selectedChat != null) _conversation.startNewChat();
    if (!canDraftCalculatorExplanation ||
        chatSessionKey != session ||
        selectedChat != null) {
      return false;
    }
    _syncComposerState();
    final ticket = _composer.takeTicket();
    final existing = ticket.value.text;
    final draft = existing.trim().isEmpty ? text : '$existing\n\n$text';
    _composerReplacementRevision++;
    _draftClearUndo = null;
    if (!_composer.replaceIfCurrent(
      ticket,
      draft,
      calculatorReportText: calculatorReportText,
      calculatorQuantities: calculatorQuantities,
    )) {
      return false;
    }
    notifyListeners();
    return true;
  }

  List<Message> get messages => _conversation.messages;
  set messages(List<Message> value) => _conversation.messages = value;
  StreamController<Message> get threadResponseController =>
      _conversation.threadResponseController;
  bool get isLoadingKnowledge => _attachments.isLoadingKnowledge;
  bool get isUploadingFile => _attachments.isUploadingFile;
  List<ChatKnowledge> get knowledgeBases => _attachments.knowledgeBases;
  List<ChatFile> get pendingFiles => _attachments.pendingFiles;
  List<String> get uploadingFileNames => _attachments.uploadingFileNames;
  List<FailedChatAttachment> get failedUploads => _attachments.failedUploads;
  Map<String, Uint8List> get pendingImageBytes =>
      _attachments.imagePreviewBytes;
  ChatErrorNotice? get activeError => _activeError;
  String? get errorMessage => _activeError?.message;

  void _forwardConversationChange() {
    _rememberChat(selectedChat);
    notifyListeners();
  }

  void _forwardAttachmentChange() => notifyListeners();

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      if (_messageCopy?.isCurrent(this) == false) _clearMessageCopy();
      _syncComposerState();
      _onComposerDraftEdited();
      super.notifyListeners();
    }
  }

  void _reportError(
    ChatFailure failure, {
    AsyncCallback? retry,
  }) {
    if (_isDisposed) return;
    if (failure.type == ChatErrorType.unauthorized) {
      // A confirmed expired session must not leave private data available to
      // the next account. Reset synchronously before publishing the notice.
      unawaited(clearChatStateOnLogout());
      retry = null;
    }
    final current = _activeError;
    if (failure.operation != ChatOperation.sendMessage &&
        current?.failure.type == failure.type &&
        current?.failure.operation == failure.operation &&
        current?.message == failure.message) {
      _activeErrorRetry = retry ?? _activeErrorRetry;
      return;
    }

    _activeErrorRetry = retry;
    _activeError = ChatErrorNotice(
      id: ++_nextErrorId,
      failure: failure,
      hasRetry: retry != null,
    );
    notifyListeners();
  }

  void clearErrorMessage(String displayedMessage) {
    final error = _activeError;
    if (error == null || error.message != displayedMessage) return;
    dismissError(error.id);
  }

  void dismissError(int errorId) {
    if (_activeError?.id != errorId) return;
    _activeError = null;
    _activeErrorRetry = null;
    notifyListeners();
  }

  Future<void> retryError(int errorId) async {
    if (_isDisposed) return;
    final notice = _activeError;
    final retry = _activeErrorRetry;
    if (notice?.id != errorId || retry == null) return;

    _activeError = null;
    _activeErrorRetry = null;
    notifyListeners();
    try {
      await retry();
    } catch (error) {
      _reportError(
        ChatErrorMapper.from(
          error,
          operation: notice!.failure.operation,
          fallbackMessage: notice.message,
        ),
        retry: retry,
      );
    }
  }

  void _onChatListScroll() {
    if (!chatListScrollController.hasClients) return;
    final pos = chatListScrollController.position;
    if (pos.pixels < pos.maxScrollExtent - 120) return;
    loadMoreChats();
  }

  Future<void> fetchAuthSessionNew() async {
    await _refreshAuthSession();
  }

  bool _isCurrentSession(int generation) =>
      !_isDisposed && generation == _sessionGeneration;

  bool _isCurrentAuthRequest(int requestId) =>
      !_isDisposed && requestId == _authRequestId;

  Future<bool> _refreshAuthSession() async {
    final requestId = ++_authRequestId;
    try {
      final hasSession = await _authUseCase.isLoggedIn();
      if (!_isCurrentAuthRequest(requestId)) return false;
      if (!hasSession) {
        await clearChatStateOnLogout();
        return false;
      }
      return await _fetchAuthenticatedUser(requestId);
    } catch (error) {
      if (!_isCurrentAuthRequest(requestId)) return false;
      _reportError(
        ChatErrorMapper.from(error, operation: ChatOperation.authenticate),
        retry: _retryAuthentication,
      );
      return false;
    } finally {
      notifyListeners();
    }
  }

  Future<void> fetchUser() async {
    await _fetchAuthenticatedUser(++_authRequestId);
  }

  Future<bool> _fetchAuthenticatedUser(int requestId) async {
    try {
      final authenticatedUser = await _userUserCase.fetchMe();
      if (!_isCurrentAuthRequest(requestId)) return false;
      final owner = _userIdentity(authenticatedUser);
      final previousOwner = _sessionOwner ?? _userIdentity(user);
      if (previousOwner != null && previousOwner != owner) {
        await _clearPrivateChatState();
        if (!_isCurrentAuthRequest(requestId)) return false;
      }
      user = authenticatedUser;
      _sessionOwner = owner;
      isLoggedIn = true;
      if (_activeError?.failure.operation == ChatOperation.authenticate ||
          _activeError?.failure.type == ChatErrorType.unauthorized) {
        _activeError = null;
        _activeErrorRetry = null;
      }
      return true;
    } catch (error) {
      if (!_isCurrentAuthRequest(requestId)) return false;
      // Network or server failures do not prove that a valid session ended.
      _reportError(
        ChatErrorMapper.from(error, operation: ChatOperation.authenticate),
        retry: _retryAuthentication,
      );
      return false;
    } finally {
      notifyListeners();
    }
  }

  Future<void> _retryAuthentication() async {
    final requestId = _authRequestId + 1;
    final verified = await _refreshAuthSession();
    // Preserving an existing user after a timeout is not fresh verification.
    // A newer login/logout also supersedes this retry before hydration starts.
    if (!verified || !isLoggedIn || !_isCurrentAuthRequest(requestId)) return;
    await Future.wait([fetchChats(), fetchTools()]);
  }

  static String? _userIdentity(User? value) {
    if (value == null) return null;
    final id = value.id?.trim();
    if (id != null && id.isNotEmpty) return 'id:$id';
    final email = value.email.trim().toLowerCase();
    if (email.isNotEmpty) return 'email:$email';
    final username = value.username?.trim();
    return username == null || username.isEmpty ? null : 'name:$username';
  }

  @override
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _shareRequests.clear();
    _clearMessageCopy();
    _draftClearUndo = null;
    _disposalNotifier.value = true;
    _disposalNotifier.dispose();
    _composer.textController.removeListener(_onComposerDraftEdited);
    _composer.dispose();
    _collections.dispose();
    chatListScrollController.removeListener(_onChatListScroll);
    _conversation.removeListener(_forwardConversationChange);
    _attachments.removeListener(_forwardAttachmentChange);
    _conversation.dispose();
    _attachments.dispose();
    chatListScrollController.dispose();
    scrollController.dispose();
    super.dispose();
  }

  /// Pull-to-refresh / init: GET /chats/?page=1 (replace list) + GET /chats/pinned.
  Future<void> fetchChats() async {
    final session = chatSessionKey;
    await _loadChatLists(showLoading: true);
    if (_isDisposed || session != chatSessionKey) return;
    await refreshChatOrganization();
  }

  /// Refresh the source of the visible drawer rows without resetting its filter.
  Future<void> refreshChatHistory() {
    if (showingArchivedChats) return showArchivedChats();
    if (selectedChatFolder != null) return _refreshFolderRows();
    return fetchChats();
  }

  Future<void> fetchTools() async {
    if (!isLoggedIn) return;
    final generation = _sessionGeneration;

    isLoadingTools = true;
    notifyListeners();
    try {
      try {
        final configuration = await _chatUseCase.fetchChatConfiguration();
        if (!_isCurrentSession(generation)) return;
        _chatConfiguration = configuration;
      } catch (e) {
        if (!_isCurrentSession(generation)) return;
        final failure =
            ChatErrorMapper.from(e, operation: ChatOperation.loadTools);
        if (failure.type == ChatErrorType.unauthorized) {
          _reportError(failure);
          return;
        }
        _chatConfiguration = const ChatConfiguration(
          defaultModelIds: [_fallbackDefaultModelId],
          defaultPrompts: _fallbackDefaultQuestions,
        );
        if (kDebugMode) {
          debugPrint('fetchChatConfiguration error: $e');
        }
      }

      final toolsFuture = _chatUseCase.fetchTools();
      final modelsFuture = _chatUseCase.fetchModels();
      final loadedTools = await toolsFuture;
      final loadedModels = await modelsFuture;
      if (!_isCurrentSession(generation)) return;
      tools = loadedTools;
      models = loadedModels;
      selectedModel = _selectChatModel(
        models,
        preferredModelIds: isAdmin
            ? _chatConfiguration.defaultModelIds
            : const [_nonAdminDefaultModelId],
        requirePreferredModel: !isAdmin,
      );
      _updateDefaultQuestions();

      final availableIds = tools.map((tool) => tool.id).toSet();
      selectedToolIds = selectedModel?.toolIds
              .where((toolId) => availableIds.contains(toolId))
              .toSet() ??
          <String>{};
      if (kDebugMode) {
        debugPrint(
          'fetchTools: available=${tools.length} '
          'model=${selectedModel?.id} '
          'modelToolIds=${selectedModel?.toolIds ?? []} '
          'selectedToolIds=$selectedToolIds',
        );
      }
    } catch (e) {
      if (!_isCurrentSession(generation)) return;
      if (kDebugMode) {
        debugPrint('fetchTools error: $e');
      }
      tools = [];
      models = [];
      selectedModel = null;
      selectedToolIds = <String>{};
      _reportError(
        ChatErrorMapper.from(
          e,
          operation: ChatOperation.loadTools,
        ),
        retry: fetchTools,
      );
    } finally {
      if (_isCurrentSession(generation)) {
        isLoadingTools = false;
        notifyListeners();
      }
    }
  }

  Future<void> fetchKnowledgeBases() async {
    await _attachments.fetchKnowledgeBases();
  }

  ChatModel _selectChatModel(
    List<ChatModel> models, {
    required List<String> preferredModelIds,
    bool requirePreferredModel = false,
  }) {
    if (models.isEmpty) {
      final fallbackId = preferredModelIds.isNotEmpty
          ? preferredModelIds.first
          : _fallbackDefaultModelId;
      return ChatModel.fallback(id: fallbackId, name: fallbackId);
    }

    for (final modelId in preferredModelIds) {
      for (final model in models) {
        if (model.id == modelId) return model;
      }
    }
    if (requirePreferredModel && preferredModelIds.isNotEmpty) {
      return ChatModel.fallback(
        id: preferredModelIds.first,
        name: 'CompositesAI',
      );
    }
    return models.first;
  }

  void _updateDefaultQuestions() {
    final configuredQuestions =
        selectedModel?.suggestionPrompts ?? _chatConfiguration.defaultPrompts;
    final questions = <String>[];
    final normalizedQuestions = <String>{};

    for (final question in [
      ...configuredQuestions,
      ..._fallbackDefaultQuestions,
    ]) {
      final trimmedQuestion = question.trim();
      if (trimmedQuestion.isEmpty ||
          !normalizedQuestions.add(trimmedQuestion.toLowerCase())) {
        continue;
      }
      questions.add(trimmedQuestion);
      if (questions.length == suggestedQuestionCount) break;
    }

    defaultQuestions = questions;
  }

  bool get shouldShowModelSelector =>
      user?.isAdmin == true && (isLoadingTools || models.isNotEmpty);

  bool get isAdmin => user?.isAdmin == true;

  bool get canSelectModels => user?.isAdmin == true && models.isNotEmpty;

  void selectModel(ChatModel model) {
    selectedModel = model;
    final availableIds = tools.map((tool) => tool.id).toSet();
    selectedToolIds =
        model.toolIds.where((toolId) => availableIds.contains(toolId)).toSet();
    _updateDefaultQuestions();
    notifyListeners();
  }

  Future<void> pickAndUploadFiles() async {
    await _attachments.pickAndUploadFiles();
  }

  Future<void> pickAndUploadImages(ImageSource source) async {
    await _attachments.pickAndUploadImages(source);
  }

  Future<void> retryAttachmentUpload(FailedChatAttachment failure) async {
    if (isSendingMessage) return;
    await _attachments.retryUpload(failure);
  }

  void removeFailedUpload(FailedChatAttachment failure) {
    _attachments.removeFailedUpload(failure);
  }

  void clearPendingFiles() {
    _attachments.clearPendingFiles();
  }

  void removePendingFile(ChatFile file) {
    _attachments.removePendingFile(file);
  }

  void toggleKnowledgeCollection(ChatKnowledge knowledge) {
    _attachments.toggleKnowledgeCollection(knowledge);
  }

  void toggleKnowledgeFile(ChatFile file) {
    _attachments.toggleKnowledgeFile(file);
  }

  bool isKnowledgeSelected(String id) {
    return _attachments.isKnowledgeSelected(id);
  }

  /// GET /chats/{chatId}/pinned — use when you need server truth for Pin vs Unpin.
  Future<bool> fetchChatPinned(String chatId) {
    return _chatUseCase.fetchChatPinned(chatId);
  }

  bool get canSearchOlderChats =>
      isLoggedIn &&
      !allChatsLoaded &&
      chatSearchQuery.trim().isNotEmpty &&
      selectedChatFolder == null &&
      !showingArchivedChats;

  /// Scrolling never fetches pages while a filter is active.
  Future<void> loadMoreChats() => _appendChatPage(searching: false);

  /// Only an explicit action extends a local title search, one page at a time.
  Future<void> searchOlderChats() => _appendChatPage(searching: true);

  Future<void> _appendChatPage({required bool searching}) async {
    if (_isDisposed || !isLoggedIn) return;
    if (searching ? !canSearchOlderChats : hasActiveChatFilter) return;
    if (allChatsLoaded || isLoadingMoreChats || isLoadingChats) return;
    final session = chatSessionKey;
    final revision = _chatListRevision;
    final before = _historyRevision;
    bool current() =>
        !_isDisposed &&
        session == chatSessionKey &&
        revision == _chatListRevision;

    isLoadingMoreChats = true;
    notifyListeners();
    try {
      final list = await _chatUseCase.fetchChats(page: _nextChatListPage);
      if (!current()) return;
      if (kDebugMode) {
        debugPrint(
            'loadMoreChats: page $_nextChatListPage returned ${list.length} chats');
      }
      if (list.isEmpty) {
        allChatsLoaded = true;
      } else {
        final existingIds = chats.map((c) => c.id).toSet();
        for (final c in _freshHistory(list, before)) {
          if (!existingIds.contains(c.id)) {
            chats.add(c);
            existingIds.add(c.id);
          }
        }
        if (list.length < chatListPageSize) {
          allChatsLoaded = true;
        } else {
          _nextChatListPage++;
        }
      }
    } catch (e) {
      if (!current()) return;
      if (kDebugMode) {
        debugPrint('loadMoreChats error: $e');
      }
      _reportError(
        ChatErrorMapper.from(
          e,
          operation: ChatOperation.loadMoreChats,
        ),
        retry: searching ? searchOlderChats : loadMoreChats,
      );
    } finally {
      if (current()) {
        isLoadingMoreChats = false;
        _refreshLocalSearch();
        notifyListeners();
      }
    }
  }

  bool get hasActiveChatFilter =>
      chatSearchQuery.trim().isNotEmpty ||
      selectedChatFolder != null ||
      showingArchivedChats;

  String get activeChatFilterLabel {
    if (chatSearchQuery.trim().isNotEmpty) {
      return 'Search "${chatSearchQuery.trim()}"';
    }
    if (selectedChatFolder != null) return selectedChatFolder!.name;
    if (showingArchivedChats) return 'Archived';
    return 'Chats';
  }

  Future<void> refreshChatOrganization() => _loadFolders();

  Future<void> _loadFolders({
    Map<String, Chat> moved = const {},
    String? destination,
  }) async {
    if (_isDisposed || !isLoggedIn) return;
    final session = chatSessionKey;
    final revision = ++_folderRevision;
    final before = _historyRevision;
    bool current() =>
        !_isDisposed &&
        session == chatSessionKey &&
        revision == _folderRevision;
    try {
      final fetched = await _chatUseCase.fetchFolders();
      final folders = before == _historyRevision
          ? fetched
          : [
              for (final folder in fetched)
                ChatFolder(
                    id: folder.id,
                    name: folder.name,
                    parentId: folder.parentId,
                    isExpanded: folder.isExpanded,
                    chats: _freshHistory(folder.chats, before)),
            ];
      if (!current()) return;
      if (moved.isEmpty) {
        _setChatFolders(folders);
      } else {
        _applyFolderMembership(folders, moved, destination);
      }
    } catch (e) {
      if (!current()) return;
      if (kDebugMode) {
        debugPrint('refreshChatOrganization error: $e');
      }
      final failure =
          ChatErrorMapper.from(e, operation: ChatOperation.loadFilters);
      if (failure.type == ChatErrorType.unauthorized) _reportError(failure);
    } finally {
      if (current()) notifyListeners();
    }
  }

  Future<void> searchChatHistory(String query) async {
    final trimmed = query.trim();
    _chatFilterRequestId++;
    chatSearchQuery = trimmed;
    selectedChatFolder = null;
    showingArchivedChats = false;
    isLoadingChatFilters = false;
    if (trimmed.isEmpty) {
      filteredChats = [];
      notifyListeners();
      return;
    }

    filteredChats = _localSearchChats(trimmed);
    notifyListeners();
  }

  Future<void> filterChatsByFolder(ChatFolder folder) async {
    final requestId = ++_chatFilterRequestId;
    final session = chatSessionKey;
    bool current() =>
        !_isDisposed &&
        session == chatSessionKey &&
        requestId == _chatFilterRequestId;
    chatSearchQuery = '';
    selectedChatFolder = folder;
    showingArchivedChats = false;
    final before = _historyRevision;
    isLoadingChatFilters = true;
    notifyListeners();
    try {
      final chats = await _chatUseCase.fetchChatsByFolder(folder.id);
      if (!current()) return;
      filteredChats = _freshHistory(chats, before);
    } catch (e) {
      if (!current()) return;
      if (kDebugMode) debugPrint('filterChatsByFolder error: $e');
      _reportError(
        ChatErrorMapper.from(
          e,
          operation: ChatOperation.loadFilters,
          fallbackMessage: 'Folder chats could not be loaded.',
        ),
        retry: () async {
          if (current()) {
            await filterChatsByFolder(folder);
          }
        },
      );
      filteredChats = [];
    } finally {
      if (current()) {
        isLoadingChatFilters = false;
        notifyListeners();
      }
    }
  }

  Future<void> showArchivedChats() async {
    final requestId = ++_chatFilterRequestId;
    final session = chatSessionKey;
    bool current() =>
        !_isDisposed &&
        session == chatSessionKey &&
        requestId == _chatFilterRequestId;
    chatSearchQuery = '';
    selectedChatFolder = null;
    showingArchivedChats = true;
    final before = _historyRevision;
    isLoadingChatFilters = true;
    notifyListeners();
    try {
      final chats = await _chatUseCase.fetchArchivedChats();
      if (!current()) return;
      archivedChats = _freshHistory(chats, before);
      filteredChats = archivedChats;
    } catch (e) {
      if (!current()) return;
      if (kDebugMode) debugPrint('showArchivedChats error: $e');
      _reportError(
        ChatErrorMapper.from(
          e,
          operation: ChatOperation.loadFilters,
          fallbackMessage: 'Archived chats could not be loaded.',
        ),
        retry: () async {
          if (current()) await showArchivedChats();
        },
      );
      filteredChats = [];
    } finally {
      if (current()) {
        isLoadingChatFilters = false;
        notifyListeners();
      }
    }
  }

  void clearChatFilters() {
    _chatFilterRequestId++;
    isLoadingChatFilters = false;
    chatSearchQuery = '';
    selectedChatFolder = null;
    showingArchivedChats = false;
    filteredChats = [];
    notifyListeners();
  }

  void _refreshLocalSearch() {
    if (chatSearchQuery.isNotEmpty) {
      filteredChats = _localSearchChats(chatSearchQuery);
    }
  }

  void _setChatFolders(List<ChatFolder> folders) {
    chatFolders = folders;
    final selected = selectedChatFolder;
    if (selected != null) {
      selectedChatFolder =
          folders.where((folder) => folder.id == selected.id).firstOrNull ??
              selected;
    }
    _refreshLocalSearch();
  }

  ChatHistoryIndex get historyIndex =>
      ChatHistoryIndex(pinnedChats, chats, chatFolders,
          membership: chatFolderMembership);

  List<Chat> _localSearchChats(String query) {
    final index = historyIndex;
    return ChatHistoryQuery(query).search(index.byId.values,
        folderOf: index.folderOf, labelsFor: chatCollections.labelsFor);
  }

  // Keep only IDs in memory. Resolve fresh titles and membership when opening
  // the switcher so hidden, archived or unloaded rows cannot reappear.
  final _recentChatIds = <String>[];
  Object? _recentSession;

  void _rememberChat(Chat? chat) {
    if (!isLoggedIn ||
        chat == null ||
        chat.id.isEmpty ||
        (showingArchivedChats &&
            archivedChats.any((row) => row.id == chat.id))) {
      return;
    }
    if (_recentSession != chatSessionKey) {
      _recentChatIds.clear();
      _recentSession = chatSessionKey;
    }
    if (_recentChatIds.firstOrNull == chat.id) return;
    _recentChatIds.remove(chat.id);
    _recentChatIds.insert(0, chat.id);
    if (_recentChatIds.length > 9) _recentChatIds.removeLast();
  }

  Iterable<String> get recentChatIds =>
      !_isDisposed && isLoggedIn && _recentSession == chatSessionKey
          ? _recentChatIds.where((id) => id != selectedChat?.id)
          : const <String>[];

  Future<void> _loadChatLists({
    required bool showLoading,
    bool preserveLoaded = false,
  }) async {
    final session = chatSessionKey;
    final revision = ++_chatListRevision;
    final before = _historyRevision;
    bool current() =>
        !_isDisposed &&
        session == chatSessionKey &&
        revision == _chatListRevision;

    final previouslyComplete = allChatsLoaded;
    isLoadingMoreChats = false;
    if (showLoading) {
      isLoadingChats = true;
      notifyListeners();
    }
    allChatsLoaded = true;
    try {
      final fetched = await _chatUseCase.fetchChats(page: 1);
      final list = _freshHistory(fetched, before);
      if (!current()) return;
      if (kDebugMode) {
        debugPrint('fetchChats page=1: API returned ${list.length} chats');
      }
      if (preserveLoaded) {
        // A pin can shift page boundaries. Keep loaded search results and
        // re-read the partially covered page when the user next pages down.
        final seen = list.map((row) => row.id).toSet();
        chats = [...list, ...chats.where((row) => seen.add(row.id))];
        allChatsLoaded =
            previouslyComplete || fetched.length < chatListPageSize;
      } else {
        chats = List.of(list);
        allChatsLoaded = fetched.length < chatListPageSize;
        _nextChatListPage = 2;
      }
    } catch (e) {
      if (!current()) return;
      if (kDebugMode) {
        debugPrint('fetchChats error: $e');
      }
      if (!preserveLoaded) chats = [];
      allChatsLoaded = !preserveLoaded || previouslyComplete;
      _reportError(
        ChatErrorMapper.from(
          e,
          operation: ChatOperation.loadChats,
        ),
        retry: fetchChats,
      );
    }
    if (!current()) return;
    try {
      final pinned = await _chatUseCase.fetchPinnedChats();
      if (!current()) return;
      pinnedChats = _freshHistory(pinned, before);
      if (kDebugMode) {
        debugPrint(
            'fetchPinnedChats: API returned ${pinnedChats.length} pinned');
      }
    } catch (e) {
      if (!current()) return;
      if (kDebugMode) {
        debugPrint('fetchPinnedChats error: $e');
      }
      if (!preserveLoaded) pinnedChats = [];
      _reportError(
        ChatErrorMapper.from(
          e,
          operation: ChatOperation.loadChats,
          fallbackMessage: 'Pinned chats could not be loaded.',
        ),
        retry: fetchChats,
      );
    } finally {
      if (current()) {
        if (preserveLoaded) {
          final pins = pinnedChats.map((row) => row.id).toSet();
          chats = chats.where((row) => !pins.contains(row.id)).toList();
          _nextChatListPage = (1 + chats.length ~/ chatListPageSize)
              .clamp(2, _nextChatListPage);
        }
        // A background refresh can supersede a foreground refresh.
        isLoadingChats = false;
        _refreshLocalSearch();
        notifyListeners();
      }
    }
  }

  Future<void> updateNewChat(Chat newChat) =>
      _updateNewChat(newChat, adoptDraft: true);

  Future<void> _updateNewChat(Chat newChat, {required bool adoptDraft}) async {
    final generation = _sessionGeneration;
    final selection = _conversation.selectionRevision;
    if (selectedChat?.id != newChat.id) return;
    _syncComposerSession();
    if (adoptDraft) {
      _composer.adoptNewChat(newChat.id);
      // The original send may have requested a scroll while the welcome
      // screen was still waiting for this conversation to be created.
      scrollToBottom(force: true);
    } else {
      _composer.selectChat(newChat.id);
    }
    await fetchChats();
    if (!_isCurrentSession(generation) ||
        _conversation.selectionRevision != selection ||
        selectedChat?.id != newChat.id) {
      return;
    }
    final index = chats.indexWhere((chat) => chat.id == newChat.id);
    if (index >= 0) {
      selectedChat = chats[index];
    } else {
      chats.insert(0, newChat);
      _refreshLocalSearch();
      selectedChat = newChat;
      notifyListeners();
    }
  }

  void onTapNewChat() {
    _conversation.startNewChat();
  }

  Future<void> deleteChat(Chat chat) async {
    await _writeHistory([chat],
        action: ChatHistoryAction.delete, directDelete: true);
  }

  Future<void> updateChatTitle(Chat chat, String newTitle) async {
    final generation = _sessionGeneration;
    try {
      final updated = await _chatUseCase.updateChatTitle(chat, newTitle);
      if (!_isCurrentSession(generation)) return;
      _updateChatRows(chat.id, replacement: updated);
      if (selectedChat?.id == chat.id) selectedChat = updated;
      notifyListeners();
    } catch (e) {
      if (!_isCurrentSession(generation)) return;
      if (kDebugMode) debugPrint('Update error: $e');
      _reportError(
        ChatErrorMapper.from(
          e,
          operation: ChatOperation.updateChat,
          fallbackMessage: 'The chat could not be renamed. Please try again.',
        ),
      );
    }
  }

  /// POST /chats/{id}/pin toggles. Bulk actions request a specific end state
  /// so a mixed selection never inadvertently unpins an existing pin.
  Future<Set<String>> setChatsPinned(List<Chat> targets,
          {required bool pinned}) =>
      _organizeChats(targets, pinned: pinned);

  Future<void> togglePin(Chat chat) async {
    await _organizeChats(
      [chat],
      pinned: !pinnedChats.any((row) => row.id == chat.id),
      single: true,
    );
  }

  Future<Set<String>> moveChatsToFolder(List<Chat> targets, String? folderId) =>
      _organizeChats(targets, folderId: folderId);

  Future<void> moveChatToFolder(Chat chat, String? folderId) async {
    await _organizeChats([chat], folderId: folderId, single: true);
  }

  /// Pins, moves and archives share reservations because moving a chat also
  /// unpins it. Recheck queued rows before each write, then reconcile once.
  Future<Set<String>> _organizeChats(
    List<Chat> targets, {
    bool? pinned,
    String? folderId,
    bool single = false,
  }) async {
    if (_isDisposed || !isLoggedIn) return const <String>{};
    final session = chatSessionKey;
    bool current() => !_isDisposed && session == chatSessionKey;
    bool eligible(Chat chat, {Map<String, String>? membership}) {
      // A single pin request may come from the open conversation before its
      // initial history page arrives. Bulk actions require loaded rows.
      final loading = single &&
          pinned != null &&
          isLoadingChats &&
          !hasActiveChatFilter &&
          chats.isEmpty &&
          pinnedChats.isEmpty;
      if (chat.id.isEmpty ||
          (!loading && !_canChangeArchive(chat, archived: true))) {
        return false;
      }
      if (pinned != null) {
        return pinnedChats.any((row) => row.id == chat.id) != pinned;
      }
      if (folderId != null &&
          (folderId.isEmpty ||
              (!single && !chatFolders.any((f) => f.id == folderId)))) {
        return false;
      }
      return chatFolderId(chat, membership: membership) != folderId;
    }

    final membership = pinned == null ? chatFolderMembership : null;
    final queue = [
      for (final chat in targets)
        if (eligible(chat, membership: membership) &&
            _pendingHistoryToggles.add((session, chat.id)))
          chat,
    ];
    if (queue.isEmpty) return const <String>{};
    final changed = <String, Chat>{};
    notifyListeners();
    try {
      for (final chat in queue) {
        if (!current()) return const <String>{};
        if (!eligible(chat)) continue;
        try {
          // A 204 move mutates its argument. Keep it detached from the live
          // list until the request still belongs to the same account.
          final updated = pinned == null
              ? await _chatUseCase.updateChatFolder(
                  Chat(
                    id: chat.id,
                    title: chat.title,
                    folderId: chat.folderId,
                    createdAt: chat.createdAt,
                    updatedAt: chat.updatedAt,
                  ),
                  folderId,
                )
              : await _chatUseCase.togglePin(chat);
          if (!current()) return const <String>{};
          if (updated.id.isNotEmpty && updated.id != chat.id) {
            throw const FormatException('Unexpected chat in update response.');
          }
          if (pinned == null) {
            changed[chat.id] = Chat(
              id: chat.id,
              title: updated.title.isEmpty ? chat.title : updated.title,
              createdAt:
                  updated.createdAt == 0 ? chat.createdAt : updated.createdAt,
              updatedAt:
                  updated.updatedAt == 0 ? chat.updatedAt : updated.updatedAt,
              folderId: folderId,
            );
          } else {
            changed[chat.id] = updated.id.isEmpty ? chat : updated;
          }
        } catch (error) {
          if (!current()) return const <String>{};
          _reportError(ChatErrorMapper.from(
            error,
            operation: ChatOperation.updateChat,
            fallbackMessage: pinned == null
                ? 'The chat could not be moved. Please try again.'
                : 'The pin status could not be changed. Refresh and try again.',
          ));
        }
      }
      if (!current() || changed.isEmpty) return const <String>{};
      if (pinned == null) {
        // Keep confirmed moves visible even when the folder API only
        // supplies a partial preview, or its refresh fails altogether.
        pinnedChats =
            pinnedChats.where((row) => !changed.containsKey(row.id)).toList();
        _applyFolderMembership(chatFolders, changed, folderId);
        if (selectedChat != null && changed.containsKey(selectedChat!.id)) {
          selectedChat = changed[selectedChat!.id];
        }
        await _refreshFolderRows(moved: changed, destination: folderId);
      } else {
        // Keep a usable local partition if either follow-up GET fails.
        pinnedChats = [
          if (pinned) ...changed.values,
          ...pinnedChats.where((row) => !changed.containsKey(row.id)),
        ];
        chats = [
          if (!pinned) ...changed.values,
          ...chats.where((row) => !changed.containsKey(row.id)),
        ];
        _refreshLocalSearch();
        await _loadChatLists(showLoading: false, preserveLoaded: true);
        if (current() &&
            (chatFolders.isNotEmpty || selectedChatFolder != null)) {
          await _refreshFolderRows();
        }
      }
      return current() ? changed.keys.toSet() : const <String>{};
    } finally {
      for (final chat in queue) {
        _pendingHistoryToggles.remove((session, chat.id));
      }
      if (current()) notifyListeners();
    }
  }

  Future<void> archiveChat(Chat chat) async {
    await setChatsArchived([chat], archived: true);
  }

  Future<void> restoreChat(Chat chat) async {
    await setChatsArchived([chat], archived: false);
  }

  // An ID by itself is not proof of the current state of a server toggle.
  // A refreshed summary or a row from the opposite tab must not be used.
  bool _canChangeArchive(Chat chat, {required bool archived}) {
    if (chat.id.isEmpty ||
        isLoadingChatFilters ||
        showingArchivedChats == archived) {
      return false;
    }
    bool contains(List<Chat> rows) => rows.any((row) => identical(row, chat));
    if (hasActiveChatFilter) return contains(filteredChats);
    return contains(pinnedChats) ||
        contains(chats) ||
        chatFolders.any((folder) => contains(folder.chats));
  }

  /// Compatibility entry point for callers that only need a count.
  Future<int> setChatsArchived(
    List<Chat> targets, {
    required bool archived,
  }) async =>
      (await changeChatHistory(targets,
              action: archived
                  ? ChatHistoryAction.archive
                  : ChatHistoryAction.restore))
          .length;

  /// Each unique ID consumes one progress step. Stopping leaves any current
  /// request to finish and prevents submission of the remaining requests.
  Future<Set<String>> changeChatHistory(
    List<Chat> targets, {
    required ChatHistoryAction action,
    void Function(int processed, int succeeded)? onProgress,
    bool Function()? shouldStop,
  }) =>
      _writeHistory(targets,
          action: action, onProgress: onProgress, shouldStop: shouldStop);

  /// Only this session's latest successful archive can be undone. The server
  /// endpoint toggles state, so resolve the IDs against a fresh archive first.
  Future<Set<String>> undoChatArchive(
    Set<String> ids, {
    void Function(int processed, int succeeded)? onProgress,
    bool Function()? shouldStop,
  }) =>
      _writeHistory(const [],
          action: ChatHistoryAction.restore,
          undo: ids,
          onProgress: onProgress,
          shouldStop: shouldStop);

  Future<bool> _sendHistoryAction(
      Chat chat, ChatHistoryAction action, Object session) async {
    try {
      if (action == ChatHistoryAction.delete) {
        await _chatUseCase.deleteChat(chat);
      } else {
        final updated = await _chatUseCase.archiveChat(chat);
        if (updated.id != chat.id) {
          throw const FormatException('Unexpected chat in archive response.');
        }
      }
      return true;
    } catch (error) {
      if (_isDisposed || session != chatSessionKey) return false;
      if (action != ChatHistoryAction.delete) {
        _uncertainArchives.add((session, chat.id));
      }
      _reportError(ChatErrorMapper.from(
        error,
        operation: ChatOperation.updateChat,
        fallbackMessage: switch (action) {
          ChatHistoryAction.delete =>
            'The chat could not be deleted. Please try again.',
          ChatHistoryAction.archive =>
            'The chat could not be archived. Please try again.',
          ChatHistoryAction.restore =>
            'The chat could not be restored. Please try again.',
        },
      ));
      return false;
    }
  }

  void _commitHistoryAction(String id, ChatHistoryAction action) {
    _uncertainArchives.remove((chatSessionKey, id));
    _changedAt[id] = ++_historyRevision;
    if (action != ChatHistoryAction.archive) _archiveUndoIds.remove(id);
    if (action == ChatHistoryAction.restore) {
      archivedChats = archivedChats.where((row) => row.id != id).toList();
      if (showingArchivedChats) {
        filteredChats = filteredChats.where((row) => row.id != id).toList();
      }
    } else {
      if (action == ChatHistoryAction.delete) _composer.removeChat(id);
      _recentChatIds.remove(id);
      _updateChatRows(id);
      if (selectedChat?.id == id) {
        onTapNewChat();
        return;
      }
    }
    notifyListeners();
  }

  /// Refresh each live source once. Keep older loaded results even if a
  /// restored chat shifts pagination or a follow-up read fails.
  Future<void> _reloadAfterRestore(Iterable<Chat> restored) async {
    final session = chatSessionKey;
    final listRequest = _chatListRevision + 1;
    final folders = _folderRevision;
    bool current() =>
        !_isDisposed &&
        session == chatSessionKey &&
        listRequest == _chatListRevision;
    await _loadChatLists(showLoading: false, preserveLoaded: true);
    if (!current() || _folderRevision != folders) return;
    await _refreshFolderRows();
    if (!current() || _folderRevision != folders + 1) return;
    // A newer refresh owns the result, including any intentionally absent IDs.
    final known = {
      ...historyIndex.byId.keys,
      ...archivedChats.map((row) => row.id)
    };
    chats = [...chats, ...restored.where((row) => !known.contains(row.id))];
    _refreshLocalSearch();
  }

  Future<Set<String>> _writeHistory(
    List<Chat> targets, {
    required ChatHistoryAction action,
    Set<String>? undo,
    bool directDelete = false,
    void Function(int processed, int succeeded)? onProgress,
    bool Function()? shouldStop,
  }) async {
    if (_isDisposed || !isLoggedIn) return const {};
    final session = chatSessionKey;
    final scope = _chatFilterRequestId;
    final archive = action == ChatHistoryAction.archive;
    final deleting = action == ChatHistoryAction.delete;
    final restore = action == ChatHistoryAction.restore;
    final fromArchive = showingArchivedChats;
    final receipt = _archiveUndoIds;
    bool current() => !_isDisposed && session == chatSessionKey;
    bool canWrite(Chat chat) {
      if (undo != null) {
        return _archiveUndoSession == session &&
            identical(_archiveUndoIds, receipt) &&
            receipt.contains(chat.id);
      }
      if (scope != _chatFilterRequestId ||
          fromArchive != showingArchivedChats) {
        return false;
      }
      // The composer can discard an open chat before its history page loads.
      if (directDelete &&
          !hasActiveChatFilter &&
          (identical(selectedChat, chat) || hasDraft(chat.id)) &&
          !historyIndex.byId.containsKey(chat.id)) {
        return true;
      }
      return _canChangeArchive(chat,
          archived: deleting ? !fromArchive : archive);
    }

    // Reserve the whole batch synchronously, including while Undo checks the
    // archive. Prefer a still-current snapshot if an ID is present twice.
    final ids = (undo ?? targets.map((chat) => chat.id))
        .where((id) => id.isNotEmpty)
        .toSet();
    final rows = {
      for (final chat in targets)
        if (canWrite(chat)) chat.id: chat,
    };
    final reserved = <String>{
      for (final id in ids)
        if ((undo == null
                ? rows.containsKey(id)
                : _archiveUndoSession == session && receipt.contains(id)) &&
            _pendingHistoryToggles.add((session, id)))
          id,
    };
    final changed = <String, Chat>{};
    final verify = {
      for (final id in reserved)
        if (undo != null ||
            (!deleting && _uncertainArchives.contains((session, id))))
          id,
    };
    try {
      if (reserved.isNotEmpty) notifyListeners();
      if (!current() || shouldStop?.call() == true) return const {};
      // A timeout may have occurred *after* a successful server toggle. A
      // retry must verify the current state before posting another toggle.
      Map<String, Chat>? serverArchived;
      bool archiveChangedElsewhere = false;
      if (verify.isNotEmpty) {
        try {
          final snapshot = await _chatUseCase.fetchArchivedChats();
          if (!current()) return const {};
          serverArchived = {for (final chat in snapshot) chat.id: chat};
          if (undo != null && identical(receipt, _archiveUndoIds)) {
            rows.addAll(serverArchived);
            for (final id in verify.where((id) => !rows.containsKey(id))) {
              // It may have been restored or deleted on another device.
              // Remove the stale archive row, but never invent a live row.
              archiveChangedElsewhere = true;
              _commitHistoryAction(id, ChatHistoryAction.restore);
              if (!current()) return const {};
            }
          }
        } catch (error) {
          if (!current()) return const {};
          _reportError(ChatErrorMapper.from(error,
              operation: ChatOperation.loadFilters,
              fallbackMessage:
                  'The archive could not be verified. Please try again.'));
        }
      }

      var processed = 0;
      for (final id in ids) {
        if (!current()) return const {};
        if (shouldStop?.call() == true) break;
        final chat = rows[id];
        if (reserved.contains(id) &&
            chat != null &&
            canWrite(chat) &&
            (!verify.contains(id) || serverArchived != null)) {
          final confirmed = verify.contains(id) &&
              undo == null &&
              serverArchived!.containsKey(id) == archive;
          final success =
              confirmed || await _sendHistoryAction(chat, action, session);
          if (!current()) return const {};
          if (success) {
            changed[id] = chat;
            _commitHistoryAction(id, action);
            if (deleting && current()) await chatCollections.removeChat(id);
          }
        }
        if (!current()) return const {};
        onProgress?.call(++processed, changed.length);
      }

      if (!current()) return const {};
      if (archive && changed.isNotEmpty) {
        _archiveUndoSession = session;
        _archiveUndoIds = changed.keys.toSet();
        if (showingArchivedChats) await showArchivedChats();
      }
      if (restore && (changed.isNotEmpty || archiveChangedElsewhere)) {
        await _reloadAfterRestore(changed.values);
      }
      return current() ? changed.keys.toSet() : const {};
    } finally {
      for (final id in reserved) {
        _pendingHistoryToggles.remove((session, id));
      }
      if (reserved.isNotEmpty && current()) notifyListeners();
    }
  }

  Future<void> _refreshFolderRows({
    Map<String, Chat> moved = const {},
    String? destination,
  }) async {
    final session = chatSessionKey;
    final request = _chatFilterRequestId;
    final revision = _folderRevision + 1;
    await _loadFolders(moved: moved, destination: destination);
    final folder = selectedChatFolder;
    if (!_isDisposed &&
        session == chatSessionKey &&
        revision == _folderRevision &&
        request == _chatFilterRequestId &&
        folder != null &&
        moved.isEmpty) {
      await filterChatsByFolder(folder);
    }
  }

  void _applyFolderMembership(
    List<ChatFolder> folders,
    Map<String, Chat> moved,
    String? destination,
  ) {
    // Keep other loaded rows and a just-created destination when a lagging
    // preview omits a folder. An explicit refresh replaces this snapshot.
    final local = {for (final folder in chatFolders) folder.id: folder};
    final byId = {
      ...local,
      for (final folder in folders) folder.id: folder,
    };
    final returned = {
      for (final folder in folders)
        for (final row in folder.chats) row.id,
    };
    List<Chat> members(List<Chat> rows, bool include, [ChatFolder? previous]) {
      final merged = {
        for (final row in rows) row.id: row,
        if (previous != null)
          for (final row in previous.chats)
            if (!returned.contains(row.id)) row.id: row,
      };
      if (!include) {
        merged.removeWhere((id, _) => moved.containsKey(id));
      } else {
        for (final row in moved.values) {
          merged.putIfAbsent(row.id, () => row);
        }
      }
      return merged.values.toList();
    }

    // Outside of a known folder keep the updated summary searchable by ID.
    chats = [
      if (!byId.containsKey(destination)) ...moved.values,
      ...chats.where((row) => !moved.containsKey(row.id)),
    ];
    if (selectedChatFolder != null) {
      filteredChats =
          members(filteredChats, selectedChatFolder!.id == destination);
    }
    _setChatFolders([
      for (final folder in byId.values)
        ChatFolder(
          id: folder.id,
          name: folder.name,
          parentId: folder.parentId,
          isExpanded: folder.isExpanded,
          chats:
              members(folder.chats, folder.id == destination, local[folder.id]),
        ),
    ]);
  }

  /// The creation response is sufficient to display and use an empty folder.
  Future<ChatFolder?> createChatFolder(String name) async {
    final trimmed = name.trim();
    final session = chatSessionKey;
    final key = (session, trimmed.toLowerCase());
    if (_isDisposed ||
        !isLoggedIn ||
        trimmed.isEmpty ||
        !_pendingFolderNames.add(key)) {
      return null;
    }
    bool current() => !_isDisposed && chatSessionKey == session;
    try {
      final folder = await _chatUseCase.createFolder(trimmed);
      if (!current()) return null;
      if (folder.id.trim().isEmpty) {
        throw const FormatException('A created folder requires an ID.');
      }
      _folderRevision++;
      _setChatFolders([
        folder,
        ...chatFolders.where((existing) => existing.id != folder.id),
      ]);
      notifyListeners();
      return folder;
    } catch (error) {
      if (current()) {
        _reportError(ChatErrorMapper.from(
          error,
          operation: ChatOperation.updateChat,
          fallbackMessage: 'The folder could not be created. Please try again.',
        ));
      }
      return null;
    } finally {
      _pendingFolderNames.remove(key);
    }
  }

  Future<void> createFolderAndMoveChat(Chat chat, String folderName) async {
    if (!canOrganizeChat(chat)) return;
    final session = chatSessionKey;
    final folder = await createChatFolder(folderName);
    if (folder == null || session != chatSessionKey) return;
    await moveChatsToFolder([chat], folder.id);
  }

  /// Rewrite all representations, including immutable nested folder summaries.
  /// Omitting the replacement removes the row from its current locations.
  void _updateChatRows(String chatId, {Chat? replacement}) {
    List<Chat> rewrite(List<Chat> rows) => [
          for (final chat in rows)
            if (chat.id != chatId)
              chat
            else if (replacement != null)
              replacement,
        ];

    chats = rewrite(chats);
    pinnedChats = rewrite(pinnedChats);
    filteredChats = rewrite(filteredChats);
    archivedChats = rewrite(archivedChats);
    _setChatFolders([
      for (final folder in chatFolders)
        ChatFolder(
          id: folder.id,
          name: folder.name,
          parentId: folder.parentId,
          isExpanded: folder.isExpanded,
          chats: rewrite(folder.chats),
        ),
    ]);
  }

  Future<List<Chat>?> discoverBackupChats({
    required bool includeArchived,
    required bool Function() isCurrent,
    required void Function(int count) onProgress,
  }) {
    final session = chatSessionKey;
    final revision = _historyRevision;
    return _backup.discover(
      source: _chatUseCase,
      session: session,
      revision: revision,
      pageSize: chatListPageSize,
      includeArchived: includeArchived,
      isCurrent: () =>
          !_isDisposed &&
          isLoggedIn &&
          chatSessionKey == session &&
          revision == _historyRevision &&
          isCurrent(),
      onProgress: onProgress,
    );
  }

  /// A matching ID alone is insufficient after a refresh or account switch.
  bool canExportChat(Chat chat) {
    if (_isDisposed ||
        !isLoggedIn ||
        chat.id.trim().isEmpty ||
        isOrganizingChat(chat.id) ||
        _uncertainArchives.contains((chatSessionKey, chat.id)) ||
        !_conversation.canReadForExport(chat)) {
      return false;
    }
    final backup = _backup.metadataFor(chat);
    if (backup != null) {
      return backup.session == chatSessionKey &&
          (_changedAt[chat.id] ?? 0) <= backup.revision;
    }
    bool contains(List<Chat> rows) => rows.any((row) => identical(row, chat));
    return identical(selectedChat, chat) ||
        contains(chats) ||
        contains(pinnedChats) ||
        contains(archivedChats) ||
        (!isLoadingChatFilters &&
            hasActiveChatFilter &&
            contains(filteredChats)) ||
        chatFolders.any((folder) => contains(folder.chats));
  }

  /// Neither selects a row nor sends failures to the chat's global retry UI.
  Future<ChatExportEntry?> loadChatExport(Chat chat) async {
    if (!canExportChat(chat)) return null;
    final session = chatSessionKey;
    final backup = _backup.metadataFor(chat);
    // When history hasn't been opened, read local organization privately so
    // a background export can't refresh the filter or notify UI listeners.
    final local =
        _collectionSession == session ? _collections : ChatCollections();
    try {
      final ready = identical(local, _collections)
          ? _loadingCollections
          : local.bind(_userIdentity(user));
      final history = await _conversation.historyForExport(chat);
      await ready;
      if (history == null ||
          chatSessionKey != session ||
          !canExportChat(chat)) {
        return null;
      }
      final folderId = backup == null ? chatFolderId(chat) : chat.folderId;
      final folder = backup != null
          ? backup.folder
          : chatFolders.where((f) => f.id == folderId).firstOrNull?.name ??
              (selectedChatFolder?.id == folderId
                  ? selectedChatFolder?.name
                  : null);
      final entry = ChatExportEntry(
        chat: Chat(
          id: chat.id,
          title: chat.title,
          createdAt: chat.createdAt,
          updatedAt: chat.updatedAt,
          folderId: folderId,
        ),
        history: history,
        folder: folder,
        labels: local.labelsFor(chat.id),
        favorite: local.isFavorite(chat.id),
        pinned: backup?.pinned ?? pinnedChats.any((row) => row.id == chat.id),
        archived: backup?.archived ??
            (archivedChats.any((row) => row.id == chat.id) ||
                (showingArchivedChats &&
                    !isLoadingChatFilters &&
                    filteredChats.any((row) => row.id == chat.id))),
      );
      return entry.backupCount == 0 ? null : entry;
    } catch (_) {
      return null;
    } finally {
      if (!identical(local, _collections)) local.dispose();
    }
  }

  /// A single explicit server publication per concurrent set of requests.
  /// Clipboard and system share actions remain separate user choices.
  Future<String?> createChatShareLink(Chat chat) async {
    if (!canExportChat(chat)) return null;
    final key = (chatSessionKey, chat.id);
    final pending = _shareRequests.putIfAbsent(
      key,
      () => Future.sync(() => _chatUseCase.shareChat(chat)),
    );
    try {
      final link = await pending;
      if (key.$1 != chatSessionKey || !canExportChat(chat)) return null;
      final uri = Uri.tryParse(link);
      if (uri == null ||
          !(uri.isScheme('https') || uri.isScheme('http')) ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty ||
          uri.port < 1 ||
          uri.port > 65535 ||
          RegExp(r'[\s\\\x00-\x1F]').hasMatch(link) ||
          uri.pathSegments.lastOrNull?.isNotEmpty != true) {
        return null;
      }
      return link;
    } catch (_) {
      return null;
    } finally {
      if (identical(_shareRequests[key], pending)) _shareRequests.remove(key);
    }
  }

  Future<bool> copyShareLink(Chat chat) async {
    final session = chatSessionKey;
    final link = await createChatShareLink(chat);
    if (link == null || chatSessionKey != session || !canExportChat(chat)) {
      return false;
    }
    try {
      await Clipboard.setData(ClipboardData(text: link));
      return session == chatSessionKey && canExportChat(chat);
    } catch (_) {
      return false;
    }
  }

  Future<void> checkAuthStatus() async {
    await _refreshAuthSession();
  }

  /// Clears chat UI state when the session ends (logout, account deletion, QA env switch).
  /// Call after auth token is invalidated so the next login does not see another user's thread.
  Future<void> clearChatStateOnLogout() async {
    _authRequestId++;
    isLoggedIn = false;
    user = null;
    _sessionOwner = null;
    await _clearPrivateChatState();
  }

  Future<void> _clearPrivateChatState() async {
    _sessionGeneration++;
    _shareRequests.clear();
    _changedAt.clear();
    _uncertainArchives.clear();
    _archiveUndoSession = null;
    _archiveUndoIds = {};
    _collectionSession = null;
    _loadingCollections = null;
    unawaited(_collections.bind(null));
    _recentChatIds.clear();
    _recentSession = null;
    _draftClearUndo = null;
    _composerSessionKey = chatSessionKey;
    _composer.clear();
    _chatFilterRequestId++;
    final conversationReset = _conversation.reset();
    _attachments.reset();
    chats = [];
    pinnedChats = [];
    filteredChats = [];
    archivedChats = [];
    chatFolders = [];
    tools = [];
    models = [];
    selectedModel = null;
    selectedToolIds = <String>{};
    _chatConfiguration = const ChatConfiguration(
      defaultModelIds: [_fallbackDefaultModelId],
      defaultPrompts: _fallbackDefaultQuestions,
    );
    defaultQuestions = List.of(_fallbackDefaultQuestions);
    allChatsLoaded = true;
    _nextChatListPage = 2;
    isLoadingChats = false;
    isLoadingChatFilters = false;
    isLoadingMoreChats = false;
    isLoadingTools = false;
    _activeError = null;
    _activeErrorRetry = null;
    chatSearchQuery = '';
    selectedChatFolder = null;
    showingArchivedChats = false;

    if (scrollController.hasClients) {
      scrollController.jumpTo(0);
    }
    if (chatListScrollController.hasClients) {
      chatListScrollController.jumpTo(0);
    }

    notifyListeners();
    await conversationReset;
  }

  int _scrollRevision = 0;

  /// A restored reading position takes precedence over the pending load jump.
  void cancelPendingScroll() => _scrollRevision++;

  void scrollToBottom({bool force = false}) {
    if (_isDisposed || isLoadingMessages) return;
    final session = chatSessionKey;
    final selection = chatSelectionRevision;
    final revision = _scrollRevision;
    final before = scrollController.positions.singleOrNull;
    // An explicit send or chat switch may be waiting for a new list to mount.
    // Streaming, however, should only follow someone already reading the end.
    if (!force &&
        (before == null ||
            !before.hasPixels ||
            !before.hasContentDimensions ||
            before.isScrollingNotifier.value ||
            before.extentAfter > 0.5)) {
      return;
    }
    final pixels = force ? null : before?.pixels;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      if (_isDisposed ||
          revision != _scrollRevision ||
          isLoadingMessages ||
          session != chatSessionKey ||
          selection != chatSelectionRevision) {
        return;
      }
      final position = scrollController.positions.singleOrNull;
      if (position == null ||
          !position.hasPixels ||
          !position.hasContentDimensions ||
          !position.maxScrollExtent.isFinite ||
          position.isScrollingNotifier.value ||
          (!force &&
              (!identical(position, before) || position.pixels != pixels))) {
        return;
      }
      // This is a one-time request. ChatLatestOverlay owns subsequent
      // layout changes and can pause following when readers scroll away.
      if (position.extentAfter > 0.5) position.jumpTo(position.maxScrollExtent);
    });
    binding.ensureVisualUpdate();
  }

  Future<void> selectChat(Chat chat) async {
    await _conversation.selectChat(chat);
  }

  Future<void> sendInputMessage(
    String text, {
    VoidCallback? onMessageAccepted,
  }) async {
    _draftClearUndo = null;
    if (_isDisposed || isUploadingFile || isSendingMessage) return;
    _syncComposerState();
    final generation = _sessionGeneration;
    final session = chatSessionKey;
    final attachments = List<ChatFile>.from(pendingFiles);
    await _conversation.sendMessage(
      text: text,
      attachments: attachments,
      toolIds: selectedToolIds.toList(growable: false),
      calculatorQuantities: _composer.calculatorQuantitiesFor(text),
      model: selectedModel,
      isCurrentRequest: () =>
          _isCurrentSession(generation) && chatSessionKey == session,
      onMessageAccepted: () {
        if (!_isCurrentSession(generation) || chatSessionKey != session) return;
        _attachments.markPendingFilesSent();
        onMessageAccepted?.call();
      },
    );
  }

  /// Keeps the acceptance callback compatible with subclasses that override
  /// sendInputMessage, while protecting the originating draft and session.
  Future<void> sendComposerMessage() async {
    if (_isDisposed) return;
    _draftClearUndo = null;
    _syncComposerState();
    final session = chatSessionKey;
    final ticket = _composer.takeTicket();
    await sendInputMessage(
      ticket.value.text.trim(),
      onMessageAccepted: () {
        if (!_isDisposed && chatSessionKey == session) _composer.accept(ticket);
      },
    );
  }

  bool canActOnAnswer(Message answer) =>
      canDraftReply &&
      !isUploadingFile &&
      !isSubmittingFeedback &&
      answer.role == 'assistant' &&
      answer.content.trim().isNotEmpty &&
      answer.quotaError == null &&
      !answer.statusHistory.any((status) =>
          status.action == 'response_stopped' ||
          status.action == 'response_interrupted');

  bool canContinueResponse(Message answer) =>
      canDraftReply &&
      !isUploadingFile &&
      canRegenerate &&
      identical(messages.lastOrNull, answer) &&
      answer.content.trim().isNotEmpty &&
      ChatResponseIssue.fromHistory(answer) != null;

  /// The server accepts new turns, not byte offsets into a closed stream.
  /// Continue explicitly in context so the original fragment stays intact.
  Future<void> continueResponse(Message answer, String instruction) =>
      _sendAnswerFollowUp(answer, instruction, continuing: true);

  Future<void> sendAnswerAction(Message answer, String instruction) =>
      _sendAnswerFollowUp(answer, instruction, continuing: false);

  /// The latest answer is already the model's immediate context. Quote earlier
  /// answers explicitly so the request stays unambiguous in a long thread.
  Future<void> _sendAnswerFollowUp(Message answer, String instruction,
      {required bool continuing}) async {
    final prompt = instruction.trim();
    if (prompt.isEmpty ||
        !(continuing ? canContinueResponse(answer) : canActOnAnswer(answer)) ||
        !messages.contains(answer)) {
      return;
    }
    final session = chatSessionKey;
    final selection = chatSelectionRevision;
    final content = answer.content;
    final source = ChatCitationParser.normalizeMarkdown(content);
    if (!continuing && source.trim().isEmpty) return;
    final latest = messages.last;
    final text = identical(latest, answer)
        ? prompt
        : '${chatBlockquote(source)}\n\n$prompt';
    var accepted = false;
    // An inline action is a separate turn. Never submit or clear pending
    // files, typed notes, or calculator metadata belonging to the composer.
    await _conversation.sendMessage(
      text: text,
      attachments: const [],
      toolIds: selectedToolIds.toList(growable: false),
      model: selectedModel,
      onMessageAccepted: () => accepted = true,
      isCurrentRequest: () =>
          !_isDisposed &&
          chatSessionKey == session &&
          chatSelectionRevision == selection &&
          answer.content == content &&
          messages.contains(answer) &&
          (accepted || identical(messages.lastOrNull, latest)),
    );
  }

  bool canEditMessage(Message message) =>
      canDraftReply &&
      !isUploadingFile &&
      _conversation.canEditMessage(message);

  Future<void> editMessage(
    Message message,
    String text, {
    VoidCallback? onMessageAccepted,
    bool Function()? isCurrent,
  }) async {
    if (!canEditMessage(message)) return;
    final session = chatSessionKey;
    var accepted = false;
    await _conversation.editMessage(
      message,
      text,
      toolIds: selectedToolIds.toList(growable: false),
      model: selectedModel,
      isCurrentRequest: () =>
          !_isDisposed &&
          chatSessionKey == session &&
          (accepted || isCurrent?.call() != false),
      onMessageAccepted: () {
        accepted = true;
        onMessageAccepted?.call();
      },
    );
  }

  List<Message> questionVariants(Message message) =>
      _conversation.questionVariants(message);

  Future<void> selectQuestionVariant(Message displayed, Message variant) async {
    if (!canSelectResponseVariant) return;
    await _conversation.selectQuestionVariant(displayed, variant);
  }

  bool get canRegenerate => _conversation.canRegenerate;

  bool canBranchFrom(Message message) =>
      !_isDisposed &&
      isLoggedIn &&
      !isUploadingFile &&
      _conversation.canBranchFrom(message);

  Future<void> branchFrom(Message message, {required String title}) async {
    if (!canBranchFrom(message)) return;
    final session = chatSessionKey;
    await _conversation.branchFrom(
      message,
      title: title,
      isCurrentRequest: () => !_isDisposed && chatSessionKey == session,
    );
  }

  List<Message> responseVariants(Message message) =>
      _conversation.responseVariants(message);

  bool get canSelectResponseVariant =>
      !_isDisposed &&
      isLoggedIn &&
      !isUploadingFile &&
      _conversation.canSelectResponseVariant;

  Future<void> selectResponseVariant(Message displayed, Message variant) async {
    if (!canSelectResponseVariant) return;
    await _conversation.selectResponseVariant(displayed, variant);
  }

  void stopGenerating() => _conversation.stopGenerating();

  Future<void> regenerateLastResponse() async {
    if (_isDisposed || isUploadingFile || !canRegenerate) return;
    await _conversation.regenerateLastResponse(
      toolIds: selectedToolIds.toList(growable: false),
      model: selectedModel,
    );
  }

  Future<void> onDefaultQuestionsTapped(int index) async {
    _draftClearUndo = null;
    final question = defaultQuestions[index];
    await sendInputMessage(question);
  }

  _MessageCopy? _messageCopy;

  void _clearMessageCopy() {
    _messageCopy?.reset?.cancel();
    _messageCopy = null;
  }

  ChatMessageCopyStatus? messageCopyStatus(Message message) {
    final copy = _messageCopy;
    if (copy == null ||
        !identical(copy.message, message) ||
        !copy.isCurrent(this)) {
      return null;
    }
    return copy.status;
  }

  String? get copyingMessageId {
    final message = _messageCopy?.message;
    return message != null && isMessageCopying(message) ? message.id : null;
  }

  bool isMessageCopying(Message message) {
    final status = messageCopyStatus(message);
    return status == ChatMessageCopyStatus.copying ||
        status == ChatMessageCopyStatus.copied;
  }

  void copyMessage(Message message) async {
    if (_isDisposed ||
        !isLoggedIn ||
        isLoadingMessages ||
        message.content.trim().isEmpty ||
        isMessageCopying(message)) {
      return;
    }
    final index = messages.indexWhere((item) => identical(item, message));
    if (index < 0) return;
    _clearMessageCopy();
    final copy = _MessageCopy(this, message, index);
    _messageCopy = copy;
    bool current() => identical(_messageCopy, copy) && copy.isCurrent(this);
    notifyListeners();
    if (!current()) return;
    try {
      await Clipboard.setData(ClipboardData(text: copy.text));
    } catch (_) {
      if (!current()) return;
      copy.status = ChatMessageCopyStatus.failed;
      notifyListeners();
      return;
    }
    if (!current()) return;
    copy.status = ChatMessageCopyStatus.copied;
    copy.reset = Timer(const Duration(seconds: 1), () {
      if (!identical(_messageCopy, copy)) return;
      _clearMessageCopy();
      notifyListeners();
    });
    notifyListeners();
  }

  bool isSubmittingFeedbackFor(Message message) {
    return _conversation.isSubmittingFeedbackFor(message);
  }

  Future<bool> submitMessageFeedback({
    required Message message,
    required int goodBadRating, // 1 for Good, -1 for Bad
    required int detailsRating, // 1..10 from dialog
    required List<String> reasons,
    String? comment,
    required int messageIndex,
  }) async {
    return _conversation.submitMessageFeedback(
      message: message,
      goodBadRating: goodBadRating,
      detailsRating: detailsRating,
      reasons: reasons,
      comment: comment,
      messageIndex: messageIndex,
    );
  }
}
