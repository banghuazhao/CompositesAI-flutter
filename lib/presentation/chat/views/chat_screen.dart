import 'dart:async';

import 'package:domain/auth/entities/user.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat_file.dart';
import 'package:domain/chat/entities/chat_knowledge.dart';
import 'package:domain/chat/entities/chat_model.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:swiftcomp/app/injection_container.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/util/app_interactions.dart';
import 'package:swiftcomp/util/app_theme.dart';
import 'package:swiftcomp/util/platform_support.dart';

import '../../auth/login_page.dart';
import '../../conponents/base64-image.dart';
import '../../settings/views/settings_page.dart';
import '../../tools/model/unit_system.dart';
import '../../tools/page/tool_page.dart';
import '../../tools/widget/unit_system_picker.dart';
import '../controllers/chat_attachment_controller.dart';
import '../controllers/chat_dictation.dart';
import '../model/chat_export_bundle.dart';
import '../model/chat_input_check.dart';
import '../model/chat_message_search.dart';
import '../viewModels/chat_view_model.dart';
import 'chat_error_snack_bar.dart';
import 'chat_clear_draft_button.dart';
import 'chat_composer_layout.dart';
import 'chat_composer_more_menu.dart';
import 'chat_expanded_composer.dart';
import 'chat_header_title.dart';
import 'chat_guest_view.dart';
import 'chat_input_check_dialog.dart';
import 'chat_layout.dart';
import 'chat_suggested_draft.dart';
import 'message_list.dart';
import 'chat_list.dart';
import 'chat_welcome_view.dart';
import 'knowledge_document_page.dart';
import 'chat_latest_button.dart';
import 'chat_history_switcher.dart';
import 'chat_history_export.dart';
import 'chat_history_share.dart';
import 'chat_reading_position.dart';
import 'chat_search_navigation.dart';
import 'chat_search_sheet.dart';
import 'chat_turn_navigation.dart';
import 'pending_image_attachment.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _KnowledgePickerCard extends StatelessWidget {
  final ChatKnowledge knowledge;
  final ChatViewModel viewModel;

  const _KnowledgePickerCard({
    required this.knowledge,
    required this.viewModel,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Consumer<ChatViewModel>(
      builder: (context, chat, _) {
        final collectionSelected = chat.isKnowledgeSelected(knowledge.id);
        return Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                  leading: const Icon(Icons.library_books_outlined),
                  title: Text(
                    knowledge.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    knowledge.description.isNotEmpty
                        ? knowledge.description
                        : (S
                                .maybeOf(context)
                                ?.Chat_file_count(knowledge.files.length) ??
                            '${knowledge.files.length} files'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: collectionSelected
                      ? Icon(Icons.check_rounded, color: scheme.primary)
                      : null,
                  onTap: () {
                    AppHaptics.light();
                    viewModel.toggleKnowledgeCollection(knowledge);
                  },
                ),
                if (knowledge.files.isNotEmpty) ...[
                  Divider(height: 1, indent: 56, endIndent: 16),
                  ...knowledge.files.map((file) {
                    final selected = chat.isKnowledgeSelected(file.id);
                    final unavailable = !file.isSelectableKnowledgeFile;
                    final statusText = file.hasProcessingFailed
                        ? file.processingError.isNotEmpty
                            ? (S
                                    .maybeOf(context)
                                    ?.Chat_processing_failed_detail(
                                      file.processingError,
                                    ) ??
                                'Processing failed: ${file.processingError}')
                            : S.maybeOf(context)?.Chat_processing_failed ??
                                'Processing failed'
                        : file.isProcessing
                            ? S.maybeOf(context)?.Chat_processing_document ??
                                'Processing document…'
                            : null;
                    return ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.only(
                        left: 56,
                        right: 16,
                      ),
                      leading: Icon(
                        file.hasProcessingFailed
                            ? Icons.error_outline_rounded
                            : file.isProcessing
                                ? Icons.hourglass_empty_rounded
                                : Icons.description_outlined,
                        size: 20,
                        color: file.hasProcessingFailed ? scheme.error : null,
                      ),
                      title: Text(
                        file.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: statusText == null
                          ? null
                          : Text(
                              statusText,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: file.hasProcessingFailed
                                  ? TextStyle(color: scheme.error)
                                  : null,
                            ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip:
                                S.maybeOf(context)?.Chat_read_file(file.name) ??
                                    'Read ${file.name}',
                            icon: const Icon(Icons.menu_book_outlined),
                            onPressed: () {
                              Navigator.of(context, rootNavigator: true).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => KnowledgeDocumentPage(
                                    file: file,
                                    useCase: sl<ChatUseCase>(),
                                  ),
                                ),
                              );
                            },
                          ),
                          if (selected)
                            Icon(Icons.check_rounded, color: scheme.primary),
                        ],
                      ),
                      onTap: unavailable
                          ? null
                          : () {
                              AppHaptics.light();
                              viewModel.toggleKnowledgeFile(file);
                            },
                    );
                  }),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

enum _ExportAction { markdown, pdf, more, link }

class _ChatScreenState extends State<ChatScreen>
    with
        AutomaticKeepAliveClientMixin,
        RouteAware,
        WidgetsBindingObserver,
        TickerProviderStateMixin {
  @override
  bool get wantKeepAlive => true;
  TextEditingController get textController => viewModel.composerTextController;
  final FocusNode focusNode = FocusNode();
  final _chatFocus = FocusNode(debugLabel: 'Chat shortcuts');
  final GlobalKey _inputBarKey = GlobalKey();
  final GlobalKey _historyDrawerKey = GlobalKey();
  double _inputBarHeight = 120;
  bool _inputBarMeasurementScheduled = false;
  int? _lastPresentedErrorId;

  late ChatViewModel viewModel;

  // Voice input
  final SpeechToText _speech = SpeechToText();
  ChatDictation? _dictation;
  bool _isListening = false;
  bool _startingVoiceInput = false;
  int _voiceInputRevision = 0;
  Object? _voiceInputSession;
  String? _voiceInputConversation;
  int? _voiceComposerReplacementRevision;
  Future<bool>? _voiceInitialization;
  Future<void>? _voiceStopping;
  SpeechErrorListener? _voiceErrorListener;
  SpeechStatusListener? _voiceStatusListener;
  bool _isSearchOpen = false;
  ChatSearchNavigation? _search;
  int _restoreReadingRevision = 0;
  final _readingHistory = ChatReadingHistory();
  ChatTurnNavigation? _turn;
  bool _isComposerExpanded = false;
  ({(Object, int) scope, Object token})? _composerSubmission;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    viewModel = Provider.of<ChatViewModel>(context, listen: false);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await viewModel.fetchAuthSessionNew();
      if (mounted && viewModel.isLoggedIn) {
        await Future.wait([viewModel.fetchChats(), viewModel.fetchTools()]);
      }
    });
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _pulseAnimation = Tween<double>(begin: 0.85, end: 1.15).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    viewModel.addListener(_onChatContextChanged);
    viewModel.responseUpdates.addListener(_onResponseChanged);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    viewModel.removeListener(_onChatContextChanged);
    viewModel.responseUpdates.removeListener(_onResponseChanged);
    _dictation?.dispose();
    _voiceInputRevision++;
    if (identical(_speech.errorListener, _voiceErrorListener)) {
      _speech.errorListener = null;
    }
    if (identical(_speech.statusListener, _voiceStatusListener)) {
      _speech.statusListener = null;
    }
    focusNode.dispose();
    _chatFocus.dispose();
    _pulseController.dispose();
    _speech.cancel().catchError((Object error) {
      debugPrint('Stopping voice input failed: $error');
    });
    super.dispose();
  }

  Future<void> _startListening() async {
    if (!mounted ||
        viewModel.isDisposed ||
        !viewModel.isLoggedIn ||
        viewModel.isUploadingFile ||
        viewModel.isLoadingMessages ||
        viewModel.isChangingBranch ||
        viewModel.isSendingMessage ||
        _isComposerExpanded ||
        ModalRoute.of(context)?.isCurrent != true ||
        _startingVoiceInput ||
        _isListening) {
      return;
    }
    final composing = textController.value.composing;
    if (composing.isValid && !composing.isCollapsed) return;
    final revision = ++_voiceInputRevision;
    _dictation?.dispose();
    _dictation = ChatDictation(textController, _invalidateVoiceInput);
    _voiceInputSession = viewModel.chatSessionKey;
    _voiceInputConversation = viewModel.selectedChat?.id;
    _voiceComposerReplacementRevision = viewModel.composerReplacementRevision;
    _startingVoiceInput = true;
    void onError(Object _) {
      if (!_isCurrentVoiceInput(revision)) return;
      _invalidateVoiceInput();
      _showVoiceInputError();
    }

    void onStatus(String status) {
      if (!_isCurrentVoiceInput(revision)) return;
      if (status == SpeechToText.doneStatus) {
        // The plugin keeps its pause timer after a native done event. Retire
        // it before a new attempt can replace that timer's handle.
        _invalidateVoiceInput();
      } else if (status == SpeechToText.notListeningStatus) {
        _resetVoiceInput();
      }
    }

    _voiceErrorListener = onError;
    _voiceStatusListener = onStatus;
    Future<bool>? initialization;
    try {
      // A native Stop may emit notListening before its Future finishes. Wait
      // for it to finish setting up the old final-result timer before a new
      // listen cancels that timer and starts its own recognition session.
      final stopping = _voiceStopping;
      if (stopping != null) {
        try {
          await stopping;
        } catch (_) {
          // The originating Stop reports its own platform failure.
        }
        if (!mounted || !_isCurrentVoiceInput(revision)) return;
      }
      initialization = _voiceInitialization ??= _speech.initialize(
        onError: onError,
        onStatus: onStatus,
      );
      final available = await initialization;
      if (!mounted || !_isCurrentVoiceInput(revision)) return;
      // The plugin caches successful initialization and retains its old
      // callbacks. Refresh them for every recognition attempt, including when
      // this attempt reused an initialization that began in another chat.
      _speech.errorListener = onError;
      _speech.statusListener = onStatus;
      if (!available) {
        _invalidateVoiceInput();
        _showVoiceInputError();
        return;
      }
      setState(() => _isListening = true);
      if (!MediaQuery.disableAnimationsOf(context)) {
        _pulseController.repeat(reverse: true);
      }
      await _speech.listen(
        onResult: (result) {
          if (!_isCurrentVoiceInput(revision)) return;
          _dictation?.accept(result.recognizedWords);
        },
        listenOptions: SpeechListenOptions(
          listenFor: const Duration(seconds: 60),
          pauseFor: const Duration(seconds: 3),
          partialResults: true,
        ),
      );
    } catch (error) {
      if (!_isCurrentVoiceInput(revision)) return;
      debugPrint('Voice input failed: $error');
      _invalidateVoiceInput();
      _showVoiceInputError();
    } finally {
      if (identical(_voiceInitialization, initialization)) {
        _voiceInitialization = null;
      }
      if (revision == _voiceInputRevision) _startingVoiceInput = false;
    }
  }

  bool _isCurrentVoiceInput(int revision) =>
      mounted &&
      !viewModel.isDisposed &&
      revision == _voiceInputRevision &&
      viewModel.isLoggedIn &&
      _voiceInputSession == viewModel.chatSessionKey &&
      _voiceInputConversation == viewModel.selectedChat?.id &&
      _voiceComposerReplacementRevision ==
          viewModel.composerReplacementRevision;

  void _onResponseChanged() {
    if (_search?.isCurrent(viewModel) == false ||
        _turn?.isCurrent(viewModel) == false) {
      _closeNavigation();
    }
  }

  void _onChatContextChanged() {
    if (viewModel.isDisposed || !viewModel.isLoggedIn) _readingHistory.clear();
    // The Consumer rebuilds on the same notification. Never carry a result
    // across a chat, branch, account or message replacement.
    if (_search?.isCurrent(viewModel) == false) _search = null;
    if (_turn?.isCurrent(viewModel) == false) _turn = null;
    // A recognizer may report notListening before its final result. Keep
    // tracking that attempt until it is invalidated, even after its UI stops.
    if (_voiceInputSession != null &&
        !_isCurrentVoiceInput(_voiceInputRevision)) {
      _invalidateVoiceInput();
    }
  }

  void _invalidateVoiceInput() {
    _dictation?.dispose();
    _dictation = null;
    _voiceInputRevision++;
    _voiceInputSession = null;
    _voiceInputConversation = null;
    _voiceComposerReplacementRevision = null;
    _startingVoiceInput = false;
    _resetVoiceInput();
    _speech.cancel().catchError((Object error) {
      debugPrint('Stopping voice input failed: $error');
    });
  }

  Future<void> _stopListening() async {
    if (_voiceStopping != null) return;
    final revision = _voiceInputRevision;
    // Keep the current scope eligible for the recognizer's final result.
    // A chat change or a subsequent attempt invalidates that result instead.
    _startingVoiceInput = false;
    final stopping = _speech.stop();
    _voiceStopping = stopping;
    try {
      await stopping;
    } catch (error) {
      debugPrint('Stopping voice input failed: $error');
    } finally {
      if (identical(_voiceStopping, stopping)) _voiceStopping = null;
      if (_isCurrentVoiceInput(revision)) _resetVoiceInput();
    }
  }

  void _resetVoiceInput() {
    if (!mounted) return;
    _pulseController.stop();
    setState(() => _isListening = false);
  }

  void _showVoiceInputError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          S.maybeOf(context)?.Chat_voice_unavailable ??
              'Voice input is unavailable. Please check microphone permissions.',
        ),
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && viewModel.isLoggedIn) {
      viewModel.fetchChats();
      viewModel.fetchTools();
      if (viewModel.knowledgeBases.isNotEmpty) {
        viewModel.fetchKnowledgeBases();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Consumer<ChatViewModel>(
      //Consumer widget dynamically rebuilds the UI whenever the ChatViewModel changes
      builder: (context, viewModel, _) {
        if (viewModel.isDisposed) return const SizedBox.shrink();
        if (viewModel.isLoggedIn) _scheduleInputBarMeasurement();

        final activeError = viewModel.activeError;
        if (activeError != null && activeError.id != _lastPresentedErrorId) {
          _lastPresentedErrorId = activeError.id;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || viewModel.activeError?.id != activeError.id) return;
            final issue = viewModel.responseIssue;
            if (issue != null &&
                issue.inline &&
                identical(issue.failure, activeError.failure)) {
              // The durable action sits with its question or partial answer.
              viewModel.dismissError(activeError.id);
              return;
            }
            final messenger = ScaffoldMessenger.of(context);
            messenger.hideCurrentSnackBar();
            final controller = messenger.showSnackBar(
              buildChatErrorSnackBar(
                context: context,
                notice: activeError,
                onRetry: activeError.canRetry
                    ? () {
                        viewModel.retryError(activeError.id);
                      }
                    : null,
              ),
            );
            controller.closed.whenComplete(() {
              if (mounted) viewModel.dismissError(activeError.id);
            });
          });
        }

        return Focus(
          focusNode: _chatFocus,
          autofocus: true,
          skipTraversal: true,
          includeSemantics: false,
          onKeyEvent: _handleChatKeyEvent,
          child: Scaffold(
            appBar: _buildAppBar(context),
            drawer:
                viewModel.isLoggedIn ? ChatList(key: _historyDrawerKey) : null,
            body: Stack(
              children: [
                if (viewModel.isLoggedIn) ...[
                  Positioned.fill(
                    child: viewModel.selectedChat != null ||
                            viewModel.hasUnsentPrompt ||
                            (viewModel.isSendingMessage &&
                                viewModel.messages.isNotEmpty)
                        ? (viewModel.isLoadingMessages
                            ? const Center(child: CircularProgressIndicator())
                            : ChatLatestOverlay(
                                scrollController: viewModel.scrollController,
                                conversationId: viewModel.selectedChat?.id,
                                sessionToken: (
                                  viewModel.chatSessionKey,
                                  viewModel.chatSelectionRevision
                                ),
                                keepLatestVisible:
                                    _search == null && _turn == null,
                                isStreaming: viewModel.isSendingMessage,
                                onJumpToLatest: _closeNavigation,
                                isConversationLoaded: viewModel.isLoggedIn &&
                                    !viewModel.isLoadingMessages,
                                bottomOffset: _inputBarHeight + 12,
                                child: MessageList(
                                  readingHistory: _readingHistory,
                                  searchTarget: _search?.selection.match,
                                  restoreReadingRevision:
                                      _restoreReadingRevision,
                                  turnTarget: _turn,
                                  onViewSource: _goToTurn,
                                  onBeforeReuse: () {
                                    if (_voiceInputSession != null) {
                                      _invalidateVoiceInput();
                                    }
                                  },
                                  onDraftApplied: () {
                                    if (mounted &&
                                        viewModel.isLoggedIn &&
                                        ModalRoute.of(context)?.isCurrent ==
                                            true) {
                                      focusNode.requestFocus();
                                    }
                                  },
                                  bottomContentPadding: _inputBarHeight + 20,
                                ),
                              ))
                        : _buildWelcome(),
                  ),
                  Positioned.fill(
                    child: LayoutBuilder(
                      builder: (_, constraints) => Align(
                        alignment: Alignment.bottomCenter,
                        child: inputBar(constraints.maxHeight),
                      ),
                    ),
                  ),
                ] else
                  Positioned.fill(
                    child: ChatGuestView(
                      onSignIn: _openLogin,
                      onOpenCalculators: _openCompositeCalculators,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  AppBar _buildAppBar(BuildContext context) {
    final strings = S.maybeOf(context);
    final scheme = Theme.of(context).colorScheme;
    final hasConversation = viewModel.selectedChat != null;
    final hasMessages = hasConversation &&
        !viewModel.isLoadingMessages &&
        viewModel.messages.isNotEmpty;
    final isWide = MediaQuery.sizeOf(context).width >= 600;
    final search = _search;
    final turn = _turn;
    PreferredSizeWidget? toolbar;
    if (turn != null) {
      toolbar = ChatTurnToolbar(
        navigation: turn,
        onShowTurns: () {
          if (identical(_turn, turn)) _openTurns();
        },
        onNavigate: (target) {
          if (identical(_turn, turn)) _goToTurn(target);
        },
        onClose: () {
          if (identical(_turn, turn)) _closeNavigation();
        },
      );
    } else if (search != null) {
      toolbar = ChatSearchToolbar(
        navigation: search,
        onResults: () {
          if (_search == search) _openChatSearch();
        },
        onStep: (step) => _stepSearch(search, step),
        onRestore: () {
          if (_search != search ||
              !_canFindInChat ||
              !search.isCurrent(viewModel)) {
            return;
          }
          _chatFocus.requestFocus();
          setState(() {
            _search = null;
            _restoreReadingRevision++;
          });
        },
        onClose: () {
          if (_search == search) _closeNavigation();
        },
      );
    }
    final hasTurns = hasMessages &&
        viewModel.messages
            .where((message) => message.role == 'user')
            .skip(1)
            .isNotEmpty;
    return AppBar(
      centerTitle: false,
      bottom: toolbar,
      leading: viewModel.isLoggedIn
          ? Builder(
              builder: (context) => IconButton(
                    key: const Key('chat-open-history'),
                    tooltip:
                        MaterialLocalizations.of(context).openAppDrawerTooltip,
                    onPressed: Scaffold.of(context).openDrawer,
                    onLongPress: () =>
                        showChatHistorySwitcher(context, viewModel),
                    icon: const DrawerButtonIcon(),
                  ))
          : null,
      titleSpacing: viewModel.isLoggedIn ? AppSpacing.xxs : AppSpacing.md,
      title: viewModel.isLoggedIn
          ? ChatHeaderTitle(
              viewModel: viewModel, onShowTurns: hasTurns ? _openTurns : null)
          : Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                  child: Image.asset(
                    'images/app_icon.png',
                    width: 30,
                    height: 30,
                    cacheWidth: 96,
                    excludeFromSemantics: true,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                const Flexible(
                  child: Text('CompositesAI',
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
      actionsPadding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
      shape: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      actions: [
        if (viewModel.isLoggedIn) ...[
          if (hasConversation || viewModel.hasUnsentPrompt)
            IconButton(
              tooltip: strings?.Chat_new_chat ?? 'New chat',
              icon: const Icon(Icons.edit_square, size: 21),
              onPressed: () {
                AppHaptics.light();
                viewModel.onTapNewChat();
              },
            ),
          if ((!hasConversation && !viewModel.hasUnsentPrompt) || isWide)
            IconButton(
              tooltip: strings?.Chat_composite_calculators ??
                  'Composite Calculators',
              icon: const Icon(Icons.calculate_outlined, size: 22),
              onPressed: _openCompositeCalculators,
            ),
          if (hasMessages)
            IconButton(
              key: const ValueKey('chat-find-in-chat'),
              tooltip: strings?.Chat_find_in_chat ?? 'Find in chat',
              icon: const Icon(Icons.search_rounded, size: 22),
              onPressed: _openChatSearch,
            ),
          if (hasMessages) _buildExportMenu(),
          _buildAccountButton(context),
        ] else if (context.read<UnitSettings?>() != null)
          const UnitSystemButton(),
      ],
    );
  }

  Widget _buildAccountButton(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final strings = S.maybeOf(context);
    final user = viewModel.user;
    final avatar = user?.avatarUrl ?? '';
    return IconButton(
      tooltip: strings?.Chat_account_settings ?? 'Account & settings',
      constraints: const BoxConstraints.tightFor(width: 48, height: 48),
      padding: const EdgeInsets.all(8),
      onPressed: () async {
        AppHaptics.light();
        final result = await Navigator.push<String>(
          context,
          MaterialPageRoute(
            settings: const RouteSettings(name: SettingsPage.routeName),
            builder: (context) => const SettingsPage(),
          ),
        );
        if (!context.mounted) return;
        if (result == SettingsPage.openedCalculatorDraft) {
          _scheduleInputBarMeasurement();
          return;
        }
        await viewModel.checkAuthStatus();
        if (viewModel.isLoggedIn) {
          await Future.wait([viewModel.fetchChats(), viewModel.fetchTools()]);
        }
        if (result == 'refresh' && mounted) setState(() {});
      },
      icon: SizedBox.square(
        dimension: 32,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: avatar.trim().isNotEmpty
                  ? ClipOval(child: Base64Image(avatar))
                  : CircleAvatar(
                      backgroundColor: scheme.primaryContainer,
                      foregroundColor: scheme.onPrimaryContainer,
                      child: const Icon(Icons.person_outline_rounded, size: 19),
                    ),
            ),
            if (user?.isCompositeExpert == true)
              PositionedDirectional(
                end: -2,
                bottom: -2,
                child: Semantics(
                  label: strings?.Chat_composite_expert ?? 'Composite expert',
                  child: Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child:
                        Icon(Icons.verified, color: scheme.primary, size: 14),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildWelcome() {
    final session = viewModel.chatSessionKey;
    final selection = viewModel.chatSelectionRevision;
    final strings = S.maybeOf(context);
    final sources = List<String>.of(viewModel.defaultQuestions);
    final tasks = List<int?>.generate(
      sources.length,
      viewModel.suggestedQuestionTaskIndex,
    );
    final questions = [
      for (var i = 0; i < sources.length; i++)
        localizedChatStarter(strings, tasks[i]) ?? sources[i],
    ];
    bool current() =>
        mounted &&
        !viewModel.isDisposed &&
        !_isComposerExpanded &&
        viewModel.chatSessionKey == session &&
        viewModel.chatSelectionRevision == selection &&
        viewModel.selectedChat == null &&
        ModalRoute.of(context)?.isCurrent == true;
    return ChatWelcomeView(
      user: viewModel.user,
      questions: questions,
      taskIndices: tasks,
      bottomPadding: _inputBarHeight,
      onQuestionSelected: (index) async {
        if (!current() ||
            index < 0 ||
            index >= questions.length ||
            index >= viewModel.defaultQuestions.length ||
            sources[index] != viewModel.defaultQuestions[index]) {
          return;
        }
        if (_voiceInputSession != null) _invalidateVoiceInput();
        if (!current()) return;
        final applied = await useChatSuggestionAsDraft(
          context,
          viewModel,
          index,
          question: questions[index],
        );
        if (applied && current()) {
          focusNode.requestFocus();
          _scheduleInputBarMeasurement();
        }
      },
    );
  }

  Widget _buildExportMenu() {
    final session = viewModel.chatSessionKey;
    final selection = viewModel.chatSelectionRevision;
    final chat = viewModel.selectedChat;
    final s = S.maybeOf(context) ?? S();
    PopupMenuItem<_ExportAction> option(
            _ExportAction action, IconData icon, String label) =>
        PopupMenuItem(
          value: action,
          child: Row(children: [
            Icon(icon, size: 21),
            const SizedBox(width: 12),
            Expanded(child: Text(label)),
          ]),
        );
    return PopupMenuButton<_ExportAction>(
      tooltip: s.Chat_export_conversation,
      icon: const Icon(Icons.ios_share_rounded),
      enabled: chat != null && viewModel.canExportChat(chat),
      onSelected: (action) {
        if (!mounted ||
            chat == null ||
            viewModel.isDisposed ||
            viewModel.chatSessionKey != session ||
            viewModel.chatSelectionRevision != selection ||
            !viewModel.canExportChat(chat)) {
          return;
        }
        FocusScope.of(context).unfocus();
        if (action == _ExportAction.link) {
          showChatShare(context, viewModel, chat);
        } else {
          showChatExport(context, viewModel, [chat],
              initialFormat: switch (action) {
                _ExportAction.markdown => ChatExportFormat.markdown,
                _ExportAction.pdf => ChatExportFormat.pdf,
                _ => null,
              });
        }
      },
      itemBuilder: (context) => [
        option(
            _ExportAction.markdown, Icons.notes_rounded, s.Chat_share_markdown),
        option(
            _ExportAction.pdf, Icons.picture_as_pdf_outlined, s.Chat_share_pdf),
        option(_ExportAction.more, Icons.download_outlined,
            s.Chat_history_export_more),
        const PopupMenuDivider(),
        option(
            _ExportAction.link, Icons.link_rounded, s.Chat_history_share_link),
      ],
    );
  }

  Widget inputBar(double availableHeight) {
    final hPad =
        ChatLayout.horizontalPaddingFor(MediaQuery.sizeOf(context).width);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final editorHeight = (availableHeight * .36).clamp(52.0, 240.0);
    final session = viewModel.chatSessionKey;
    final selection = viewModel.chatSelectionRevision;
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        _scheduleInputBarMeasurement();
        return false;
      },
      child: SizeChangedLayoutNotifier(
        child: ColoredBox(
          key: _inputBarKey,
          color: Theme.of(context).scaffoldBackgroundColor,
          // A landscape keyboard, attachments and a quote can exceed the
          // available height. Keep the editor and Send reachable at the end.
          child: SingleChildScrollView(
            primary: false,
            reverse: true,
            physics: const ClampingScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              hPad,
              6,
              hPad,
              bottomInset > 0 ? bottomInset : AppSpacing.sm,
            ),
            child: ChatClearDraftButton(
              viewModel: viewModel,
              quoteInBanner: true,
              isAvailable: () => mounted && !_isComposerExpanded,
              onBeforeClear: () {
                if (_voiceInputSession != null) _invalidateVoiceInput();
              },
              onDraftChanged: () {
                if (mounted &&
                    !viewModel.isDisposed &&
                    !_isComposerExpanded &&
                    ModalRoute.of(context)?.isCurrent == true) {
                  focusNode.requestFocus();
                  _scheduleInputBarMeasurement();
                }
              },
              composerBuilder: (context, onClear, removeQuote, undoNotice) =>
                  Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (undoNotice != null) ...[
                    undoNotice,
                    const SizedBox(height: AppSpacing.xs),
                  ],
                  _buildPendingFiles(editorHeight.clamp(72.0, 160.0)),
                  _ComposerSurface(
                    focusNode: focusNode,
                    child: ChatComposerLayout(
                      key: ValueKey((viewModel, session, selection)),
                      controller: textController,
                      focusNode: focusNode,
                      readOnly: _isComposerExpanded,
                      editorHeight: editorHeight,
                      onKeyEvent: _handleComposerKeyEvent,
                      attachment: _buildAttachButton(),
                      removeQuote: removeQuote,
                      more: ChatComposerMoreMenu(
                        key: ValueKey((viewModel, session, selection)),
                        onClear: onClear,
                        onDictate: _isListening ||
                                _isComposerExpanded ||
                                !_canSendMessage() ||
                                !textController.value.composing.isCollapsed &&
                                    textController.value.composing.isValid
                            ? null
                            : () {
                                if (!mounted ||
                                    viewModel.isDisposed ||
                                    viewModel.chatSessionKey != session ||
                                    viewModel.chatSelectionRevision !=
                                        selection) {
                                  return;
                                }
                                _startListening();
                              },
                        // Selection handles can otherwise cover menu actions.
                        onOpen: () {
                          if (!textController.selection.isCollapsed) {
                            focusNode.unfocus();
                          }
                        },
                        onCalculators: viewModel.selectedChat != null &&
                                MediaQuery.sizeOf(context).width < 600
                            ? _openCompositeCalculators
                            : null,
                        onExpand: _isComposerExpanded
                            ? null
                            : () {
                                if (!mounted ||
                                    viewModel.isDisposed ||
                                    viewModel.chatSessionKey != session ||
                                    viewModel.chatSelectionRevision !=
                                        selection ||
                                    ModalRoute.of(context)?.isCurrent != true) {
                                  return;
                                }
                                _expandComposer();
                              },
                      ),
                      modelPicker:
                          viewModel.isAdmin && viewModel.shouldShowModelSelector
                              ? viewModel.canSelectModels
                                  ? _buildModelPickerButton()
                                  : _buildModelLoadingChip()
                              : null,
                      primaryAction: _buildRightButton(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _scheduleInputBarMeasurement() {
    if (!mounted || viewModel.isDisposed || _inputBarMeasurementScheduled) {
      return;
    }
    _inputBarMeasurementScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _inputBarMeasurementScheduled = false;
      if (!mounted || viewModel.isDisposed) return;
      final renderObject =
          _inputBarKey.currentContext?.findRenderObject() as RenderBox?;
      if (renderObject == null || !renderObject.hasSize) return;

      final measuredHeight = renderObject.size.height;
      if ((measuredHeight - _inputBarHeight).abs() < 0.5) return;

      setState(() => _inputBarHeight = measuredHeight);
    });
  }

  KeyEventResult _handleComposerKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.enter) {
      return KeyEventResult.ignored;
    }

    final keyboard = HardwareKeyboard.instance;
    final composing = textController.value.composing;
    if (keyboard.isShiftPressed ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed ||
        (composing.isValid && !composing.isCollapsed)) {
      return KeyEventResult.ignored;
    }

    unawaited(_sendComposerMessage());
    return KeyEventResult.handled;
  }

  bool get _canFindInChat =>
      mounted &&
      !viewModel.isDisposed &&
      viewModel.isLoggedIn &&
      viewModel.selectedChat != null &&
      !viewModel.isLoadingMessages &&
      !viewModel.isChangingBranch &&
      viewModel.messages.isNotEmpty &&
      !_isSearchOpen &&
      !_isComposerExpanded &&
      ModalRoute.of(context)?.isCurrent == true;

  KeyEventResult _handleChatKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape &&
        (_search != null || _turn != null) &&
        _canFindInChat &&
        !focusNode.hasFocus) {
      _closeNavigation();
      return KeyEventResult.handled;
    }
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    if (event.logicalKey == LogicalKeyboardKey.keyK &&
        keyboard.isControlPressed != keyboard.isMetaPressed &&
        !keyboard.isAltPressed &&
        !keyboard.isShiftPressed &&
        viewModel.isLoggedIn &&
        !viewModel.isDisposed &&
        ModalRoute.of(context)?.isCurrent == true &&
        textController.value.composing.isCollapsed) {
      unawaited(showChatHistorySwitcher(
          _historyDrawerKey.currentContext ?? context, viewModel,
          keyboard: true));
      return KeyEventResult.handled;
    }
    if (keyboard.isAltPressed || !_canFindInChat) {
      return KeyEventResult.ignored;
    }
    final composing = textController.value.composing;
    if (composing.isValid && !composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    final accelerator = keyboard.isControlPressed != keyboard.isMetaPressed;
    final search = _search;
    if (search != null &&
        ((event.logicalKey == LogicalKeyboardKey.f3 &&
                !keyboard.isControlPressed &&
                !keyboard.isMetaPressed) ||
            (accelerator && event.logicalKey == LogicalKeyboardKey.keyG))) {
      _stepSearch(search, keyboard.isShiftPressed ? -1 : 1);
      return KeyEventResult.handled;
    }
    if (!accelerator ||
        keyboard.isShiftPressed ||
        event.logicalKey != LogicalKeyboardKey.keyF) {
      return KeyEventResult.ignored;
    }
    unawaited(_openChatSearch());
    return KeyEventResult.handled;
  }

  void _stepSearch(ChatSearchNavigation search, int step) {
    if (_search != search ||
        !_canFindInChat ||
        !search.isCurrent(viewModel) ||
        search.count < 2) {
      return;
    }
    _chatFocus.requestFocus();
    setState(() => _search = search.move(viewModel, step));
  }

  Future<void> _openChatSearch() async {
    if (!_canFindInChat) return;
    final previous = _search?.selection;
    _isSearchOpen = true;
    final ChatSearchSelection? result;
    try {
      result = await showChatSearchSheet(
        context,
        viewModel,
        initialQuery: previous?.query ?? '',
        initialFilter: previous?.filter ?? ChatMessageSearchFilter.all,
        initialMatch: previous?.match,
        newestFirst: previous?.newestFirst ?? false,
      );
    } finally {
      _isSearchOpen = false;
    }
    if (result == null || !_canFindInChat) return;
    final navigation = ChatSearchNavigation.locate(viewModel, result);
    _chatFocus.requestFocus();
    setState(() {
      _turn = null;
      _search = navigation;
    });
  }

  Future<void> _openTurns() async {
    if (!_canFindInChat) return;
    _isSearchOpen = true;
    final ChatTurnNavigation? target;
    try {
      target =
          await showChatTurns(context, viewModel, selectedIndex: _turn?.index);
    } finally {
      _isSearchOpen = false;
    }
    if (target != null) _goToTurn(target);
  }

  void _goToTurn(ChatTurnNavigation target) {
    if (!_canFindInChat || !target.isCurrent(viewModel)) return;
    _chatFocus.requestFocus();
    setState(() {
      _search = null;
      _turn = target;
    });
  }

  void _closeNavigation() {
    if (mounted && (_search != null || _turn != null)) {
      setState(() {
        _search = null;
        _turn = null;
      });
    }
  }

  Future<void> _expandComposer() async {
    if (!mounted ||
        viewModel.isDisposed ||
        !viewModel.isLoggedIn ||
        _isComposerExpanded ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    if (_voiceInputSession != null) _invalidateVoiceInput();
    final session = viewModel.chatSessionKey;
    final selection = viewModel.chatSelectionRevision;
    setState(() => _isComposerExpanded = true);
    try {
      await showExpandedChatComposer(context, viewModel);
    } finally {
      if (mounted) {
        setState(() => _isComposerExpanded = false);
        _scheduleInputBarMeasurement();
        if (!viewModel.isDisposed &&
            viewModel.isLoggedIn &&
            viewModel.chatSessionKey == session &&
            viewModel.chatSelectionRevision == selection &&
            ModalRoute.of(context)?.isCurrent == true) {
          // The inline field must first rebuild with canRequestFocus restored.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted &&
                !viewModel.isDisposed &&
                viewModel.isLoggedIn &&
                !_isComposerExpanded &&
                viewModel.chatSessionKey == session &&
                viewModel.chatSelectionRevision == selection &&
                ModalRoute.of(context)?.isCurrent == true) {
              focusNode.requestFocus();
            }
          });
        }
      }
    }
  }

  Future<void> _sendComposerMessage() async {
    if (!mounted ||
        viewModel.isDisposed ||
        !viewModel.isLoggedIn ||
        _isComposerExpanded ||
        !_canSendMessage()) {
      return;
    }
    final owner = ModalRoute.of(context);
    if (owner == null || !owner.isCurrent) return;
    final session = viewModel.chatSessionKey;
    final selection = viewModel.chatSelectionRevision;
    final scope = (session, selection);
    if (_composerSubmission?.scope == scope) return;
    final submission = (scope: scope, token: Object());
    _composerSubmission = submission;

    try {
      if (_voiceInputSession != null) _invalidateVoiceInput();
      final controller = textController;
      final draft = controller.text;
      final attachments = List<ChatFile>.of(viewModel.pendingFiles);
      final issue = checkChatInputs(
        draft,
        hasOtherContext:
            viewModel.messages.isNotEmpty || attachments.isNotEmpty,
      );
      if (issue != null) {
        final replacement = viewModel.composerReplacementRevision;
        final chatId = viewModel.selectedChat?.id;
        bool isCurrent() =>
            mounted &&
            owner.isActive &&
            !viewModel.isDisposed &&
            viewModel.isLoggedIn &&
            viewModel.chatSessionKey == session &&
            viewModel.chatSelectionRevision == selection &&
            viewModel.composerReplacementRevision == replacement &&
            viewModel.selectedChat?.id == chatId &&
            controller.text == draft &&
            listEquals(viewModel.pendingFiles, attachments) &&
            _canSendMessage();

        final send = await showChatInputCheck(
          context,
          issue: issue,
          changes: Listenable.merge([
            viewModel,
            viewModel.disposalListenable,
            controller,
          ]),
          isCurrent: isCurrent,
        );
        if (!isCurrent() || !owner.isCurrent) return;
        if (!send) {
          focusNode.requestFocus();
          return;
        }
      }

      // Keep keyboard focus at submission time; a late response must not focus
      // the composer in a different conversation or a newly opened route.
      _closeNavigation();
      focusNode.requestFocus();
      await viewModel.sendComposerMessage();
    } finally {
      if (_composerSubmission == submission) _composerSubmission = null;
    }
  }

  bool get _hasComposerContent =>
      textController.text.trim().isNotEmpty ||
      viewModel.pendingFiles.isNotEmpty;

  bool _canSendMessage() {
    return !viewModel.isSendingMessage &&
        !viewModel.isLoadingMessages &&
        !viewModel.isChangingBranch &&
        !viewModel.isUploadingFile &&
        _hasComposerContent;
  }

  Widget _buildModelPickerButton() {
    final scheme = Theme.of(context).colorScheme;
    final selectedModel = viewModel.selectedModel;
    final label = selectedModel?.name ??
        S.maybeOf(context)?.Chat_select_model ??
        'Select model';

    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 220),
        child: SizedBox(
          width: double.infinity,
          child: Material(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              onTap: viewModel.isSendingMessage
                  ? null
                  : () {
                      AppHaptics.light();
                      _showModelPickerSheet();
                    },
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _closeSheet(BuildContext context) {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.pop(context);
  }

  Widget _buildModelLoadingChip() {
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                S.maybeOf(context)?.Chat_models ?? 'Models',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRightButton() {
    final scheme = Theme.of(context).colorScheme;
    if (viewModel.isChangingBranch) {
      return SizedBox.square(
        dimension: 48,
        child: Center(
          child: SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              semanticsLabel: S.maybeOf(context)?.Chat_changing_conversation ??
                  'Changing conversation',
            ),
          ),
        ),
      );
    }
    if (viewModel.isSendingMessage) {
      final strings = S.maybeOf(context);
      final stopping = viewModel.isStoppingResponse;
      final saving = viewModel.isFinalizingResponse;
      final canStop = !stopping && !saving;
      final label = stopping
          ? strings?.Chat_stopping ?? 'Stopping…'
          : saving
              ? strings?.Chat_saving_response ?? 'Saving response…'
              : strings?.Chat_stop_generating ?? 'Stop generating';
      final session = viewModel.chatSessionKey;
      final message = viewModel.messages.lastOrNull;
      return Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: Semantics(
          button: true,
          enabled: canStop,
          liveRegion: true,
          label: canStop
              ? strings?.Chat_generating_response_stop ??
                  'Generating response. Stop generating'
              : label,
          child: Pressable(
            key: const ValueKey('chat-stop-generating'),
            haptic: true,
            borderRadius: BorderRadius.circular(AppRadii.sheet),
            onTap: !canStop
                ? null
                : () {
                    if (mounted &&
                        !viewModel.isDisposed &&
                        session == viewModel.chatSessionKey &&
                        identical(message, viewModel.messages.lastOrNull)) {
                      viewModel.stopGenerating();
                    }
                  },
            child: SizedBox.square(
              dimension: 48,
              child: Center(
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: canStop
                        ? scheme.primary
                        : scheme.surfaceContainerHighest,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    saving
                        ? Icons.cloud_upload_outlined
                        : stopping
                            ? Icons.hourglass_top_rounded
                            : Icons.stop_rounded,
                    color: canStop ? scheme.onPrimary : scheme.onSurfaceVariant,
                    size: canStop ? 24 : 20,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    if (_isListening) {
      final reduceMotion =
          MediaQuery.maybeOf(context)?.disableAnimations ?? false;
      final stopButton = Pressable(
        haptic: true,
        borderRadius: BorderRadius.circular(AppRadii.md),
        onTap: _stopListening,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: scheme.error,
            borderRadius: BorderRadius.circular(AppRadii.md),
          ),
          child: Icon(Icons.stop_rounded, color: scheme.onError, size: 20),
        ),
      );
      final accessibleStopButton = Tooltip(
        message:
            S.maybeOf(context)?.Chat_stop_voice_input ?? 'Stop voice input',
        child: Semantics(
          button: true,
          label:
              S.maybeOf(context)?.Chat_stop_voice_input ?? 'Stop voice input',
          child: stopButton,
        ),
      );
      if (reduceMotion) return accessibleStopButton;
      return ScaleTransition(
        scale: _pulseAnimation,
        child: accessibleStopButton,
      );
    }
    // Keep a pending send in place during uploads. Changing the command
    // under a held pointer must never turn a microphone tap into a send.
    final send = _hasComposerContent;
    final enabled = !viewModel.isUploadingFile && !viewModel.isLoadingMessages;
    final session = viewModel.chatSessionKey;
    final selection = viewModel.chatSelectionRevision;
    final strings = S.maybeOf(context);
    final label = send
        ? strings?.Chat_send_message ?? 'Send message'
        : strings?.Chat_start_voice_input ?? 'Start voice input';
    void activate() {
      if (!mounted ||
          viewModel.isDisposed ||
          viewModel.chatSessionKey != session ||
          viewModel.chatSelectionRevision != selection ||
          send != _hasComposerContent) {
        return;
      }
      if (send) {
        _sendComposerMessage();
      } else {
        _startListening();
      }
    }

    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: label,
        child: Pressable(
          key: ValueKey((session, selection, send)),
          borderRadius: BorderRadius.circular(AppRadii.sheet),
          haptic: true,
          onTap: enabled ? activate : null,
          child: Container(
            width: 48,
            height: 48,
            padding: const EdgeInsets.all(3),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: !enabled
                    ? scheme.surfaceContainerHighest
                    : send
                        ? scheme.primary
                        : scheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                send ? Icons.arrow_upward_rounded : Icons.mic_none_rounded,
                size: send ? 24 : 22,
                color: !enabled
                    ? scheme.onSurfaceVariant
                    : send
                        ? scheme.onPrimary
                        : scheme.onPrimaryContainer,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAttachButton() {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: S.maybeOf(context)?.Chat_add_attachment ?? 'Add attachment',
      child: Semantics(
        button: true,
        label: S.maybeOf(context)?.Chat_add_attachment ?? 'Add attachment',
        child: Pressable(
          borderRadius: BorderRadius.circular(AppRadii.md),
          haptic: true,
          onTap: viewModel.isUploadingFile ||
                  viewModel.isSendingMessage ||
                  viewModel.isChangingBranch
              ? null
              : _showAttachmentSheet,
          child: SizedBox(
            width: 48,
            height: 48,
            child: viewModel.isUploadingFile
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Center(
                    child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(7),
                      child: Icon(Icons.add_rounded,
                          size: 21, color: scheme.onSurface),
                    ),
                  )),
          ),
        ),
      ),
    );
  }

  void _showModelPickerSheet() {
    FocusManager.instance.primaryFocus?.unfocus();
    final models = List<ChatModel>.from(viewModel.models);
    final selectedId = viewModel.selectedModel?.id;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  S.maybeOf(context)?.Chat_select_model ?? 'Select model',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 18),
                Flexible(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * 0.55,
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest
                            .withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: ListView.separated(
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: models.length,
                        separatorBuilder: (_, __) => Divider(
                          height: 1,
                          indent: 20,
                          endIndent: 20,
                          color: Colors.grey.shade300,
                        ),
                        itemBuilder: (context, index) {
                          final model = models[index];
                          final isSelected = model.id == selectedId;
                          final showId = model.id != model.name;

                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 20,
                            ),
                            title: Text(
                              model.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                            subtitle: showId
                                ? Text(
                                    model.id,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  )
                                : null,
                            trailing: isSelected
                                ? Icon(
                                    Icons.check_rounded,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                  )
                                : null,
                            onTap: () {
                              _closeSheet(context);
                              viewModel.selectModel(model);
                            },
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showAttachmentSheet() {
    FocusManager.instance.primaryFocus?.unfocus();
    showModalBottomSheet(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: Text(
                  S.maybeOf(context)?.Chat_photo_library ?? 'Photo Library',
                ),
                onTap: () {
                  _closeSheet(sheetContext);
                  viewModel.pickAndUploadImages(ImageSource.gallery);
                },
              ),
              if (PlatformSupport.cameraCapture)
                ListTile(
                  leading: const Icon(Icons.camera_alt_outlined),
                  title: Text(S.maybeOf(context)?.Chat_camera ?? 'Camera'),
                  onTap: () {
                    _closeSheet(sheetContext);
                    viewModel.pickAndUploadImages(ImageSource.camera);
                  },
                ),
              ListTile(
                leading: const Icon(Icons.insert_drive_file_outlined),
                title: Text(S.maybeOf(context)?.Chat_files ?? 'Files'),
                onTap: () {
                  _closeSheet(sheetContext);
                  viewModel.pickAndUploadFiles();
                },
              ),
              ListTile(
                leading: viewModel.isLoadingKnowledge
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.library_books_outlined),
                title: Text(S.maybeOf(context)?.Chat_knowledge ?? 'Knowledge'),
                subtitle: Text(
                  S.maybeOf(context)?.Chat_attach_knowledge_sources ??
                      'Attach RAG sources',
                ),
                enabled: !viewModel.isLoadingKnowledge,
                onTap: () {
                  _closeSheet(sheetContext);
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) _showKnowledgePickerSheet();
                  });
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  void _showKnowledgePickerSheet() {
    if (viewModel.knowledgeBases.isEmpty && !viewModel.isLoadingKnowledge) {
      viewModel.fetchKnowledgeBases();
    }

    final searchController = TextEditingController();
    var query = '';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Consumer<ChatViewModel>(
              builder: (context, chat, _) {
                final lowerQuery = query.trim().toLowerCase();
                final knowledgeItems = chat.knowledgeBases.where((item) {
                  if (lowerQuery.isEmpty) return true;
                  final text =
                      '${item.name} ${item.description} ${item.files.map((f) => f.name).join(' ')}'
                          .toLowerCase();
                  return text.contains(lowerQuery);
                }).toList();

                return SafeArea(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      20,
                      0,
                      20,
                      MediaQuery.of(sheetContext).viewInsets.bottom + 20,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight:
                            MediaQuery.sizeOf(sheetContext).height * 0.75,
                      ),
                      child: CustomScrollView(
                        shrinkWrap: true,
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        slivers: [
                          SliverToBoxAdapter(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        S.maybeOf(context)?.Chat_knowledge ??
                                            'Knowledge',
                                        style: const TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: S
                                              .maybeOf(context)
                                              ?.Chat_refresh_knowledge ??
                                          'Refresh knowledge',
                                      icon: const Icon(Icons.refresh_rounded),
                                      onPressed: chat.isLoadingKnowledge
                                          ? null
                                          : chat.fetchKnowledgeBases,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                TextField(
                                  controller: searchController,
                                  decoration: InputDecoration(
                                    hintText: S
                                            .maybeOf(context)
                                            ?.Chat_search_knowledge ??
                                        'Search knowledge',
                                    prefixIcon: const Icon(
                                      Icons.search_rounded,
                                    ),
                                    suffixIcon: query.isEmpty
                                        ? null
                                        : IconButton(
                                            tooltip: S
                                                    .maybeOf(context)
                                                    ?.Chat_clear_search ??
                                                'Clear search',
                                            icon: const Icon(
                                              Icons.close_rounded,
                                            ),
                                            onPressed: () {
                                              searchController.clear();
                                              setSheetState(() => query = '');
                                            },
                                          ),
                                    filled: true,
                                    fillColor: Theme.of(context)
                                        .colorScheme
                                        .surfaceContainerHighest
                                        .withValues(alpha: 0.55),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(16),
                                      borderSide: BorderSide.none,
                                    ),
                                  ),
                                  onChanged: (value) =>
                                      setSheetState(() => query = value),
                                ),
                                const SizedBox(height: 14),
                              ],
                            ),
                          ),
                          if (chat.isLoadingKnowledge)
                            const SliverToBoxAdapter(
                              child: SizedBox(
                                height: 96,
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              ),
                            )
                          else if (knowledgeItems.isEmpty)
                            SliverToBoxAdapter(
                              child: Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Text(
                                    S
                                            .maybeOf(context)
                                            ?.Chat_no_knowledge_sources ??
                                        'No knowledge sources found',
                                    style: TextStyle(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                            )
                          else
                            SliverList.separated(
                              itemCount: knowledgeItems.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final knowledge = knowledgeItems[index];
                                return _KnowledgePickerCard(
                                  knowledge: knowledge,
                                  viewModel: chat,
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    ).whenComplete(() {
      FocusManager.instance.primaryFocus?.unfocus();
      searchController.dispose();
    });
  }

  static bool _isImageFile(ChatFile file) {
    final ext = file.name.split('.').last.toLowerCase();
    return {'jpg', 'jpeg', 'png', 'gif', 'webp', 'heic', 'bmp'}.contains(ext);
  }

  Widget _buildPendingFiles(double maxPreviewHeight) {
    final scheme = Theme.of(context).colorScheme;
    final pending = viewModel.pendingFiles;
    final uploading = viewModel.uploadingFileNames;
    final failed = viewModel.failedUploads;
    if (pending.isEmpty && uploading.isEmpty && failed.isEmpty) {
      return const SizedBox.shrink();
    }

    final strings = S.maybeOf(context);
    final images = pending.where(_isImageFile).toList();
    final files = pending.where((file) => !_isImageFile(file)).toList();
    final attachmentCount = pending.length + uploading.length;
    final summary = [
      if (attachmentCount > 0)
        strings?.Chat_attachment_count(attachmentCount) ??
            '$attachmentCount attachment${attachmentCount == 1 ? '' : 's'}',
      if (failed.isNotEmpty)
        strings?.Chat_failed_upload_count(failed.length) ??
            '${failed.length} failed',
    ].join(' · ');

    return Container(
      width: ChatLayout.contentWidthFor(MediaQuery.sizeOf(context).width),
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Icon(
                  Icons.attach_file_rounded,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    summary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (!viewModel.isSendingMessage &&
                    (pending.isNotEmpty || failed.isNotEmpty))
                  TextButton(
                    onPressed: viewModel.isUploadingFile
                        ? null
                        : viewModel.clearPendingFiles,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: Text(strings?.Chat_clear ?? 'Clear'),
                  ),
              ],
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxPreviewHeight),
            child: SingleChildScrollView(
              primary: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final failure in failed) _buildFailedUpload(failure),
                  if (images.isNotEmpty)
                    SizedBox(
                      height: 90,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: images.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (_, i) =>
                            _buildPendingImageThumb(images[i]),
                      ),
                    ),
                  if (images.isNotEmpty && files.isNotEmpty)
                    const SizedBox(height: 6),
                  if (files.isNotEmpty || uploading.isNotEmpty)
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ...uploading.map(_buildUploadingAttachmentChip),
                        ...files.map(_buildPendingFileChip),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFailedUpload(FailedChatAttachment upload) {
    final strings = S.maybeOf(context);
    final scheme = Theme.of(context).colorScheme;
    final canEdit = !viewModel.isSendingMessage && !viewModel.isUploadingFile;
    const actionSize = BoxConstraints.tightFor(width: 48, height: 48);
    return Padding(
      key: ObjectKey(upload),
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        child: Padding(
          padding: const EdgeInsetsDirectional.only(start: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      upload.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: scheme.onErrorContainer),
                    ),
                    Tooltip(
                      message: upload.failure.message,
                      child: Text(
                        strings?.Chat_upload_failed ?? 'Upload failed',
                        style: TextStyle(color: scheme.onErrorContainer),
                      ),
                    ),
                  ],
                ),
              ),
              if (upload.failure.retryable)
                IconButton(
                  tooltip: strings?.Chat_retry_upload(upload.name) ??
                      'Retry upload for ${upload.name}',
                  icon: const Icon(Icons.refresh_rounded),
                  color: scheme.onErrorContainer,
                  constraints: actionSize,
                  onPressed: canEdit
                      ? () => viewModel.retryAttachmentUpload(upload)
                      : null,
                ),
              IconButton(
                tooltip: strings?.Chat_remove_attachment(upload.name) ??
                    'Remove ${upload.name}',
                icon: const Icon(Icons.close_rounded),
                color: scheme.onErrorContainer,
                constraints: actionSize,
                onPressed:
                    canEdit ? () => viewModel.removeFailedUpload(upload) : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUploadingAttachmentChip(String name) {
    return Chip(
      avatar: const SizedBox.square(
        dimension: 16,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
      label: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _buildPendingFileChip(ChatFile file) {
    final detail = _pendingFileDetail(file);
    return InputChip(
      avatar: Icon(_pendingFileIcon(file), size: 18),
      label: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 220),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(file.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            if (detail.isNotEmpty)
              Text(
                detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
      onDeleted: viewModel.isSendingMessage
          ? null
          : () => viewModel.removePendingFile(file),
    );
  }

  String _pendingFileDetail(ChatFile file) {
    if (file.isKnowledgeCollection) {
      return S.maybeOf(context)?.Chat_knowledge_collection ??
          'Knowledge collection';
    }
    if (file.isKnowledgeFile) {
      return S.maybeOf(context)?.Chat_knowledge_file ?? 'Knowledge file';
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

  IconData _pendingFileIcon(ChatFile file) {
    if (file.isKnowledgeCollection) return Icons.library_books_outlined;
    if (file.isKnowledgeFile) return Icons.description_outlined;
    return Icons.insert_drive_file_outlined;
  }

  Widget _buildPendingImageThumb(ChatFile file) {
    final sessionKey = viewModel.chatSessionKey;
    return PendingImageAttachment(
      file: file,
      bytes: viewModel.pendingImageBytes[file.id],
      sessionListenable: viewModel,
      isAvailable: () =>
          viewModel.isLoggedIn &&
          viewModel.chatSessionKey == sessionKey &&
          viewModel.pendingFiles.any((pending) => pending.id == file.id),
      onRemove: viewModel.isSendingMessage
          ? null
          : () {
              if (!viewModel.isLoggedIn ||
                  viewModel.chatSessionKey != sessionKey ||
                  viewModel.isSendingMessage) {
                return;
              }
              AppHaptics.light();
              viewModel.removePendingFile(file);
            },
    );
  }

  void _openCompositeCalculators() {
    if (!mounted ||
        viewModel.isDisposed ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    if (_voiceInputSession != null) _invalidateVoiceInput();
    focusNode.unfocus();
    AppHaptics.light();
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ToolPage()),
    );
  }

  Future<void> _openLogin() async {
    final user = await Navigator.push<User>(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage()),
    );
    if (user == null || !mounted) return;

    AppHaptics.light();
    await viewModel.checkAuthStatus();
    if (!mounted || !viewModel.isLoggedIn) return;
    await Future.wait([viewModel.fetchChats(), viewModel.fetchTools()]);
  }
}

class _ComposerSurface extends StatelessWidget {
  const _ComposerSurface({required this.focusNode, required this.child});

  final FocusNode focusNode;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: focusNode,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: child,
      ),
      builder: (context, child) => AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(AppRadii.sheet),
          border: Border.all(
            color: focusNode.hasFocus ? scheme.primary : scheme.outlineVariant,
          ),
          boxShadow: [
            if (focusNode.hasFocus)
              BoxShadow(
                  color: scheme.primary.withValues(alpha: .09),
                  spreadRadius: 3),
            BoxShadow(
              color: scheme.shadow.withValues(alpha: 0.08),
              offset: const Offset(0, 5),
              blurRadius: 18,
            ),
          ],
        ),
        child: child,
      ),
    );
  }
}
