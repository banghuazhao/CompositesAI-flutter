import 'dart:async';

import 'package:domain/auth/entities/user.dart';
import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/chat/views/chat_screen.dart';
import 'package:swiftcomp/presentation/chat/views/message_list.dart';
import 'package:swiftcomp/util/others.dart';

class _Chats extends Fake implements ChatUseCase {
  final saved = <String, List<Message>>{};
  Completer<void>? loading;

  @override
  Future<List<Message>> fetchMessages(Chat chat) async {
    await loading?.future;
    return [
      for (final message in saved[chat.id]!) Message.fromJson(message.toJson())
    ];
  }
}

class _Model extends ChatViewModel {
  _Model(_Chats chats)
      : super(
          chatUseCase: chats,
          authUseCase: MockAuthUseCase(),
          userUserCase: MockUserUseCase(),
        ) {
    isLoggedIn = true;
    user = User(id: 'account', email: 'a@example.test');
  }

  @override
  Future<void> fetchAuthSessionNew() async {}
  @override
  Future<void> fetchChats() async {}
  @override
  Future<void> fetchTools() async {}
}

void main() {
  final a = Chat(id: 'a', title: 'First');
  final b = Chat(id: 'b', title: 'Second');
  late _Chats chats;
  late _Model model;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPreferencesHelper.init();
    chats = _Chats();
    for (final chat in [a, b]) {
      chats.saved[chat.id] = [
        for (var i = 0; i < 45; i++)
          Message(role: 'user', content: 'Question $i')
      ];
    }
    model = _Model(chats);
  });
  tearDown(() => model.dispose());

  Finder row(String id) => find.byKey(ValueKey(id));
  double top(WidgetTester tester, String id) =>
      tester.getTopLeft(row(id)).dy -
      tester.getTopLeft(find.byType(MessageList)).dy;

  Future<void> mount(WidgetTester tester) async {
    await model.selectChat(a);
    await tester.pumpWidget(ChangeNotifierProvider<ChatViewModel>.value(
      value: model,
      child: const MaterialApp(
        localizationsDelegates: [S.delegate],
        home: ChatScreen(),
      ),
    ));
    await tester.pumpAndSettle();
    model.scrollController.jumpTo(0);
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, Chat chat) async {
    await model.selectChat(chat);
    await tester.pumpAndSettle();
    expect(model.selectedChat?.id, chat.id);
    expect(model.messages, isNotEmpty);
  }

  testWidgets('reloads a deep answer at its previous line after the loading UI',
      (tester) async {
    final answer = Message(
        role: 'assistant',
        content: 'Long explanation of ply orientation.\n\n' * 60);
    chats.saved[a.id]![1] = answer;
    await mount(tester);
    model.composerTextController.text = 'Unsaved question';
    model.scrollController.jumpTo(top(tester, answer.id) + 718);
    await tester.pumpAndSettle();
    expect(top(tester, answer.id), closeTo(-718, 1));

    chats.loading = Completer();
    final loading = model.selectChat(b);
    await tester.pump();
    expect(find.byType(MessageList), findsNothing);
    chats.loading!.complete();
    await loading;
    await tester.pumpAndSettle();
    expect(model.composerTextController.text, isEmpty);
    expect(model.scrollController.position.extentAfter, closeTo(0, 1));

    await open(tester, a);
    expect(top(tester, answer.id), closeTo(-718, 1));
    expect(model.composerTextController.text, 'Unsaved question');
    expect(find.byKey(const Key('chat-jump-to-latest')), findsOneWidget);
    model.scrollToBottom(force: true);
    await tester.pumpAndSettle();
    expect(row(answer.id), findsNothing);
  });

  testWidgets('independent lines survive rapid switches and a stale load',
      (tester) async {
    await mount(tester);
    final first = model.messages[1].id;
    model.scrollController.jumpTo(top(tester, first) + 20);
    await tester.pumpAndSettle();
    await open(tester, b);
    model.scrollController.jumpTo(0);
    await tester.pumpAndSettle();
    final second = model.messages[4].id;
    model.scrollController.jumpTo(top(tester, second) + 35);
    await tester.pumpAndSettle();

    final slow = chats.loading = Completer<void>();
    final obsolete = model.selectChat(a);
    await tester.pump();
    chats.loading = null;
    await open(tester, b);
    slow.complete();
    await obsolete;
    await tester.pumpAndSettle();
    expect(top(tester, second), closeTo(-35, 1));
    await open(tester, a);
    expect(top(tester, first), closeTo(-20, 1));
    await open(tester, b);
    expect(top(tester, second), closeTo(-35, 1));
  });

  testWidgets('a new chat keeps its own draft and the previous chat’s place',
      (tester) async {
    await mount(tester);
    final id = model.messages[3].id;
    model.scrollController.jumpTo(top(tester, id) + 28);
    await tester.pumpAndSettle();
    model.onTapNewChat();
    await tester.pumpAndSettle();
    expect(find.byType(MessageList), findsNothing);
    model.composerTextController.text = 'Separate draft';
    await open(tester, a);
    expect(top(tester, id), closeTo(-28, 1));
    expect(model.composerTextController.text, isEmpty);
    model.onTapNewChat();
    await tester.pumpAndSettle();
    expect(model.composerTextController.text, 'Separate draft');
  });

  for (final reason in [
    'account changed',
    'message edited',
    'message removed',
    'branch changed',
    'already at end'
  ]) {
    testWidgets('opens at the latest message when $reason', (tester) async {
      await mount(tester);
      final id = model.messages[2].id;
      final controller = model.scrollController;
      controller.jumpTo(reason == 'already at end'
          ? controller.position.maxScrollExtent
          : top(tester, id) + 20);
      await tester.pumpAndSettle();
      await open(tester, b);
      final path = chats.saved[a.id]!;
      switch (reason) {
        case 'account changed':
          model.user = User(id: 'other', email: 'b@example.test');
        case 'message edited':
          path[2].content = 'Different';
        case 'message removed':
          path.removeAt(2);
        case 'branch changed':
          path.last = Message(role: 'user', content: 'Different branch');
      }
      await open(tester, a);
      expect(controller.position.extentAfter, closeTo(0, 1));
      expect(row(id), findsNothing);
    });
  }
}
