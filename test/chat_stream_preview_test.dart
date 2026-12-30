import 'dart:async';

import 'package:domain/auth/entities/user.dart';
import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_model.dart';
import 'package:domain/chat/entities/chat_stream_event.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/chat/views/ai_markdown_message.dart';
import 'package:swiftcomp/presentation/chat/views/chat_screen.dart';
import 'package:swiftcomp/presentation/chat/views/chat_stream_preview.dart';
import 'package:swiftcomp/presentation/chat/views/message_list.dart';
import 'package:swiftcomp/util/app_interactions.dart';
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
  testWidgets('smooths bursts on grapheme boundaries, drops obsolete frames',
      (tester) async {
    Future<void> show(String source, {bool reduced = false}) =>
        tester.pumpWidget(MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: ChatStreamPreview(source: source, builder: (s) => Text(s)),
          ),
        ));

    const family = '👩‍👩‍👧‍👦';
    await show('A');
    await show('A$family$family$family$family🇭🇰BCDE');
    expect(find.text('A$family$family$family$family🇭🇰'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 35));
    expect(find.text('A$family$family$family$family🇭🇰BCDE'), findsOneWidget);
    await show('Replaced');
    expect(find.text('Replaced'), findsOneWidget);
    await show('Replaced 123456789');
    await show('Corrected');
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.text('Corrected'), findsOneWidget);
    await show('Corrected 123456789', reduced: true);
    expect(find.text('Corrected 123456789'), findsOneWidget);
    await show('Corrected 123456789', reduced: false);
    await show('Corrected 123456789 other output');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 40));
    expect(tester.takeException(), isNull);
  });

  group('chat stream', () {
    late FakeChatUseCase api;
    late _Model model;
    late StreamController<ChatStreamEvent> events;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await SharedPreferencesHelper.init();
    });

    // Keep the model, both stream controllers and the completers on the
    // same virtual clock as the mounted widgets.
    void prepare() {
      api = FakeChatUseCase();
      model = _Model(api);
      events = StreamController<ChatStreamEvent>(sync: true);
      api.sendMessagesHandler = (messages, chat, id,
              {List<String> toolIds = const [], ChatModel? model}) =>
          events.stream;
    }

    Future<void> mount(WidgetTester tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      addTearDown(model.dispose);
      await tester.pumpWidget(ChangeNotifierProvider<ChatViewModel>.value(
        value: model,
        child: const MaterialApp(home: ChatScreen()),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    String answer(WidgetTester tester) => tester
        .widget<AiMarkdownMessage>(find.byType(AiMarkdownMessage).last)
        .markdown;

    Future<void> finish(WidgetTester tester, Future<void> send) async {
      // Cancelling an already closed subscription may return Dart's shared
      // completed Future. Let its root-zone continuation run between pumps.
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(model.isSendingMessage, isFalse);
      await send;
    }

    testWidgets('first prompt is visible before creation, then tools and text',
        (tester) async {
      prepare();
      final creation = Completer<Chat>();
      api.createChatHandler = (_) => creation.future;
      await mount(tester);
      final send = model.sendInputMessage('Compare laminates');
      await tester.pump();
      await tester.pump();
      expect(find.text('Compare laminates'), findsOneWidget);
      expect(find.text('Thinking…'), findsOneWidget);
      final dots = tester.element(find.byKey(const Key('chat-response-dots')));
      creation.complete(Chat(id: 'first', title: 'Comparison'));
      await tester.pump();
      await tester.pump();
      expect(events.hasListener, isTrue);
      expect(tester.element(find.byKey(const Key('chat-response-dots'))),
          same(dots));
      events.add(const ChatStreamEvent(
        status: ToolStatus(
            action: 'web_search', description: 'Checking sources', done: false),
      ));
      await tester.pump();
      expect(find.text('Checking sources'), findsOneWidget);
      events.add(const ChatStreamEvent(
        content: '**Glass',
        status: ToolStatus(action: 'web_search', done: true),
      ));
      await tester.pump();
      expect(find.text('Writing…'), findsOneWidget);
      expect(find.byKey(const Key('chat-response-dots')), findsNothing);
      expect(answer(tester), '**Glass**');
      expect(model.messages.last.content, '**Glass');
      events.add(const ChatStreamEvent(content: ' fiber** insulates.'));
      await tester.pump(const Duration(milliseconds: 42));
      expect(answer(tester), isNot(model.messages.last.content));
      final saving = Completer<void>();
      api.saveAnswer = () => saving.future;
      unawaited(events.close());
      await tester.pump();
      await tester.pump();
      expect(answer(tester), '**Glass fiber** insulates.');
      expect(find.text('Writing…'), findsNothing);
      expect(find.byTooltip('Saving response…'), findsOneWidget);
      expect(find.byTooltip('Stop generating'), findsNothing);
      saving.complete();
      await finish(tester, send);
      expect(find.byTooltip('Saving response…'), findsNothing);
      expect(api.persistedSnapshots.last.last.content,
          '**Glass fiber** insulates.');
    });

    testWidgets(
        'find in chat sees new text and an interruption keeps one partial answer',
        (tester) async {
      prepare();
      model.selectedChat = Chat(id: 'thread', title: 'Materials');
      await mount(tester);
      final send = model.sendInputMessage('Compare options');
      await tester.pump();
      await tester.pump();
      events.add(const ChatStreamEvent(content: 'Glass'));
      await tester.pump();
      await tester.tap(find.byKey(const Key('chat-find-in-chat')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const Key('chat-search-field')), 'carbon');
      await tester.pumpAndSettle();
      expect(find.text('No matching messages.'), findsOneWidget);
      events.add(const ChatStreamEvent(content: ' or carbon'));
      await tester.pump(const Duration(milliseconds: 45));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chat-search-result-1')), findsOneWidget);
      await tester.tap(find.byKey(const Key('chat-search-close')));
      await tester.pumpAndSettle();
      events.addError(StateError('Closed by server'));
      await finish(tester, send);
      expect(answer(tester), 'Glass or carbon');
      expect(
          find.descendant(
            of: find.byType(MessageList),
            matching: find.text('Response interrupted'),
          ),
          findsOneWidget);
      expect(find.text('Writing…'), findsNothing);
      unawaited(events.close());
    });

    testWidgets('new text updates only the live answer and stop flushes it',
        (tester) async {
      prepare();
      final cancel = Completer<void>();
      events.onCancel = () => cancel.future;
      model.selectedChat = Chat(id: 'thread', title: 'Materials');
      model.messages = [
        Message(role: 'user', content: 'Previous'),
        Message(role: 'assistant', content: 'Earlier text')..isDone = true,
      ];
      await mount(tester);
      final send = model.sendInputMessage('New question');
      await tester.pump();
      await tester.pump();
      final previous = tester
          .widget<AiMarkdownMessage>(find.byType(AiMarkdownMessage).first);
      final stop = find.byKey(const Key('chat-stop-generating'));
      final button = tester.widget<Pressable>(stop);
      events.add(const ChatStreamEvent(content: 'Carbon'));
      await tester.pump();
      expect(answer(tester), 'Carbon');
      events.add(
          const ChatStreamEvent(content: 'Glass fiber', replacesContent: true));
      await tester.pump(const Duration(milliseconds: 41));
      expect(answer(tester), 'Glass fiber');
      expect(
          tester
              .widget<AiMarkdownMessage>(find.byType(AiMarkdownMessage).first),
          same(previous));
      expect(tester.widget<Pressable>(stop), same(button));
      events.add(const ChatStreamEvent(content: ' **partial'));
      await tester.tap(stop);
      await tester.pump();
      expect(answer(tester), 'Glass fiber **partial');
      expect(find.text('Stopping…'), findsOneWidget);
      expect(tester.widget<Pressable>(stop).onTap, isNull);
      cancel.complete();
      await finish(tester, send);
      expect(find.text('Response stopped'), findsOneWidget);
      expect(api.persistedSnapshots.last.last.content, 'Glass fiber **partial');
      unawaited(events.close());
    });
  });
}
