import 'dart:async';

import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/auth/entities/user.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_configuration.dart';
import 'package:domain/chat/entities/chat_file.dart';
import 'package:domain/chat/entities/chat_folder.dart';
import 'package:domain/chat/entities/chat_knowledge.dart';
import 'package:domain/chat/entities/chat_model.dart';
import 'package:domain/chat/entities/chat_quota.dart';
import 'package:domain/chat/entities/chat_stream_event.dart';
import 'package:domain/chat/entities/chat_tool.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/chat/model/chat_error.dart';
import 'package:swiftcomp/util/others.dart';

class FakeChatUseCase extends Fake implements ChatUseCase {
  final Map<String, Future<List<Message>>> messageLoads = {};
  Future<List<Message>> Function(Chat chat)? fetchMessagesHandler;
  List<ChatTool> toolsToFetch = <ChatTool>[];
  List<ChatModel> modelsToFetch = <ChatModel>[];
  ChatConfiguration configurationToFetch = const ChatConfiguration();
  Future<Chat> Function(Message message)? createChatHandler;
  Future<List<Chat>> Function({int? page})? fetchChatsHandler;
  Stream<ChatStreamEvent> Function(
    List<Message> messages,
    Chat chat,
    String id, {
    List<String> toolIds,
    ChatModel? model,
  })? sendMessagesHandler;
  Object? persistMessagesError;
  Future<void> Function()? saveAnswer;
  final List<List<Message>> persistedSnapshots = <List<Message>>[];

  int createChatCalls = 0;
  int sendMessagesCalls = 0;

  @override
  Future<List<Message>> fetchMessages(Chat chat) {
    final handler = fetchMessagesHandler;
    if (handler != null) return handler(chat);
    return messageLoads[chat.id] ?? Future.value(<Message>[]);
  }

  @override
  Future<Chat> createChat(Message message) {
    createChatCalls++;
    final handler = createChatHandler;
    if (handler == null) throw StateError('createChatHandler not set');
    return handler(message);
  }

  @override
  Future<List<Chat>> fetchChats({int? page}) {
    return fetchChatsHandler?.call(page: page) ?? Future.value(<Chat>[]);
  }

  @override
  Future<List<Chat>> fetchPinnedChats() async => <Chat>[];

  @override
  Future<List<ChatFolder>> fetchFolders() async => <ChatFolder>[];

  @override
  Stream<ChatStreamEvent> sendMessages(
    List<Message> messages,
    Chat chat,
    String id, {
    List<String> toolIds = const [],
    ChatModel? model,
  }) {
    sendMessagesCalls++;
    final handler = sendMessagesHandler;
    if (handler == null) return const Stream<ChatStreamEvent>.empty();
    return handler(
      messages,
      chat,
      id,
      toolIds: toolIds,
      model: model,
    );
  }

  @override
  Future<void> updateChatMessage(Message message, Chat chat) async {}

  @override
  Future<void> persistMessages(List<Message> messages, Chat chat) async {
    persistedSnapshots.add(
      messages.map((message) => Message.fromJson(message.toJson())).toList(),
    );
    final error = persistMessagesError;
    if (error != null) throw error;
    if (messages.lastOrNull?.isDone == true) await saveAnswer?.call();
  }

  @override
  Future<List<ChatTool>> fetchTools() async => toolsToFetch;

  @override
  Future<List<ChatModel>> fetchModels() async => modelsToFetch;

  @override
  Future<ChatConfiguration> fetchChatConfiguration() async =>
      configurationToFetch;

  @override
  Future<List<ChatKnowledge>> fetchKnowledgeBases() async => <ChatKnowledge>[];

  @override
  Future<ChatFile> uploadChatFile({
    required String name,
    required int size,
    String? path,
    List<int>? bytes,
  }) async {
    return ChatFile(id: 'file-id', name: name, url: '', size: size);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ChatViewModel', () {
    late FakeChatUseCase chatUseCase;
    late ChatViewModel viewModel;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await SharedPreferencesHelper.init();
      chatUseCase = FakeChatUseCase();
      viewModel = ChatViewModel(
        chatUseCase: chatUseCase,
        authUseCase: MockAuthUseCase(),
        userUserCase: MockUserUseCase(),
      );
    });

    tearDown(() {
      viewModel.dispose();
    });

    void respondWith(Stream<ChatStreamEvent> stream) {
      chatUseCase.sendMessagesHandler = (
        messages,
        chat,
        id, {
        List<String> toolIds = const [],
        ChatModel? model,
      }) =>
          stream;
    }

    Future<void> afterStreamBatch() =>
        Future<void>.delayed(const Duration(milliseconds: 100));

    test('selectChat ignores stale message loads', () async {
      final chatA = Chat(id: 'a', title: 'A');
      final chatB = Chat(id: 'b', title: 'B');
      final completerA = Completer<List<Message>>();
      final completerB = Completer<List<Message>>();

      chatUseCase.messageLoads[chatA.id] = completerA.future;
      chatUseCase.messageLoads[chatB.id] = completerB.future;

      final firstLoad = viewModel.selectChat(chatA);
      final secondLoad = viewModel.selectChat(chatB);

      completerB.complete([Message(role: 'user', content: 'from b')]);
      await secondLoad;

      completerA.complete([Message(role: 'user', content: 'from a')]);
      await firstLoad;

      expect(viewModel.selectedChat?.id, 'b');
      expect(viewModel.messages, hasLength(1));
      expect(viewModel.messages.single.content, 'from b');
      expect(viewModel.isLoadingMessages, false);
    });

    test('selectChat exposes a typed network error and retries safely',
        () async {
      final chat = Chat(id: 'retry-chat', title: 'Retry chat');
      var attempts = 0;
      chatUseCase.fetchMessagesHandler = (_) async {
        attempts++;
        if (attempts == 1) {
          throw Exception('SocketException: connection reset');
        }
        return <Message>[
          Message(role: 'assistant', content: 'Recovered conversation'),
        ];
      };

      await viewModel.selectChat(chat);

      final error = viewModel.activeError;
      expect(error, isNotNull);
      expect(error!.failure.type, ChatErrorType.network);
      expect(error.canRetry, true);
      expect(viewModel.messages, isEmpty);

      await viewModel.retryError(error.id);

      expect(attempts, 2);
      expect(viewModel.activeError, isNull);
      expect(viewModel.messages.single.content, 'Recovered conversation');
      expect(viewModel.isLoadingMessages, false);
    });

    test('old device counters do not block server-authorized chat', () async {
      final today = DateTime.now().toIso8601String().substring(0, 10);
      SharedPreferences.setMockInitialValues({
        'chat_last_reset': today,
        'chat_count': 50,
      });

      chatUseCase.createChatHandler =
          (_) async => Chat(id: 'quota-upgrade-chat', title: 'Question');
      chatUseCase.sendMessagesHandler = (
        messages,
        chat,
        id, {
        List<String> toolIds = const [],
        ChatModel? model,
      }) =>
          Stream.value(const ChatStreamEvent(content: 'Answer'));

      await viewModel.sendInputMessage('hello');

      expect(viewModel.messages.last.content, 'Answer');
      expect(viewModel.activeError, isNull);
      expect(chatUseCase.createChatCalls, 1);
      expect(chatUseCase.sendMessagesCalls, 1);
      expect((await SharedPreferences.getInstance()).getInt('chat_count'), 50);
    });

    test('attachment state is bounded and exposed as read-only', () {
      viewModel.isLoggedIn = true;
      for (var index = 0; index < 11; index++) {
        viewModel.toggleKnowledgeCollection(
          ChatKnowledge(id: 'source-$index', name: 'Source $index'),
        );
      }

      expect(viewModel.pendingFiles, hasLength(10));
      expect(
        viewModel.errorMessage,
        'Attachment limit reached (10).',
      );
      expect(
        () => viewModel.pendingFiles.add(
          const ChatFile(id: 'extra', name: 'Extra', url: ''),
        ),
        throwsUnsupportedError,
      );

      viewModel.clearPendingFiles();
      expect(viewModel.pendingFiles, isEmpty);
    });

    test('fetchTools uses the CompositesAI workspace model for non-admin users',
        () async {
      chatUseCase.toolsToFetch = const [
        ChatTool(id: 'tool-a', name: 'Tool A'),
        ChatTool(id: 'tool-b', name: 'Tool B'),
      ];
      chatUseCase.modelsToFetch = [
        ChatModel.fromJson({
          'id': ChatModel.defaultModelId,
          'name': 'CompositesAI',
          'meta': {
            'toolIds': ['tool-a'],
            'suggestion_prompts': [
              {'content': 'Composites workspace prompt'},
            ],
          },
        }),
        ChatModel(
          id: 'gpt-4.1',
          name: 'GPT-4.1',
          rawJson: const {'id': 'gpt-4.1'},
          toolIds: const ['tool-b'],
        ),
      ];
      chatUseCase.configurationToFetch = const ChatConfiguration(
        defaultModelIds: ['gpt-4.1'],
        defaultPrompts: ['Web prompt one', 'Web prompt two'],
      );
      viewModel.isLoggedIn = true;

      await viewModel.fetchTools();

      expect(viewModel.selectedModel?.id, ChatModel.defaultModelId);
      expect(viewModel.selectedToolIds, {'tool-a'});
      expect(viewModel.defaultQuestions, hasLength(5));
      expect(viewModel.defaultQuestions.first, 'Composites workspace prompt');
      expect(
        viewModel.defaultQuestions.skip(1),
        containsAll(<String>[
          'What are the main differences between carbon-fiber and glass-fiber composites?',
          "How do I estimate a unidirectional composite's longitudinal Young's modulus using the rule of mixtures?",
          'What causes delamination in composite laminates, and how can it be prevented?',
          'How do fiber orientation and stacking sequence affect laminate performance?',
        ]),
      );
    });

    test('model prompt suggestions override global web prompts', () async {
      chatUseCase.modelsToFetch = [
        ChatModel.fromJson({
          'id': ChatModel.defaultModelId,
          'name': 'CompositesAI',
          'meta': {
            'suggestion_prompts': [
              {'content': 'Model-specific prompt'},
            ],
          },
        }),
      ];
      chatUseCase.configurationToFetch = const ChatConfiguration(
        defaultModelIds: ['gpt-4.1'],
        defaultPrompts: ['Global prompt'],
      );
      viewModel.isLoggedIn = true;

      await viewModel.fetchTools();

      expect(viewModel.defaultQuestions, hasLength(5));
      expect(viewModel.defaultQuestions.first, 'Model-specific prompt');
    });

    test('suggested prompts are unique and limited to five', () async {
      chatUseCase.modelsToFetch = [
        ChatModel.fromJson({
          'id': ChatModel.defaultModelId,
          'name': 'CompositesAI',
          'meta': {
            'suggestion_prompts': [
              {'content': 'Prompt one'},
              {'content': ' prompt one '},
              {'content': 'Prompt two'},
              {'content': 'Prompt three'},
              {'content': 'Prompt four'},
              {'content': 'Prompt five'},
              {'content': 'Prompt six'},
            ],
          },
        }),
      ];
      viewModel.isLoggedIn = true;

      await viewModel.fetchTools();

      expect(viewModel.defaultQuestions, [
        'Prompt one',
        'Prompt two',
        'Prompt three',
        'Prompt four',
        'Prompt five',
      ]);
    });

    test('admin users still start with the configured web default model',
        () async {
      chatUseCase.modelsToFetch = [
        ChatModel.fallback(
          id: ChatModel.defaultModelId,
          name: 'CompositesAI',
        ),
        ChatModel.fallback(id: 'gpt-4.1', name: 'GPT-4.1'),
      ];
      chatUseCase.configurationToFetch = const ChatConfiguration(
        defaultModelIds: ['gpt-4.1'],
      );
      viewModel
        ..isLoggedIn = true
        ..user = User(email: 'admin@example.com', isAdmin: true);

      await viewModel.fetchTools();

      expect(viewModel.selectedModel?.id, 'gpt-4.1');
    });

    test('sendInputMessage keeps new chat selected if refreshed list omits it',
        () async {
      final newChat = Chat(id: 'new-chat', title: 'hello');

      chatUseCase.createChatHandler = (_) async => newChat;
      chatUseCase.fetchChatsHandler = ({int? page}) async => <Chat>[];
      chatUseCase.sendMessagesHandler = (
        messages,
        chat,
        id, {
        List<String> toolIds = const [],
        ChatModel? model,
      }) {
        return Stream<ChatStreamEvent>.fromIterable([
          ChatStreamEvent(content: 'response'),
        ]);
      };

      await viewModel.sendInputMessage('hello');

      expect(viewModel.selectedChat?.id, 'new-chat');
      expect(viewModel.chats.map((chat) => chat.id), contains('new-chat'));
      expect(viewModel.messages.last.content, 'response');
    });

    test('the first tool and text update immediately, only later deltas batch',
        () async {
      viewModel.selectedChat = Chat(id: 'stream', title: 'Stream');
      final listening = Completer<void>();
      final events = StreamController<ChatStreamEvent>(
          sync: true, onListen: listening.complete);
      respondWith(events.stream);
      final send = viewModel.sendInputMessage('Question');
      await listening.future;

      var globalUpdates = 0;
      final frames = <(String, int)>[];
      viewModel.addListener(() => globalUpdates++);
      viewModel.responseUpdates.addListener(() {
        final answer = viewModel.messages.last;
        frames.add((answer.content, answer.statusHistory.length));
      });
      events
        ..add(const ChatStreamEvent())
        ..add(const ChatStreamEvent(status: ToolStatus(hidden: true)));
      await afterStreamBatch();
      expect(frames, isEmpty);

      events.add(const ChatStreamEvent(
          status: ToolStatus(action: 'web_search', done: false)));
      expect(frames, [('', 1)]);
      events.add(const ChatStreamEvent(
          status: ToolStatus(action: 'web_search', done: true)));
      expect(frames, hasLength(1));
      events.add(const ChatStreamEvent(content: 'First'));
      expect(frames, [('', 1), ('First', 2)]);
      // The first text already included the pending tool update.
      await afterStreamBatch();
      expect(frames, hasLength(2));

      events
        ..add(const ChatStreamEvent(content: ' draft'))
        ..add(const ChatStreamEvent(content: 'Final', replacesContent: true))
        ..add(const ChatStreamEvent(content: ' answer'));
      expect(frames, hasLength(2));
      await afterStreamBatch();
      expect(frames, [('', 1), ('First', 2), ('Final answer', 2)]);
      expect(globalUpdates, 0);

      events.add(const ChatStreamEvent(content: '.'));
      await events.close();
      await send;
      expect(globalUpdates, greaterThan(0));
      expect(viewModel.messages.last.content, 'Final answer.');
      expect(viewModel.messages.last.isDone, isTrue);
      await afterStreamBatch();
      expect(frames, hasLength(3));
    });

    test('a tool-only response leaves the original prompt retryable', () async {
      viewModel.selectedChat = Chat(id: 'empty', title: 'Empty');
      respondWith(Stream.fromIterable(const [
        ChatStreamEvent(status: ToolStatus(action: 'web_search', done: false)),
        ChatStreamEvent(status: ToolStatus(action: 'web_search', done: true)),
      ]));
      await viewModel.sendInputMessage('Question');

      final question = viewModel.messages.single;
      expect(question.role, 'user');
      expect(question.childrenIds, isEmpty);
      expect(
          viewModel.activeError?.failure.operation, ChatOperation.sendMessage);
      expect(viewModel.activeError?.failure.type,
          isNot(ChatErrorType.interrupted));
      expect(viewModel.canRegenerate, isTrue);
      respondWith(Stream.value(const ChatStreamEvent(content: 'Recovered')));
      await viewModel.regenerateLastResponse();
      expect(viewModel.messages, hasLength(2));
      expect(viewModel.messages.last.parentId, question.id);
      expect(viewModel.messages.last.content, 'Recovered');
    });

    test('saving a completed answer blocks another send and stop', () async {
      viewModel.selectedChat = Chat(id: 'save', title: 'Save');
      final saving = Completer<void>();
      final save = Completer<void>();
      chatUseCase.saveAnswer = () {
        saving.complete();
        return save.future;
      };
      respondWith(Stream.value(const ChatStreamEvent(content: 'Complete')));
      final send = viewModel.sendInputMessage('Question');
      await saving.future;
      expect(chatUseCase.persistedSnapshots.last.last.content, 'Complete');
      expect(viewModel.messages.last.isDone, isTrue);
      expect(viewModel.isSendingMessage, isTrue);
      expect(viewModel.isFinalizingResponse, isTrue);
      viewModel.stopGenerating();
      await viewModel.sendInputMessage('Too soon');
      expect(viewModel.isStoppingResponse, isFalse);
      expect(viewModel.isFinalizingResponse, isTrue);
      expect(chatUseCase.sendMessagesCalls, 1);
      expect(viewModel.messages.last.statusHistory, isEmpty);
      save.complete();
      await send;
      expect(viewModel.isFinalizingResponse, isFalse);
      expect(viewModel.isSendingMessage, isFalse);
      expect(viewModel.canRegenerate, isTrue);
    });

    test('keeps a partial answer when the response stream is interrupted',
        () async {
      final chat = Chat(id: 'chat-id', title: 'Question');
      chatUseCase.createChatHandler = (_) async => chat;
      chatUseCase.sendMessagesHandler = (
        messages,
        chat,
        id, {
        List<String> toolIds = const [],
        ChatModel? model,
      }) async* {
        yield const ChatStreamEvent(content: 'Partial engineering answer');
        throw StateError('socket closed');
      };

      await viewModel.sendInputMessage('question');

      final assistant = viewModel.messages.last;
      expect(assistant.content, 'Partial engineering answer');
      expect(assistant.isDone, true);
      expect(assistant.statusHistory.last.action, 'response_interrupted');
      expect(
        viewModel.errorMessage,
        'The response was interrupted. Please try again.',
      );
      expect(viewModel.isSendingMessage, false);
    });

    test('classifies an empty network failure without leaving a ghost response',
        () async {
      final chat = Chat(id: 'network-chat', title: 'Question');
      chatUseCase.createChatHandler = (_) async => chat;
      chatUseCase.sendMessagesHandler = (
        messages,
        chat,
        id, {
        List<String> toolIds = const [],
        ChatModel? model,
      }) async* {
        throw Exception('SocketException: network is unreachable');
      };

      await viewModel.sendInputMessage('question');

      expect(viewModel.messages, hasLength(1));
      expect(viewModel.messages.single.role, 'user');
      expect(
        viewModel.activeError?.failure.type,
        ChatErrorType.network,
      );
      expect(viewModel.activeError?.title, 'Connection problem');
      expect(viewModel.isSendingMessage, false);
    });

    test('switching chats retires the stream and its pending update', () async {
      final firstChat = Chat(id: 'first-chat', title: 'First');
      final secondChat = Chat(id: 'second-chat', title: 'Second');
      final secondChatMessage =
          Message(role: 'user', content: 'Existing second-chat message');
      final listening = Completer<void>();
      final responseController = StreamController<ChatStreamEvent>(
          sync: true, onListen: listening.complete);

      chatUseCase.messageLoads[firstChat.id] =
          Future<List<Message>>.value(<Message>[]);
      chatUseCase.messageLoads[secondChat.id] =
          Future<List<Message>>.value(<Message>[secondChatMessage]);
      respondWith(responseController.stream);

      await viewModel.selectChat(firstChat);
      final sendFuture = viewModel.sendInputMessage('Question for first chat');
      await listening.future;
      var updates = 0;
      viewModel.responseUpdates.addListener(() => updates++);
      responseController
        ..add(const ChatStreamEvent(content: 'First'))
        ..add(const ChatStreamEvent(content: ' queued'));
      expect(updates, 1);
      expect(viewModel.messages.last.content, 'First queued');

      await viewModel.selectChat(secondChat);
      responseController.add(
        const ChatStreamEvent(content: 'Stale response from first chat'),
      );
      await responseController.close();
      await sendFuture;
      await afterStreamBatch();
      expect(updates, 1);

      expect(viewModel.selectedChat?.id, secondChat.id);
      expect(viewModel.messages, <Message>[secondChatMessage]);
      expect(
        viewModel.messages.map((message) => message.content),
        isNot(contains('Stale response from first chat')),
      );
      expect(viewModel.isSendingMessage, false);
      expect(viewModel.errorMessage, isNull);
    });

    test('reports history sync failure without discarding a completed answer',
        () async {
      final chat = Chat(id: 'chat-id', title: 'Question');
      chatUseCase.createChatHandler = (_) async => chat;
      chatUseCase.persistMessagesError = StateError('persistence unavailable');
      chatUseCase.sendMessagesHandler = (
        messages,
        chat,
        id, {
        List<String> toolIds = const [],
        ChatModel? model,
      }) =>
          Stream<ChatStreamEvent>.value(
            const ChatStreamEvent(content: 'Complete engineering answer'),
          );

      await viewModel.sendInputMessage('question');

      final assistant = viewModel.messages.last;
      expect(assistant.content, 'Complete engineering answer');
      expect(assistant.isDone, true);
      expect(
        viewModel.errorMessage,
        'Response received, but chat history could not be synchronized.',
      );
    });

    test('prepares branch ancestry without increasing writes on success',
        () async {
      final chat = Chat(id: 'branch-chat', title: 'Question');
      viewModel.selectedChat = chat;
      chatUseCase.sendMessagesHandler = (
        messages,
        chat,
        id, {
        List<String> toolIds = const [],
        ChatModel? model,
      }) {
        final saved = chatUseCase.persistedSnapshots.single;
        expect(saved.last.id, id);
        expect(saved.last.parentId, messages.last.id);
        expect(saved.last.content, isEmpty);
        expect(saved.first.childrenIds, [id]);
        return Stream.value(const ChatStreamEvent(content: 'Answer'));
      };

      await viewModel.sendInputMessage('question');

      final snapshots = chatUseCase.persistedSnapshots;
      expect(snapshots, hasLength(2));
      expect(snapshots.last.last.id, snapshots.first.last.id);
      expect(snapshots.last.last.content, 'Answer');
    });

    test('quota keeps a partial turn and suppresses repeated model calls',
        () async {
      final quota = ChatQuotaException(
        kind: ChatQuotaKind.tokens,
        resetAt: DateTime.now().add(const Duration(hours: 2)),
      );
      viewModel.selectedChat = Chat(id: 'quota-chat', title: 'Question');
      chatUseCase.sendMessagesHandler = (
        messages,
        chat,
        id, {
        List<String> toolIds = const [],
        ChatModel? model,
      }) async* {
        yield const ChatStreamEvent(content: 'Partial engineering answer');
        yield ChatStreamEvent(quotaError: quota);
      };

      await viewModel.sendInputMessage('question');

      expect(viewModel.messages.last.content, 'Partial engineering answer');
      expect(viewModel.messages.last.quotaError, same(quota));
      expect(
          viewModel.activeError?.failure.technicalCode, 'TOKEN_LIMIT_EXCEEDED');
      expect(chatUseCase.persistedSnapshots, hasLength(1));

      viewModel.composerTextController.text = 'A follow-up draft';
      await viewModel.sendComposerMessage();
      await viewModel.regenerateLastResponse();
      expect(viewModel.composerTextController.text, 'A follow-up draft');
      expect(chatUseCase.sendMessagesCalls, 1);
      expect(chatUseCase.persistedSnapshots, hasLength(1));

      await viewModel.clearChatStateOnLogout();
      viewModel.selectedChat = Chat(id: 'next-account-chat', title: 'Question');
      await viewModel.sendInputMessage('another account question');
      expect(chatUseCase.sendMessagesCalls, 2);
    });

    test('after quota reset, retry uses the same saved prompt and attachments',
        () async {
      final quota = ChatQuotaException(
        kind: ChatQuotaKind.queries,
        resetAt: DateTime.now().subtract(const Duration(minutes: 1)),
      );
      viewModel.isLoggedIn = true;
      viewModel.selectedChat = Chat(id: 'retry-chat', title: 'Question');
      viewModel.toggleKnowledgeCollection(
        ChatKnowledge(id: 'knowledge-id', name: 'Reference material'),
      );
      final requests = <Message>[];
      chatUseCase.sendMessagesHandler = (
        messages,
        chat,
        id, {
        List<String> toolIds = const [],
        ChatModel? model,
      }) async* {
        requests.add(messages.single);
        if (requests.length == 1) {
          throw quota;
        }
        yield const ChatStreamEvent(content: 'Answer');
      };

      await viewModel.sendInputMessage('question');

      expect(
        chatUseCase.persistedSnapshots.last.last.quotaError?.kind,
        ChatQuotaKind.queries,
      );
      expect(viewModel.pendingFiles, isEmpty);
      await viewModel.regenerateLastResponse();

      expect(requests, hasLength(2));
      expect(requests.last.id, requests.first.id);
      expect(requests.last.files.single.id, 'knowledge-id');
      expect(viewModel.messages, hasLength(2));
      expect(viewModel.messages.last.content, 'Answer');
      expect(viewModel.messages.last.quotaError, isNull);
    });

    test('token quota saves the retryable turn when its pre-save failed',
        () async {
      viewModel.selectedChat = Chat(id: 'quota-fallback-chat', title: 'Test');
      chatUseCase.persistMessagesError =
          StateError('History temporarily unavailable');
      chatUseCase.sendMessagesHandler = (
        messages,
        chat,
        id, {
        List<String> toolIds = const [],
        ChatModel? model,
      }) async* {
        chatUseCase.persistMessagesError = null;
        throw ChatQuotaException(kind: ChatQuotaKind.tokens);
      };

      await viewModel.sendInputMessage('question');

      expect(chatUseCase.persistedSnapshots, hasLength(2));
      final saved = chatUseCase.persistedSnapshots.last;
      expect(saved.last.parentId, saved.first.id);
      expect(saved.last.quotaError?.kind, ChatQuotaKind.tokens);
    });

    test('stopGenerating keeps and saves the partial answer', () async {
      final chat = Chat(id: 'stop-chat', title: 'Question');
      final responseController = StreamController<ChatStreamEvent>();
      chatUseCase.createChatHandler = (_) async => chat;
      chatUseCase.sendMessagesHandler = (
        messages,
        chat,
        id, {
        List<String> toolIds = const [],
        ChatModel? model,
      }) =>
          responseController.stream;

      final sendFuture = viewModel.sendInputMessage('question');
      while (chatUseCase.sendMessagesCalls == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      responseController.add(const ChatStreamEvent(content: 'Partial answer'));
      await Future<void>.delayed(Duration.zero);

      viewModel.stopGenerating();
      await sendFuture;

      final assistant = viewModel.messages.last;
      expect(assistant.role, 'assistant');
      expect(assistant.content, 'Partial answer');
      expect(assistant.isDone, true);
      expect(assistant.statusHistory.last.action, 'response_stopped');
      expect(viewModel.isSendingMessage, false);
      expect(viewModel.errorMessage, isNull);
      expect(chatUseCase.persistedSnapshots, isNotEmpty);
      await responseController.close();
    });

    test('stopGenerating before any content leaves the prompt answerable',
        () async {
      final chat = Chat(id: 'stop-empty-chat', title: 'Question');
      final responseController = StreamController<ChatStreamEvent>();
      chatUseCase.createChatHandler = (_) async => chat;
      chatUseCase.sendMessagesHandler = (
        messages,
        chat,
        id, {
        List<String> toolIds = const [],
        ChatModel? model,
      }) =>
          responseController.stream;

      final sendFuture = viewModel.sendInputMessage('question');
      while (chatUseCase.sendMessagesCalls == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      viewModel.stopGenerating();
      await sendFuture;

      expect(viewModel.messages, hasLength(1));
      expect(viewModel.messages.single.role, 'user');
      expect(viewModel.messages.single.childrenIds, isEmpty);
      expect(viewModel.canRegenerate, true);
      expect(viewModel.errorMessage, isNull);
      await responseController.close();
    });

    test('Stop waits for stream cleanup before saving its partial answer',
        () async {
      final cancellationStarted = Completer<void>();
      final cancellationFinished = Completer<void>();
      final responseController = StreamController<ChatStreamEvent>(
        onCancel: () {
          cancellationStarted.complete();
          return cancellationFinished.future;
        },
      );
      chatUseCase.createChatHandler =
          (_) async => Chat(id: 'stop-cleanup-chat', title: 'Question');
      chatUseCase.sendMessagesHandler = (
        messages,
        chat,
        id, {
        List<String> toolIds = const [],
        ChatModel? model,
      }) =>
          responseController.stream;
      final sendFuture = viewModel.sendInputMessage('question');
      while (chatUseCase.sendMessagesCalls == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      responseController.add(const ChatStreamEvent(content: 'Partial answer'));
      await Future<void>.delayed(Duration.zero);

      var updates = 0;
      viewModel.addListener(() => updates++);
      viewModel.stopGenerating();
      expect(viewModel.isStoppingResponse, isTrue);
      expect(viewModel.isFinalizingResponse, isFalse);
      expect(updates, 1);
      viewModel.stopGenerating();
      expect(updates, 1);
      await cancellationStarted.future;
      expect(viewModel.isStoppingResponse, isTrue);
      expect(viewModel.canRegenerate, isFalse);
      expect(chatUseCase.persistedSnapshots, hasLength(1));
      expect(chatUseCase.persistedSnapshots.single.last.content, isEmpty);
      cancellationFinished.complete();
      await sendFuture;

      expect(
          chatUseCase.persistedSnapshots.last.last.content, 'Partial answer');
      expect(viewModel.isStoppingResponse, isFalse);
      expect(viewModel.isFinalizingResponse, isFalse);
      expect(viewModel.isSendingMessage, false);
      await responseController.close();
    });

    test('server task cancellation saves content and clears the sending state',
        () async {
      chatUseCase.createChatHandler =
          (_) async => Chat(id: 'cancelled-chat', title: 'Question');
      chatUseCase.sendMessagesHandler = (
        messages,
        chat,
        id, {
        List<String> toolIds = const [],
        ChatModel? model,
      }) =>
          Stream.fromIterable(const [
            ChatStreamEvent(content: 'Partial answer'),
            ChatStreamEvent(cancelled: true),
          ]);

      await viewModel.sendInputMessage('question');

      expect(viewModel.messages.last.content, 'Partial answer');
      expect(viewModel.messages.last.statusHistory.last.action,
          'response_stopped');
      expect(viewModel.isSendingMessage, false);
      expect(viewModel.errorMessage, isNull);
      expect(chatUseCase.persistedSnapshots, isNotEmpty);
    });

    test('server cancellation before content leaves the prompt answerable',
        () async {
      chatUseCase.createChatHandler =
          (_) async => Chat(id: 'cancelled-empty-chat', title: 'Question');
      chatUseCase.sendMessagesHandler = (
        messages,
        chat,
        id, {
        List<String> toolIds = const [],
        ChatModel? model,
      }) =>
          Stream.value(const ChatStreamEvent(cancelled: true));

      await viewModel.sendInputMessage('question');

      expect(viewModel.messages, hasLength(1));
      expect(viewModel.messages.single.childrenIds, isEmpty);
      expect(viewModel.canRegenerate, true);
      expect(viewModel.errorMessage, isNull);
    });

    test('regenerateLastResponse preserves the last answer as a variant',
        () async {
      final chat = Chat(id: 'regen-chat', title: 'Question');
      var reply = 0;
      final requestSizes = <int>[];
      chatUseCase.createChatHandler = (_) async => chat;
      chatUseCase.sendMessagesHandler = (
        messages,
        chat,
        id, {
        List<String> toolIds = const [],
        ChatModel? model,
      }) {
        requestSizes.add(messages.length);
        reply++;
        return Stream<ChatStreamEvent>.value(
          ChatStreamEvent(content: 'Answer $reply'),
        );
      };

      await viewModel.sendInputMessage('question');
      expect(viewModel.messages.last.content, 'Answer 1');
      expect(viewModel.canRegenerate, true);
      final firstReply = viewModel.messages.last;

      await viewModel.regenerateLastResponse();

      expect(viewModel.messages, hasLength(2));
      expect(viewModel.messages.first.role, 'user');
      expect(viewModel.messages.last.content, 'Answer 2');
      expect(
        viewModel.messages.first.childrenIds,
        <String>[firstReply.id, viewModel.messages.last.id],
      );
      expect(
        viewModel
            .responseVariants(viewModel.messages.last)
            .map((turn) => turn.id),
        [firstReply.id, viewModel.messages.last.id],
      );
      // The regenerate request excludes both sibling answers.
      expect(requestSizes, <int>[1, 1]);
      expect(viewModel.isSendingMessage, false);
    });
  });
}
