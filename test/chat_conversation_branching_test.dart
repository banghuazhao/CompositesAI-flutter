import 'dart:async';

import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_file.dart';
import 'package:domain/chat/entities/chat_history.dart';
import 'package:domain/chat/entities/chat_model.dart';
import 'package:domain/chat/entities/chat_stream_event.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swiftcomp/presentation/chat/controllers/chat_conversation_controller.dart';
import 'package:swiftcomp/util/others.dart';

class _HistoryUseCase extends Fake implements ChatUseCase, ChatHistoryUseCase {
  final saved = <String, ChatHistory>{};
  final requests = <List<String>>[];
  ChatStreamEvent reply = const ChatStreamEvent(content: 'Next answer');
  Completer<void>? branchGate;
  bool failHistoryWrite = false;

  @override
  Future<ChatHistory> fetchChatHistory(Chat chat) async => saved[chat.id]!;

  @override
  Future<Chat> createChatBranch(
    String title,
    List<Message> messages, {
    bool Function()? isActive,
  }) async {
    final chat = Chat(id: 'fork', title: title);
    await branchGate?.future;
    saved[chat.id] = ChatHistory.linear(messages);
    return chat;
  }

  @override
  Future<void> persistChatHistory(
    ChatHistory history,
    Chat chat, {
    bool Function()? isActive,
  }) async {
    if (failHistoryWrite) throw StateError('Save failed');
    saved[chat.id] = history;
  }

  @override
  Stream<ChatStreamEvent> sendMessages(
    List<Message> messages,
    Chat chat,
    String id, {
    List<String> toolIds = const [],
    ChatModel? model,
  }) {
    requests.add(messages.map((message) => message.content).toList());
    return Stream.value(reply);
  }
}

Message _assistant(String text, Message parent) => Message(
      role: 'assistant',
      content: text,
      parentId: parent.id,
    )..isDone = true;

List<String> _content(Iterable<Message> messages) =>
    messages.map((message) => message.content).toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final original = Chat(id: 'original', title: 'Materials');
  late _HistoryUseCase useCase;
  late ChatConversationController controller;
  late List<Chat> openedBranches;
  late List<String> errors;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPreferencesHelper.init();
    useCase = _HistoryUseCase();
    openedBranches = [];
    errors = [];
    controller = ChatConversationController(
      chatUseCase: useCase,
      onChatCreated: (_) async => fail('Expected the branch callback'),
      onChatBranched: (chat) async => openedBranches.add(chat),
      onError: (error, {retry}) => errors.add(error.message),
      onScrollRequested: ({required force}) {},
    );
  });

  tearDown(() => controller.dispose());

  test('switching a sibling restores its preferred continuation after reload',
      () async {
    final question = Message(role: 'user', content: 'Question');
    final first = _assistant('First', question);
    final second = _assistant('Second', question);
    final followup = Message(
      role: 'user',
      content: 'Follow-up',
      parentId: first.id,
    );
    final preferred = _assistant('Preferred', followup);
    final newest = _assistant('Newest', followup);
    useCase.saved[original.id] = ChatHistory(
      messages: [question, first, second, followup, preferred, newest],
      currentId: second.id,
      preferredChildren: {followup.id: preferred.id},
    );

    await controller.selectChat(original);
    final before = controller.selectionRevision;
    await controller.selectResponseVariant(second, first);
    expect(controller.selectionRevision, greaterThan(before));
    expect(_content(controller.messages),
        ['Question', 'First', 'Follow-up', 'Preferred']);
    expect(useCase.saved[original.id]?.currentId, preferred.id);
    expect(useCase.saved[original.id]?.messagesById, hasLength(6));

    await controller.selectChat(original);
    expect(controller.messages.last.id, preferred.id);
    await controller.sendMessage(text: 'More', attachments: [], toolIds: []);
    expect(useCase.requests.single,
        ['Question', 'First', 'Follow-up', 'Preferred', 'More']);
    expect(useCase.saved[original.id]?.messagesById, hasLength(8));
    expect(
        useCase.saved[original.id]?.messagesById[second.id]?.content, 'Second');
  });

  test('a separate branch copies only the chosen prefix with new identities',
      () async {
    final question = Message(
      role: 'user',
      content: 'Question',
      files: [ChatFile(id: 'file', name: 'Datasheet', url: '', size: 1)],
    );
    final answer = _assistant('Answer', question)
      ..feedbackId = 'original-feedback'
      ..feedbackRating = 1;
    final later = Message(role: 'user', content: 'Later');
    useCase.saved[original.id] = ChatHistory.linear([question, answer, later]);

    await controller.selectChat(original);
    expect(await controller.branchFrom(answer, title: 'Branch of Materials'),
        isTrue);

    final fork = openedBranches.single;
    expect(fork.title, 'Branch of Materials');
    expect(controller.selectedChat?.id, fork.id);
    expect(_content(controller.messages), ['Question', 'Answer']);
    expect(controller.messages.first.files.single.id, 'file');
    expect(controller.messages.first.id, isNot(question.id));
    expect(controller.messages.last.id, isNot(answer.id));
    expect(controller.messages.last.parentId, controller.messages.first.id);
    expect(controller.messages.last.feedbackId, isNull);
    expect(controller.messages.last.feedbackRating, isNull);
    expect(controller.messages.last.childrenIds, isEmpty);
    expect(_content(useCase.saved[original.id]!.activeMessages),
        ['Question', 'Answer', 'Later']);
  });

  test('an empty cancelled regeneration restores the previous saved reply',
      () async {
    final question = Message(role: 'user', content: 'Question');
    final answer = _assistant('Answer', question);
    useCase.saved[original.id] = ChatHistory.linear([question, answer]);
    useCase.reply = const ChatStreamEvent(cancelled: true);

    await controller.selectChat(original);
    await controller.regenerateLastResponse(toolIds: []);

    expect(useCase.requests.single, ['Question']);
    expect(controller.messages.last.id, answer.id);
    expect(useCase.saved[original.id]?.currentId, answer.id);
    expect(useCase.saved[original.id]?.messagesById.keys,
        [question.id, answer.id]);
  });

  test('reloading the same chat prevents a late branch from navigating',
      () async {
    final question = Message(role: 'user', content: 'Question');
    useCase.saved[original.id] = ChatHistory.linear([question]);
    useCase.branchGate = Completer<void>();
    await controller.selectChat(original);

    final creating = controller.branchFrom(question, title: 'Branch');
    expect(controller.isChangingBranch, isTrue);
    await controller.selectChat(original);
    useCase.branchGate!.complete();

    expect(await creating, isFalse);
    expect(controller.selectedChat?.id, original.id);
    expect(controller.isChangingBranch, isFalse);
    expect(openedBranches, isEmpty);
  });

  test('a failed variant save keeps the original active path', () async {
    final question = Message(role: 'user', content: 'Question');
    final first = _assistant('First', question);
    final second = _assistant('Second', question);
    useCase.saved[original.id] = ChatHistory(
      messages: [question, first, second],
      currentId: first.id,
    );
    await controller.selectChat(original);
    useCase.failHistoryWrite = true;

    await controller.selectResponseVariant(first, second);

    expect(controller.messages.last.id, first.id);
    expect(controller.canSelectResponseVariant, isTrue);
    expect(errors, hasLength(1));
  });
}
