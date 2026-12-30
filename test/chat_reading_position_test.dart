import 'package:domain/auth/entities/user.dart';
import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/model/chat_message_search.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/chat/views/chat_turn_navigation.dart';
import 'package:swiftcomp/presentation/chat/views/message_list.dart';

class _UseCase extends Fake implements ChatUseCase {}

class _Model extends ChatViewModel {
  _Model()
      : super(
          chatUseCase: _UseCase(),
          authUseCase: MockAuthUseCase(),
          userUserCase: MockUserUseCase(),
        ) {
    isLoggedIn = true;
    user = User(id: 'account', email: 'a@example.test');
    selectedChat = Chat(id: 'a', title: 'Composites');
    messages = [
      for (var i = 0; i < 40; i++)
        Message(role: 'user', content: 'Entry $i${'\nExtra line' * (i % 3)}'),
    ];
  }

  bool changingBranch = false;
  @override
  bool get isChangingBranch => changingBranch;

  void changed() => notifyListeners();
}

void main() {
  late _Model model;
  late ValueNotifier<MessageList> list;
  setUp(() {
    model = _Model();
    list = ValueNotifier(const MessageList(bottomContentPadding: 84));
  });
  tearDown(() {
    list.dispose();
    model.dispose();
  });

  Finder row(int index) => find.byKey(ValueKey(model.messages[index].id));
  double top(WidgetTester tester, int index) =>
      tester.getTopLeft(row(index)).dy -
      tester.getTopLeft(find.byType(MessageList)).dy;

  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(ChangeNotifierProvider<ChatViewModel>.value(
      value: model,
      child: MaterialApp(
        localizationsDelegates: const [S.delegate],
        home: Scaffold(
          body: ValueListenableBuilder<MessageList>(
            valueListenable: list,
            builder: (context, widget, _) => Padding(
              padding:
                  EdgeInsets.only(top: widget.searchTarget == null ? 0 : 52),
              child: widget,
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> navigate(WidgetTester tester,
      {int? hit, int? turn, bool restore = false, bool settle = true}) async {
    list.value = MessageList(
      bottomContentPadding: 84,
      searchTarget: hit == null
          ? null
          : ChatMessageSearch.find(model.messages, 'Entry')
              .firstWhere((match) => match.messageIndex == hit),
      turnTarget: turn == null
          ? null
          : ChatTurnNavigation.source(model, turn, turn + 1),
      restoreReadingRevision:
          list.value.restoreReadingRevision + (restore ? 1 : 0),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  testWidgets('returns to the same line of a long answer after several hits',
      (tester) async {
    model.messages[1] = Message(
        role: 'assistant', content: 'Test results for the laminate.\n\n' * 60);
    const draft = TextEditingValue(
        text: 'My draft',
        selection: TextSelection(baseOffset: 1, extentOffset: 4));
    model.composerTextController.value = draft;
    await mount(tester);
    model.scrollController.jumpTo(top(tester, 1) + 720);
    await tester.pumpAndSettle();
    expect(top(tester, 1), closeTo(-720, 1));
    for (final hit in [29, 0, 38]) {
      await navigate(tester, hit: hit);
      expect(
          find.byKey(ValueKey('chat-search-highlight-$hit')), findsOneWidget);
    }
    await navigate(tester, restore: true);
    expect(top(tester, 1), closeTo(-720, 1));
    expect(model.composerTextController.value, draft);
  });

  testWidgets('a negative offset before the selected turn is restored visually',
      (tester) async {
    await mount(tester);
    await navigate(tester, turn: 25);
    model.scrollController.jumpTo(-240);
    await tester.pumpAndSettle();
    final previous = top(tester, 24);
    expect(model.scrollController.offset, isNegative);
    await navigate(tester, hit: 3);
    await navigate(tester, restore: true);
    expect(top(tester, 24), closeTo(previous, 1));
  });

  testWidgets(
      'returns to the end when the last result is shorter than a screen',
      (tester) async {
    await mount(tester);
    await navigate(tester, turn: 38);
    model.scrollController
        .jumpTo(model.scrollController.position.maxScrollExtent);
    await tester.pumpAndSettle();
    final previous = top(tester, 39);
    await navigate(tester, hit: 0);
    await navigate(tester, restore: true);
    expect(top(tester, 39), closeTo(previous, 1));
    expect(model.scrollController.position.extentAfter, closeTo(0, 1));
  });

  testWidgets('close stays on the hit and a later search saves a new position',
      (tester) async {
    await mount(tester);
    await navigate(tester, hit: 18);
    model.scrollController.jumpTo(54);
    await tester.pumpAndSettle();
    await navigate(tester);
    expect(model.scrollController.offset, closeTo(54, 1));
    final previous = top(tester, 18);
    await navigate(tester, hit: 4);
    await navigate(tester, restore: true);
    expect(top(tester, 18), closeTo(previous, 1));
  });

  testWidgets('a scroll after return cancels any pending adjustment',
      (tester) async {
    await mount(tester);
    model.scrollController.jumpTo(top(tester, 1) + 20);
    await tester.pumpAndSettle();
    await navigate(tester, hit: 28);
    await navigate(tester, restore: true, settle: false);
    model.scrollController.jumpTo(210);
    await tester.pumpAndSettle();
    expect(model.scrollController.offset, closeTo(210, 1));
  });

  for (final change in ['edit', 'replacement', 'branch', 'account', 'chat']) {
    testWidgets('a $change invalidates the previous reading position',
        (tester) async {
      await mount(tester);
      await navigate(tester, turn: 14);
      model.scrollController.jumpTo(40);
      await tester.pumpAndSettle();
      expect(top(tester, 14), lessThan(0));
      await navigate(tester, hit: 34);
      final original = model.messages[14];
      switch (change) {
        case 'edit':
          original.content += ' changed';
        case 'replacement':
          model.messages[14] = Message.fromJson({
            'id': original.id,
            'role': original.role,
            'content': original.content,
          });
        case 'branch':
          model.changingBranch = true;
          model.changed();
          model.changingBranch = false;
        case 'account':
          model.user = User(id: 'other', email: 'b@example.test');
        case 'chat':
          model.selectedChat = Chat(id: 'b', title: 'Other chat');
      }
      model.changed();
      await navigate(tester, restore: true);
      expect(row(14), findsNothing);
    });
  }
}
