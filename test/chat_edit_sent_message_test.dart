import 'dart:async';

import 'package:domain/auth/entities/user.dart';
import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_file.dart';
import 'package:domain/chat/entities/chat_history.dart';
import 'package:domain/chat/entities/chat_model.dart';
import 'package:domain/chat/entities/chat_stream_event.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/chat/views/chat_screen.dart';
import 'package:swiftcomp/util/chat_limiter.dart';
import 'package:swiftcomp/util/others.dart';

const _file = ChatFile(id: 'original', name: 'Tests.pdf', url: '');
const _pending = ChatFile(id: 'pending', name: 'Notes.pdf', url: '');
const _original = 'Explain tensile strength.';
const _edit = 'Explain transverse strength.';
const _draft = '  Unsent notes.  ';
final _field = find.byKey(const Key('chat-edit-field'));
final _send = find.byKey(const Key('chat-edit-send'));

class _History extends Fake implements ChatUseCase, ChatHistoryUseCase {
  final chat = Chat(id: 'a', title: 'Materials');
  final requests = <List<Message>>[];
  ChatHistory saved = ChatHistory.linear([
    Message(role: 'user', content: _original, files: [_file]),
    Message(role: 'assistant', content: 'First answer')..isDone = true,
    Message(role: 'user', content: 'How is it tested?'),
    Message(role: 'assistant', content: 'Original continuation')..isDone = true,
  ]);

  @override
  Future<ChatHistory> fetchChatHistory(Chat chat) async => saved;

  @override
  Future<void> persistChatHistory(ChatHistory history, Chat chat,
      {bool Function()? isActive}) async {
    saved = history;
  }

  @override
  Stream<ChatStreamEvent> sendMessages(
      List<Message> messages, Chat chat, String id,
      {List<String> toolIds = const [], ChatModel? model}) {
    requests.add(List.of(messages));
    return Stream.value(const ChatStreamEvent(content: 'New answer'));
  }
}

class _Limiter extends ChatLimiter {
  Completer<bool>? pending;
  int sends = 0;

  @override
  Future<bool> reachChatLimit() => pending?.future ?? Future.value(false);

  @override
  Future<void> incrementChatCount() async => sends++;
}

class _Model extends ChatViewModel {
  _Model(_History history, _Limiter limiter)
      : super(
          chatUseCase: history,
          chatLimiter: limiter,
          authUseCase: MockAuthUseCase(),
          userUserCase: MockUserUseCase(),
        ) {
    isLoggedIn = true;
    user = User(id: 'a', email: 'a@example.test');
  }

  @override
  Future<void> fetchAuthSessionNew() async {}
  @override
  Future<void> fetchChats() async {}
  @override
  Future<void> fetchTools() async {}
}

Future<void> _tap(WidgetTester tester, Finder finder,
    {bool sends = false}) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  if (sends) {
    await tester.pump();
    // The input-check dialog awaits its exit transition before submitting.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    // Let the completed stream subscription finish cancellation outside the
    // widget clock before waiting for the streaming indicator to disappear.
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  }
  await tester.pumpAndSettle();
}

Future<void> _mount(
  WidgetTester tester,
  _Model model, {
  Locale locale = const Locale('en'),
  bool compact = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize =
      compact ? const Size(320, 670) : const Size(500, 1150);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider<ChatViewModel>.value(
    value: model,
    child: MaterialApp(
      locale: locale,
      supportedLocales: S.delegate.supportedLocales,
      localizationsDelegates: const [
        S.delegate,
        ...GlobalMaterialLocalizations.delegates
      ],
      theme: compact ? ThemeData.dark() : null,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(compact ? 2 : 1)),
        child: child!,
      ),
      home: const ChatScreen(),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _openEditor(
  WidgetTester tester,
  _Model model, {
  Locale locale = const Locale('en'),
  bool compact = false,
}) async {
  await _mount(tester, model, locale: locale, compact: compact);
  final id = model.messages.first.id;
  await _tap(tester, find.byKey(ValueKey('chat-message-more-$id')));
  final strings = S.of(tester.element(find.byType(ChatScreen)));
  expect(find.text(strings.Chat_edit_message), findsOneWidget);
  await _tap(tester, find.byKey(ValueKey('chat-edit-$id')));
  expect(tester.widget<TextField>(_field).controller!.text, _original);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _History history;
  late _Model model;
  late _Limiter limiter;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPreferencesHelper.init();
    history = _History();
    limiter = _Limiter();
    model = _Model(history, limiter);
    await model.selectChat(history.chat);
    model.composerTextController.text = _draft;
    model.toggleKnowledgeFile(_pending);
  });
  tearDown(() => model.dispose());

  testWidgets('inline pencil opens the same revision without changing a draft',
      (tester) async {
    await _mount(tester, model);
    final id = model.messages.first.id;
    final edit = find.byKey(ValueKey('chat-inline-edit-$id'));
    final time = find.byKey(ValueKey('chat-message-time-$id'));
    expect(tester.getCenter(time).dy, closeTo(tester.getCenter(edit).dy, 1));
    expect(tester.getSize(edit).height, greaterThanOrEqualTo(48));
    await _tap(tester, edit);
    expect(tester.widget<TextField>(_field).controller!.text, _original);
    await _tap(tester, find.text('Cancel'));
    expect(model.composerTextController.text, _draft);
    expect(model.pendingFiles, [_pending]);
    expect(history.requests, isEmpty);
  });

  for (final locale in S.delegate.supportedLocales) {
    testWidgets('editor and version arrows fit 320px at 2x in $locale',
        (tester) async {
      history.saved = ChatHistory.linear([model.messages.first]);
      await model.selectChat(history.chat);
      await _openEditor(tester, model, locale: locale, compact: true);
      tester.view.viewInsets = const FakeViewPadding(bottom: 290);
      await tester.pumpAndSettle();
      await tester.enterText(_field, _edit);
      await tester.pumpAndSettle();
      await _tap(tester, _send, sends: true);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      model.scrollController.jumpTo(0);
      await tester.pumpAndSettle();
      final edited = history.requests.single.single;
      expect(edited.content, _edit);
      await _tap(
          tester, find.byKey(ValueKey('chat-question-previous-${edited.id}')));
      expect(model.messages.first.content, _original);
    });
  }

  for (final latest in [true, false]) {
    testWidgets(
        'Ask AI targets the ${latest ? "latest" : "earlier"} answer and keeps the draft',
        (tester) async {
      await _mount(tester, model);
      final answer = latest ? model.messages.last : model.messages[1];
      final prompt = S
          .of(tester.element(find.byType(ChatScreen)))
          .Chat_ask_ai_prompt_simplify;
      await _tap(tester, find.byKey(ValueKey('chat-ask-ai-${answer.id}')));
      await _tap(
          tester, find.byKey(ValueKey('chat-ask-ai-simplify-${answer.id}')),
          sends: true);
      final request = history.requests.single;
      expect(request.last.role, 'user');
      expect(
          request.last.content, latest ? prompt : '> First answer\n\n$prompt');
      expect(request.last.files, isEmpty);
      expect(model.messages.last.content, 'New answer');
      expect(limiter.sends, 1);
      expect(model.composerTextController.text, _draft);
      expect(model.pendingFiles, [_pending]);
    });
  }

  testWidgets('editing a root question keeps both paths and the composer',
      (tester) async {
    final originalIds = model.messages.map((m) => m.id).toList();
    await _openEditor(tester, model);
    await tester.enterText(_field, _edit);
    await tester.pumpAndSettle();
    await _tap(tester, _send, sends: true);

    expect(_field, findsNothing);
    expect(model.selectedChat?.id, history.chat.id);
    final edited = history.requests.single.single;
    expect(edited.content, _edit);
    expect(edited.id, isNot(originalIds.first));
    expect(edited.files.map((file) => file.id), [_file.id]);
    expect(model.messages.map((m) => m.content), [_edit, 'New answer']);
    expect(history.saved.messagesById.keys, containsAll(originalIds));
    expect(history.saved.messagesById[originalIds.first]?.content, _original);
    expect(model.composerTextController.text, _draft);
    expect(model.pendingFiles, [_pending]);

    await model.selectChat(history.chat);
    await tester.pumpAndSettle();
    await _tap(
        tester, find.byKey(ValueKey('chat-question-previous-${edited.id}')));
    expect(model.messages.map((m) => m.id), originalIds);
    expect(history.saved.currentId, originalIds.last);
    await _tap(tester,
        find.byKey(ValueKey('chat-question-next-${originalIds.first}')));
    expect(model.messages.map((m) => m.content), [_edit, 'New answer']);
    expect(model.composerTextController.text, _draft);
    expect(model.pendingFiles, [_pending]);
    expect(history.requests, hasLength(1));
    expect(limiter.sends, 1);
  });

  testWidgets('edit checks ambiguous inputs before replacing the active path',
      (tester) async {
    const ambiguous = 'Calculate laminate failure using a thickness of 2 mm.';
    await _openEditor(tester, model);
    await tester.enterText(_field, ambiguous);
    await _tap(tester, _send);
    expect(history.requests, isEmpty);
    await _tap(tester, find.widgetWithText(FilledButton, 'Edit message'));
    expect(tester.widget<TextField>(_field).controller!.text, ambiguous);
    await _tap(tester, _send);
    await _tap(tester, find.text('Send anyway'), sends: true);
    expect(history.requests.single.single.content, ambiguous);
    expect(model.composerTextController.text, _draft);
  });

  testWidgets('cancel during a pending limit check prevents sending an edit',
      (tester) async {
    final pending = limiter.pending = Completer<bool>();
    await _openEditor(tester, model);
    await tester.enterText(_field, _edit);
    await tester.pumpAndSettle();
    await tester.tap(_send);
    await tester.pump();
    expect(tester.widget<ButtonStyleButton>(_send).onPressed, isNull);
    await tester.tap(find.text('Cancel'));
    pending.complete(false);
    await tester.pumpAndSettle();
    expect(_field, findsNothing);
    expect(history.requests, isEmpty);
    expect(model.messages.first.content, _original);
    expect(limiter.sends, 0);
  });

  testWidgets('denied edit keeps text in the editor and the old path active',
      (tester) async {
    limiter.pending = Completer<bool>()..complete(true);
    await _openEditor(tester, model);
    await tester.enterText(_field, _edit);
    await _tap(tester, _send);
    expect(tester.widget<TextField>(_field).controller!.text, _edit);
    expect(
        find.descendant(
            of: find.byType(Dialog),
            matching: find.textContaining('Daily chat limit')),
        findsOneWidget);
    expect(history.requests, isEmpty);
    expect(model.messages.first.content, _original);
    expect(model.composerTextController.text, _draft);
    expect(limiter.sends, 0);
    await _tap(tester, find.text('Cancel'));
  });

  testWidgets('empty and unchanged edits cannot send and cancel is harmless',
      (tester) async {
    await _openEditor(tester, model);
    expect(tester.widget<ButtonStyleButton>(_send).onPressed, isNull);
    await tester.enterText(_field, '  \n ');
    await tester.pumpAndSettle();
    expect(tester.widget<ButtonStyleButton>(_send).onPressed, isNull);
    await tester.enterText(_field, _edit);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Cancel'));

    expect(_field, findsNothing);
    expect(history.requests, isEmpty);
    expect(model.messages.first.content, _original);
    expect(model.composerTextController.text, _draft);
    expect(model.pendingFiles, [_pending]);
  });

  testWidgets('a stale editor cannot send an edit in a different chat',
      (tester) async {
    await _openEditor(tester, model);
    await tester.enterText(_field, _edit);
    await tester.pumpAndSettle();
    final oldSend = tester.widget<ButtonStyleButton>(_send).onPressed!;
    model.onTapNewChat();
    model.composerTextController.text = 'New draft';
    oldSend();
    await tester.pumpAndSettle();

    expect(_field, findsNothing);
    expect(history.requests, isEmpty);
    expect(model.selectedChat, isNull);
    expect(model.composerTextController.text, 'New draft');
  });
}
