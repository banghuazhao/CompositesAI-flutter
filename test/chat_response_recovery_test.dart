import 'dart:async';

import 'package:domain/auth/entities/user.dart';
import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/entities/chat.dart';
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
import 'package:swiftcomp/presentation/chat/views/chat_response_recovery.dart';
import 'package:swiftcomp/presentation/chat/views/chat_screen.dart';
import 'package:swiftcomp/util/others.dart';

import 'chat_view_model_test.dart' show FakeChatUseCase;

class _Model extends ChatViewModel {
  _Model(FakeChatUseCase api)
      : super(
          chatUseCase: api,
          authUseCase: MockAuthUseCase(),
          userUserCase: MockUserUseCase(),
        ) {
    isLoggedIn = true;
    user = User(id: 'a', email: 'reader@example.test');
  }

  @override
  Future<void> fetchAuthSessionNew() async {}
  @override
  Future<void> fetchTools() async {}
  @override
  Future<void> fetchChats() async {}
}

void main() {
  late _Model model;
  late FakeChatUseCase api;
  late StreamController<ChatStreamEvent> stream;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPreferencesHelper.init();
  });

  Future<void> mount(WidgetTester tester,
      {bool existing = true,
      List<Message> history = const [],
      Locale? locale}) async {
    api = FakeChatUseCase();
    model = _Model(api);
    api.sendMessagesHandler = (messages, chat, id,
        {List<String> toolIds = const [], ChatModel? model}) {
      stream = StreamController<ChatStreamEvent>(sync: true);
      return stream.stream;
    };
    if (existing) {
      model.selectedChat = Chat(id: 'thread', title: 'Materials');
      model.messages = history.toList();
    }
    addTearDown(model.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize =
        locale == null ? const Size(390, 844) : const Size(320, 820);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<ChatViewModel>.value(
      value: model,
      child: MaterialApp(
        locale: locale,
        supportedLocales: S.delegate.supportedLocales,
        localizationsDelegates: const [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(locale == null ? 1 : 2)),
          child: child!,
        ),
        home: const ChatScreen(),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> pumpRequest(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 65));
    expect(model.isSendingMessage, isTrue);
    expect(stream.hasListener, isTrue);
  }

  Future<void> settle(WidgetTester tester) async {
    // Closed stream subscriptions may use Dart's root-zone completed future.
    for (int i = 0; i < 3 && model.isSendingMessage; i++) {
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    }
    expect(model.isSendingMessage, isFalse);
    await tester.pumpAndSettle();
  }

  Future<void> complete(WidgetTester tester, String text) async {
    stream.add(ChatStreamEvent(content: text));
    unawaited(stream.close());
    await settle(tester);
  }

  testWidgets(
      'failed first creation keeps its question and a single guarded retry',
      (tester) async {
    await mount(tester, existing: false);
    api.createChatHandler = (_) async {
      if (api.createChatCalls == 1) throw TimeoutException('timeout');
      return Chat(id: 'created', title: 'Thread');
    };
    await model.sendInputMessage('Original question');
    await tester.pumpAndSettle();
    final question = model.messages.single;
    expect(find.text('Original question'), findsOneWidget);
    expect(find.text('Message not sent'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    final retry = find.byKey(Key('chat-retry-${question.id}'));
    final oldRetry = tester.widget<TextButton>(retry).onPressed!;
    await tester.tap(retry);
    await pumpRequest(tester);
    expect(find.text('Trying again…'), findsOneWidget);
    expect(find.byType(ChatResponseRecovery), findsNothing);
    await complete(tester, 'First answer');
    oldRetry();
    await tester.pump();
    expect(api.createChatCalls, 2);
    expect(api.sendMessagesCalls, 1);
    expect(model.messages.first, same(question));
    expect(model.messages.last.content, 'First answer');
  });

  testWidgets('an empty stop retries the prompt without a second user turn',
      (tester) async {
    await mount(tester);
    unawaited(model.sendInputMessage('Which fiber?'));
    await pumpRequest(tester);
    await tester.tap(find.byKey(const Key('chat-stop-generating')));
    await settle(tester);
    expect(find.text('Response stopped'), findsOneWidget);
    final question = model.messages.single;
    expect(find.byKey(Key('chat-continue-${question.id}')), findsNothing);
    await tester.tap(find.byKey(Key('chat-retry-${question.id}')));
    await pumpRequest(tester);
    await complete(tester, 'Glass');
    expect(model.messages, hasLength(2));
    expect(model.messages.first, same(question));
    expect(api.sendMessagesCalls, 2);
  });

  testWidgets('interruption offers a single follow-up and preserves the draft',
      (tester) async {
    await mount(tester);
    unawaited(model.sendInputMessage('Compare composites'));
    await pumpRequest(tester);
    stream.add(const ChatStreamEvent(content: 'The first option'));
    stream.addError(StateError('lost connection'));
    await settle(tester);
    final part = model.messages.last;
    expect(find.text('Response interrupted'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    model.composerTextController.text = 'Unsent notes';
    await tester.pumpAndSettle();
    final followUp = find.byKey(Key('chat-continue-${part.id}'));
    final stale = tester.widget<FilledButton>(followUp).onPressed!;
    await tester.tap(followUp);
    await pumpRequest(tester);
    expect(model.messages[1], same(part));
    expect(model.messages[2].content,
        S.of(tester.element(find.byType(ChatScreen))).Chat_continue_prompt);
    await complete(tester, 'has lower density.');
    stale();
    await tester.pump();
    expect(api.sendMessagesCalls, 2);
    expect(model.composerTextController.text, 'Unsent notes');
    expect(find.byType(ChatResponseRecovery), findsNothing);
  });

  testWidgets(
      'failed regeneration restores text, retry saves a version, chooser restores the original',
      (tester) async {
    final question = Message(role: 'user', content: 'Which fiber?');
    final original = Message(role: 'assistant', content: 'Carbon')
      ..isDone = true;
    await mount(tester, history: [question, original]);
    final regenerate = find.byKey(Key('chat-inline-regenerate-${original.id}'));
    await tester.tap(regenerate);
    await pumpRequest(tester);
    expect(find.text('Generating another version…'), findsOneWidget);
    stream.addError(TimeoutException('deadline'));
    await settle(tester);
    expect(model.messages.last, same(original));
    expect(find.text('Previous response restored'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    await tester.tap(find.byKey(Key('chat-retry-${original.id}')));
    await pumpRequest(tester);
    await complete(tester, 'Glass');
    final replacement = model.messages.last;
    expect(model.responseVariants(replacement), [original, replacement]);
    expect(find.byType(ChatResponseRecovery), findsNothing);
    final versions =
        find.byKey(Key('chat-response-versions-${replacement.id}'));
    await tester.ensureVisible(versions);
    await tester.pumpAndSettle();
    await tester.tap(versions);
    await tester.pumpAndSettle();
    expect(find.text('Response versions'), findsOneWidget);
    await tester.tap(find.byKey(Key('chat-response-version-${original.id}')));
    await tester.pumpAndSettle();
    expect(model.messages.last, same(original));
    expect(find.byType(ChatResponseRecovery), findsNothing);
    expect(api.sendMessagesCalls, 2);
  });

  for (final locale in [
    const Locale('en'),
    const Locale('zh'),
    const Locale('zh', 'HK')
  ]) {
    testWidgets(
        'partial recovery controls fit 320px at double text size in $locale',
        (tester) async {
      final part = Message(
          role: 'assistant',
          content: 'Partial answer',
          statusHistory: const [
            ToolStatus(action: 'response_stopped', done: true)
          ])
        ..isDone = true;
      await mount(tester,
          locale: locale,
          history: [Message(role: 'user', content: 'Question'), part]);
      for (final action in ['continue', 'inline-regenerate']) {
        final button = find.byKey(Key('chat-$action-${part.id}'));
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
        expect(tester.getRect(button).right, lessThanOrEqualTo(320));
        expect(button.hitTestable(), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
