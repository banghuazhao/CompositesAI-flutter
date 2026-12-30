import 'dart:async';

import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_calculator_quantity.dart';
import 'package:domain/chat/entities/chat_file.dart';
import 'package:domain/chat/entities/chat_history.dart';
import 'package:domain/chat/entities/chat_model.dart';
import 'package:domain/chat/entities/chat_stream_event.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swiftcomp/presentation/chat/controllers/chat_conversation_controller.dart';
import 'package:swiftcomp/util/chat_limiter.dart';
import 'package:swiftcomp/util/others.dart';

class _LinearUseCase extends Fake implements ChatUseCase {}

class _AdmissionGate extends ChatLimiter {
  final decision = Completer<bool>();
  int checks = 0;

  @override
  Future<bool> reachChatLimit() {
    checks++;
    return decision.future;
  }
}

class _HistoryUseCase extends Fake implements ChatUseCase, ChatHistoryUseCase {
  final saved = <String, ChatHistory>{};
  final requests = <List<String>>[];
  ChatStreamEvent reply = const ChatStreamEvent(content: 'Next answer');
  Stream<ChatStreamEvent>? nextResponse;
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
    final response = nextResponse;
    nextResponse = null;
    return response ?? Stream.value(reply);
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

  ChatConversationController newController(ChatUseCase useCase,
          {ChatLimiter? limiter}) =>
      ChatConversationController(
        chatUseCase: useCase,
        chatLimiter: limiter,
        onChatCreated: (_) async => fail('Expected the branch callback'),
        onChatBranched: (chat) async => openedBranches.add(chat),
        onError: (error, {retry}) => errors.add(error.message),
        onScrollRequested: ({required force}) {},
      );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPreferencesHelper.init();
    useCase = _HistoryUseCase();
    openedBranches = [];
    errors = [];
    controller = newController(useCase);
  });

  tearDown(() => controller.dispose());

  test('editing a root creates a new path and preserves each continuation',
      () async {
    final question = Message(
      role: 'user',
      content: 'Original',
      files: [
        const ChatFile(id: 'file', name: 'Datasheet', url: ''),
      ],
      calculatorQuantities: [
        const ChatCalculatorQuantity(label: 'Stress', value: '10', unit: 'MPa'),
      ],
    );
    final answer = _assistant('Original answer', question)
      ..feedbackId = 'original-feedback';
    final later = Message(role: 'user', content: 'Later');
    final laterAnswer = _assistant('Later answer', later);
    useCase.saved[original.id] =
        ChatHistory.linear([question, answer, later, laterAnswer]);
    await controller.selectChat(original);
    final before = controller.selectionRevision;
    await controller.editMessage(question, '  Revision  ', toolIds: [],
        onMessageAccepted: () {
      expect(controller.messages.first, same(question));
      expect(controller.messages.last, same(laterAnswer));
    });

    expect(controller.selectionRevision, greaterThan(before));
    expect(controller.selectedChat?.id, original.id);
    expect(openedBranches, isEmpty);
    expect(useCase.requests.single, ['Revision']);
    final revision = controller.messages.first;
    expect(revision.parentId, isNull);
    expect(revision.id, isNot(question.id));
    expect(revision.files.single.id, 'file');
    expect(revision.calculatorQuantities, isEmpty);
    expect(controller.messages.last.feedbackId, isNull);
    expect(controller.canEditMessage(question), isFalse);
    expect(controller.questionVariants(revision), [question, revision]);
    expect(useCase.saved[original.id]!.messagesById, hasLength(6));

    await controller.editMessage(revision, 'Third', toolIds: []);
    await controller.selectChat(original);
    final roots = controller.questionVariants(controller.messages.first);
    expect(_content(roots), ['Original', 'Revision', 'Third']);
    await controller.selectQuestionVariant(roots.last, roots.first);
    expect(_content(controller.messages),
        ['Original', 'Original answer', 'Later', 'Later answer']);
    expect(controller.messages.first.calculatorQuantities.single.value, '10');
    expect(controller.messages[1].feedbackId, 'original-feedback');
    await controller.selectChat(original);
    expect(controller.messages.last.id, laterAnswer.id);
    final restored = controller.questionVariants(controller.messages.first);
    await controller.selectQuestionVariant(restored.first, restored[1]);
    expect(_content(controller.messages), ['Revision', 'Next answer']);
    expect(useCase.saved[original.id]!.messagesById, hasLength(8));
    expect(errors, isEmpty);
  });

  test('a nested edit sends just its prefix and restores preferred descendants',
      () async {
    final first = Message(role: 'user', content: 'First');
    final parent = _assistant('Parent', first);
    final old = Message(role: 'user', content: 'Old', parentId: parent.id);
    final preferred = _assistant('Preferred', old);
    final other = _assistant('Other', old);
    useCase.saved[original.id] = ChatHistory(
      messages: [first, parent, old, preferred, other],
      currentId: preferred.id,
    );
    await controller.selectChat(original);
    await controller.editMessage(old, 'New', toolIds: []);
    expect(useCase.requests.single, ['First', 'Parent', 'New']);
    final edited = controller.messages[2];
    expect(edited.parentId, parent.id);
    expect(parent.childrenIds, [old.id, edited.id]);
    expect(controller.questionVariants(edited), [old, edited]);
    expect(controller.questionVariants(first), [first]);
    expect(controller.questionVariants(old), isEmpty);
    await controller.selectQuestionVariant(edited, first);
    expect(controller.messages[2], same(edited));
    await controller.selectQuestionVariant(edited, old);
    expect(controller.messages.last, same(preferred));
    expect(controller.responseVariants(preferred), [preferred, other]);
    await controller.selectChat(original);
    expect(controller.messages.last.id, preferred.id);
    expect(controller.questionVariants(controller.messages[2]), hasLength(2));
    expect(useCase.saved[original.id]!.messagesById, hasLength(7));
  });

  test('cancelling an edit leaves a retryable question and both versions',
      () async {
    final originalPrompt = Message(role: 'user', content: 'Old');
    final reply = _assistant('Saved', originalPrompt);
    useCase.saved[original.id] = ChatHistory.linear([originalPrompt, reply]);
    useCase.reply = const ChatStreamEvent(cancelled: true);
    await controller.selectChat(original);
    await controller.editMessage(originalPrompt, 'New', toolIds: []);
    await controller.selectChat(original);
    expect(controller.messages.single.content, 'New');
    expect(controller.canRegenerate, isTrue);
    final edited = controller.messages.single;
    final variants = controller.questionVariants(edited);
    expect(_content(variants), ['Old', 'New']);
    useCase.failHistoryWrite = true;
    await controller.selectQuestionVariant(edited, variants.first);
    expect(controller.messages.single, same(edited));
    expect(errors, hasLength(1));
    useCase.failHistoryWrite = false;
    await controller.selectQuestionVariant(edited, variants.first);
    expect(controller.messages.last.id, reply.id);
    expect(useCase.saved[original.id]!.messagesById, hasLength(3));
  });

  test('edits reject stale, blank, unchanged and non-user messages', () async {
    final question = Message(role: 'user', content: 'Old');
    final answer = _assistant('Answer', question);
    useCase.saved[original.id] = ChatHistory.linear([question, answer]);
    await controller.selectChat(original);
    final stale = Message.fromJson(question.toJson());
    expect(controller.canEditMessage(stale), isFalse);
    expect(controller.canEditMessage(answer), isFalse);
    await controller.editMessage(question, '  ', toolIds: []);
    await controller.editMessage(question, ' Old ', toolIds: []);
    await controller.editMessage(stale, 'New', toolIds: []);
    await controller.editMessage(answer, 'New', toolIds: []);
    expect(controller.messages, [question, answer]);
    expect(useCase.requests, isEmpty);
    expect(errors, isEmpty);
  });

  test('linear-only storage cannot edit a question', () async {
    controller.dispose();
    controller = newController(_LinearUseCase());
    final question = Message(role: 'user', content: 'Old');
    controller.selectedChat = original;
    controller.messages = [question];
    expect(controller.canEditMessage(question), isFalse);
    await controller.editMessage(question, 'New', toolIds: []);
    expect(controller.messages.single, same(question));
    expect(controller.questionVariants(question), isEmpty);
    expect(errors, isEmpty);
  });

  for (final blocked in [true, false]) {
    test(
        'pending edit ignores duplicate submissions and ${blocked ? "a quota denial" : "a stale request"}',
        () async {
      final limiter = _AdmissionGate();
      controller.dispose();
      controller = newController(useCase, limiter: limiter);
      final question = Message(role: 'user', content: 'Old');
      final answer = _assistant('Answer', question);
      useCase.saved[original.id] = ChatHistory.linear([question, answer]);
      await controller.selectChat(original);
      final selection = controller.selectionRevision;
      var current = true;
      final pending = controller.editMessage(question, 'New',
          toolIds: [],
          isCurrentRequest: () => current,
          onMessageAccepted: () => fail('Edit should not be accepted'));
      expect(controller.canEditMessage(question), isFalse);
      await controller.editMessage(question, 'New', toolIds: []);
      expect(limiter.checks, 1);
      expect(controller.messages, [question, answer]);
      current = blocked;
      limiter.decision.complete(blocked);
      await pending;
      expect(controller.messages, [question, answer]);
      expect(controller.selectionRevision, selection);
      expect(controller.canEditMessage(question), isTrue);
      expect(useCase.requests, isEmpty);
      expect(errors, hasLength(blocked ? 1 : 0));
    });
  }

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

  test('an interrupted first answer survives regeneration and history reload',
      () async {
    Stream<ChatStreamEvent> interrupted() async* {
      yield const ChatStreamEvent(content: 'Partial answer');
      throw StateError('Socket closed');
    }

    controller.selectedChat = original;
    useCase.nextResponse = interrupted();
    await controller
        .sendMessage(text: 'Question', attachments: [], toolIds: []);

    final question = controller.messages.first;
    final partial = controller.messages.last;
    final saved = useCase.saved[original.id]!;
    expect(saved.currentId, partial.id);
    final savedPartial = saved.messagesById[partial.id]!;
    expect(savedPartial.parentId, question.id);
    expect(savedPartial.content, 'Partial answer');
    expect(savedPartial.isDone, isTrue);
    expect(savedPartial.statusHistory.last.action, 'response_interrupted');

    await controller.regenerateLastResponse(toolIds: []);
    final complete = controller.messages.last;
    expect(useCase.requests, [
      ['Question'],
      ['Question'],
    ]);
    expect(complete.id, isNot(partial.id));
    expect(complete.parentId, question.id);
    expect(controller.responseVariants(complete), [partial, complete]);
    final regenerated = useCase.saved[original.id]!;
    expect(regenerated.currentId, complete.id);
    expect(regenerated.messagesById[question.id]!.childrenIds,
        [partial.id, complete.id]);

    await controller.selectResponseVariant(complete, partial);
    expect(useCase.saved[original.id]!.currentId, partial.id);
    await controller.selectChat(original);
    final restored = controller.messages.last;
    expect(restored.id, partial.id);
    expect(restored.statusHistory.last.action, 'response_interrupted');
    expect(_content(controller.responseVariants(restored)),
        ['Partial answer', 'Next answer']);
  });

  test('a network failure before any content saves only the retryable prompt',
      () async {
    controller.selectedChat = original;
    useCase.nextResponse = Stream.error(Exception('SocketException: offline'));
    await controller
        .sendMessage(text: 'Question', attachments: [], toolIds: []);

    final question = controller.messages.single;
    expect(question.role, 'user');
    final saved = useCase.saved[original.id]!;
    expect(saved.currentId, question.id);
    expect(saved.messagesById.keys, [question.id]);
    expect(saved.messagesById[question.id]!.childrenIds, isEmpty);
    expect(saved.preferredChildren, isEmpty);
    await controller.selectChat(original);
    expect(_content(controller.messages), ['Question']);
    expect(controller.canRegenerate, isTrue);
  });

  test('a failed regeneration restores the selected middle reply', () async {
    final question = Message(role: 'user', content: 'Question');
    final first = _assistant('First', question);
    final selected = _assistant('Selected', question);
    final newest = _assistant('Newest', question);
    useCase.saved[original.id] = ChatHistory(
      messages: [question, first, selected, newest],
      currentId: newest.id,
    );
    await controller.selectChat(original);
    await controller.selectResponseVariant(newest, selected);
    expect(controller.messages.last.id, selected.id);

    useCase.nextResponse = Stream.error(Exception('SocketException: offline'));
    await controller.regenerateLastResponse(toolIds: []);
    expect(useCase.requests.single, ['Question']);
    expect(controller.messages.last.id, selected.id);
    expect(controller.canRegenerate, isTrue);
    final saved = useCase.saved[original.id]!;
    expect(saved.currentId, selected.id);
    expect(saved.preferredChildren[question.id], selected.id);
    expect(saved.messagesById, hasLength(4));
    expect(saved.messagesById[question.id]!.childrenIds,
        [first.id, selected.id, newest.id]);
  });

  test(
      'reopening during an empty regeneration restores the exact chosen version',
      () async {
    final question = Message(role: 'user', content: 'Question');
    final chosen = _assistant('Chosen', question);
    final newer = _assistant('Newer', question);
    useCase.saved[original.id] =
        ChatHistory(messages: [question, chosen, newer], currentId: chosen.id);
    await controller.selectChat(original);
    final listening = Completer<void>();
    final stream =
        StreamController<ChatStreamEvent>(onListen: listening.complete);
    useCase.nextResponse = stream.stream;
    final request = controller.regenerateLastResponse(toolIds: []);
    await listening.future;
    final pending = useCase.saved[original.id]!;
    expect(pending.activeMessages.last.content, isEmpty);
    expect(pending.preferredChildren[question.id], chosen.id);
    await controller.selectChat(original);
    await request;
    await stream.close();
    expect(controller.messages.last.id, chosen.id);
    expect(controller.responseIssue?.restored, isTrue);
    expect(_content(controller.responseVariants(controller.messages.last)),
        ['Chosen', 'Newer']);
    expect(controller.messages.first.childrenIds, [chosen.id, newer.id]);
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
