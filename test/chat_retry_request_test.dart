import 'dart:async';

import 'package:domain/auth/entities/user.dart';
import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_file.dart';
import 'package:domain/chat/entities/chat_model.dart';
import 'package:domain/chat/entities/chat_stream_event.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/util/others.dart';

import 'chat_view_model_test.dart' show FakeChatUseCase;

const _question = 'Compare the layup strengths.';
const _instruction = '请从上次中断的位置继续回答。';
const _reference = ChatFile(
  id: 'layup',
  name: 'Layup.pdf',
  collectionName: 'materials',
  url: '',
);
const _nextFile = ChatFile(
  id: 'inspection',
  name: 'Inspection.pdf',
  collectionName: 'standards',
  url: '',
);
const _nextDraft = TextEditingValue(
  text: '  下一题留在草稿里。\n',
  selection: TextSelection(baseOffset: 8, extentOffset: 3),
);

Stream<ChatStreamEvent> _partialAnswer({required bool stopped}) async* {
  yield const ChatStreamEvent(content: 'The first ply fails when');
  if (stopped) {
    yield const ChatStreamEvent(cancelled: true);
  } else {
    throw StateError('Stream interrupted');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeChatUseCase api;
  late ChatViewModel model;
  late List<Message> creations;
  late List<List<Message>> requests;
  late Stream<ChatStreamEvent> Function() respond;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPreferencesHelper.init();
    api = FakeChatUseCase();
    model = ChatViewModel(
      chatUseCase: api,
      authUseCase: MockAuthUseCase(),
      userUserCase: MockUserUseCase(),
    )
      ..isLoggedIn = true
      ..user = User(id: 'researcher', email: 'researcher@example.test');
    creations = [];
    requests = [];
    respond = () => Stream.value(const ChatStreamEvent(content: 'Answer'));
    api.sendMessagesHandler = (
      messages,
      chat,
      id, {
      List<String> toolIds = const [],
      ChatModel? model,
    }) {
      requests
          .add([for (final turn in messages) Message.fromJson(turn.toJson())]);
      return respond();
    };
  });
  tearDown(() => model.dispose());

  Future<Message> failFirstQuestion() async {
    api.createChatHandler = (question) async {
      creations.add(Message.fromJson(question.toJson()));
      if (creations.length == 1) {
        throw TimeoutException('Could not create chat');
      }
      return Chat(id: 'created', title: 'Materials');
    };
    model.toggleKnowledgeFile(_reference);
    model.composerTextController.text = _question;
    await model.sendComposerMessage();

    expect(model.selectedChat, isNull);
    expect(model.hasUnsentPrompt, isTrue);
    expect(model.canRegenerate, isTrue);
    expect(model.isSendingMessage, isFalse);
    expect(model.pendingFiles, isEmpty);
    expect(requests, isEmpty);
    final question = model.messages.single;
    expect(question.role, 'user');
    expect(question.id, creations.single.id);
    expect(question.content, _question);
    expect(question.files.single.toJson(), _reference.toJson());
    return question;
  }

  void prepareNextDraft() {
    model.composerTextController.value = _nextDraft;
    model.toggleKnowledgeFile(_nextFile);
  }

  void expectNextDraft() {
    expect(model.composerTextController.value, _nextDraft);
    expect(model.pendingFiles.single.toJson(), _nextFile.toJson());
  }

  test('retrying creation reuses the user ID and original knowledge file once',
      () async {
    final original = await failFirstQuestion();
    prepareNextDraft();
    await Future.wait([
      model.regenerateLastResponse(),
      model.regenerateLastResponse(),
    ]);

    expect(api.createChatCalls, 2);
    expect(api.sendMessagesCalls, 1);
    expect(model.hasUnsentPrompt, isFalse);
    expect(model.selectedChat?.id, 'created');
    for (final question in [
      creations.last,
      requests.single.single,
      model.messages.first
    ]) {
      expect(question.id, original.id);
      expect(question.content, _question);
      expect(question.files.single.toJson(), _reference.toJson());
    }
    expect(model.messages.map((turn) => turn.role), ['user', 'assistant']);
    expect(model.messages.last.parentId, original.id);
    expect(model.messages.first.childrenIds, [model.messages.last.id]);
    expect(model.messages.last.content, 'Answer');
    expectNextDraft();
  });

  test('a fresh submission excludes the failed first prompt and its attachment',
      () async {
    final original = await failFirstQuestion();
    prepareNextDraft();
    await model.sendComposerMessage();

    expect(api.createChatCalls, 2);
    expect(api.sendMessagesCalls, 1);
    expect(model.hasUnsentPrompt, isFalse);
    for (final question in [
      creations.last,
      requests.single.single,
      model.messages.first
    ]) {
      expect(question.id, isNot(original.id));
      expect(question.parentId, isNull);
      expect(question.content, _nextDraft.text.trim());
      expect(question.files.single.toJson(), _nextFile.toJson());
    }
    expect(model.messages, hasLength(2));
    expect(api.persistedSnapshots.last.map((turn) => turn.content),
        [_nextDraft.text.trim(), 'Answer']);
    expect(model.pendingFiles, isEmpty);
    expect(model.composerTextController.text, isEmpty);
  });

  test('switching chats retires even an in-flight creation retry', () async {
    await failFirstQuestion();
    final started = Completer<void>();
    final creation = Completer<Chat>();
    api.createChatHandler = (_) {
      started.complete();
      return creation.future;
    };
    final retry = model.regenerateLastResponse();
    await Future.any([started.future, retry]);
    expect(started.isCompleted, isTrue);
    await model.selectChat(Chat(id: 'other', title: 'Other conversation'));
    creation.complete(Chat(id: 'late', title: 'Late result'));
    await retry;

    expect(model.selectedChat?.id, 'other');
    expect(model.messages, isEmpty);
    expect(model.hasUnsentPrompt, isFalse);
    expect(model.canRegenerate, isFalse);
    await model.regenerateLastResponse();
    expect(api.createChatCalls, 2);
    expect(requests, isEmpty);
    expect(api.persistedSnapshots, isEmpty);
  });

  for (final reason in ['response_interrupted', 'response_stopped']) {
    test('$reason continues once as a new turn without consuming the draft',
        () async {
      model.selectedChat = Chat(id: 'existing', title: 'Materials');
      respond = () => _partialAnswer(stopped: reason == 'response_stopped');
      await model.sendInputMessage(_question);
      final partial = model.messages.last;
      expect(partial.statusHistory.last.action, reason);
      expect(model.canContinueResponse(partial), isTrue);
      prepareNextDraft();
      respond =
          () => Stream.value(const ChatStreamEvent(content: 'More detail.'));

      // An old object with the same server ID must not submit a follow-up.
      final copy = Message.fromJson(partial.toJson());
      await model.continueResponse(copy, _instruction);
      await model.continueResponse(partial, '   ');
      expect(api.sendMessagesCalls, 1);
      await Future.wait([
        model.continueResponse(partial, _instruction),
        model.continueResponse(partial, _instruction),
      ]);

      expect(api.sendMessagesCalls, 2);
      final followUp = requests.last;
      expect(followUp.map((turn) => turn.content),
          [_question, 'The first ply fails when', _instruction]);
      expect(followUp.last.role, 'user');
      expect(followUp.last.parentId, partial.id);
      expect(followUp.last.files, isEmpty);
      expect(model.messages, hasLength(4));
      expect(model.messages[1], same(partial));
      expect(partial.content, 'The first ply fails when');
      expect(partial.statusHistory.last.action, reason);
      expect(model.messages.last.parentId, followUp.last.id);
      expect(model.messages.last.content, 'More detail.');
      expectNextDraft();

      // Neither the now-historical fragment nor the complete answer qualifies.
      for (final answer in [partial, model.messages.last]) {
        expect(model.canContinueResponse(answer), isFalse);
        await model.continueResponse(answer, _instruction);
      }
      expect(api.sendMessagesCalls, 2);
      expectNextDraft();
    });
  }
}
