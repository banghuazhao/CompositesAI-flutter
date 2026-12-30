import 'package:domain/auth/entities/user.dart';
import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_folder.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/chat/views/chat_screen.dart';
import 'package:swiftcomp/util/app_theme.dart';
import 'package:swiftcomp/util/others.dart';

class _Chats extends Fake implements ChatUseCase {
  final loads = <String>[];
  String? fail;

  @override
  Future<List<Message>> fetchMessages(Chat chat) async {
    loads.add(chat.id);
    if (fail == chat.id) throw StateError('offline');
    return [Message(role: 'user', content: 'Question in ${chat.id}')];
  }
}

class _Model extends ChatViewModel {
  _Model(_Chats source)
      : super(
          chatUseCase: source,
          authUseCase: MockAuthUseCase(),
          userUserCase: MockUserUseCase(),
        ) {
    isLoggedIn = true;
    user = User(id: 'owner', email: 'owner@example.test');
    chats = [carbon, glass, resin];
    selectedChat = carbon;
    messages = [Message(role: 'user', content: 'Question in a')];
  }

  final carbon = Chat(id: 'a', title: 'Carbon study');
  final glass = Chat(id: 'b', title: 'Glass layup');
  final resin = Chat(id: 'c', title: 'Resin notes');

  bool sending = false;
  @override
  bool get isSendingMessage => sending;
  @override
  Future<void> fetchAuthSessionNew() async {}
  @override
  Future<void> fetchChats() async {}
  @override
  Future<void> fetchTools() async {}
}

Finder get _search => find.byKey(const Key('chat-switch-search'));
Finder get _history => find.byKey(const Key('chat-open-history'));
Finder _row(String id) => find.byKey(ValueKey('chat-switch-$id'));

Future<S> _mount(WidgetTester tester, _Model model,
    {bool narrow = false}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize =
      narrow ? const Size(320, 680) : const Size(390, 844);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider<ChatViewModel>.value(
    value: model,
    child: MaterialApp(
      theme: narrow ? AppTheme.dark() : AppTheme.light(),
      locale: narrow ? const Locale('zh', 'HK') : const Locale('en'),
      supportedLocales: S.delegate.supportedLocales,
      localizationsDelegates: const [
        S.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(narrow ? 2 : 1),
            disableAnimations: true),
        child: child!,
      ),
      home: const ChatScreen(),
    ),
  ));
  await tester.pumpAndSettle();
  return S.of(tester.element(find.byType(ChatScreen)));
}

Future<void> _shortcut(WidgetTester tester,
    {LogicalKeyboardKey modifier = LogicalKeyboardKey.controlLeft}) async {
  await tester.sendKeyDownEvent(modifier);
  try {
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
  } finally {
    await tester.sendKeyUpEvent(modifier);
  }
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  late _Chats source;
  late _Model model;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPreferencesHelper.init();
    source = _Chats();
    model = _Model(source);
  });
  tearDown(() => model.dispose());

  testWidgets('Ctrl+K from New chat moves with arrows and opens only on Enter',
      (tester) async {
    model.onTapNewChat();
    await _mount(tester, model);
    await tester.enterText(find.byKey(const Key('chat-composer')), 'New draft');
    await _shortcut(tester);
    expect(tester.widget<TextField>(_search).focusNode!.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(source.loads, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(source.loads, ['b']);
    expect(model.messages.single.content, 'Question in b');
    expect(_search, findsNothing);
    expect(model.composerTextController.text, isEmpty);
    model.onTapNewChat();
    expect(model.composerTextController.text, 'New draft');
  });

  testWidgets(
      'Cmd+K shows recent chats once in opening order and restores a draft',
      (tester) async {
    model.selectedChat = model.glass;
    model.composerTextController.text = 'Private glass draft';
    model.selectedChat = model.resin;
    model.selectedChat = model.glass;
    model.selectedChat = model.carbon;
    model.composerTextController.text = 'Carbon draft';
    model.pinnedChats = [model.resin];
    model.chats.add(Chat(id: 'd', title: 'Another project'));
    final s = await _mount(tester, model);
    await _shortcut(tester, modifier: LogicalKeyboardKey.metaLeft);
    expect(find.text(s.Chat_history_recent), findsOneWidget);
    expect(_row('a'), findsNothing);
    expect(_row('c'), findsOneWidget);
    expect(tester.getTopLeft(_row('b')).dy,
        lessThan(tester.getTopLeft(_row('c')).dy));
    expect(tester.getTopLeft(_row('c')).dy,
        lessThan(tester.getTopLeft(_row('d')).dy));
    expect(find.text('Private glass draft'), findsNothing);
    await _tap(tester, _row('b'));
    expect(source.loads, ['b']);
    expect(model.composerTextController.text, 'Private glass draft');
    await _shortcut(tester);
    await _tap(tester, _row('a'));
    expect(model.composerTextController.text, 'Carbon draft');
  });

  testWidgets('favorites precede other results and labels are searchable',
      (tester) async {
    await model.chatCollections.setFavorites(['c'], true);
    await model.chatCollections.setLabel(['c'], 'Review', true);
    await _mount(tester, model);
    await _shortcut(tester);
    expect(tester.getTopLeft(_row('c')).dy,
        lessThan(tester.getTopLeft(_row('b')).dy));
    await tester.enterText(_search, 'REVIEW resin');
    await tester.pumpAndSettle();
    expect(_row('b'), findsNothing);
    expect(_row('c'), findsOneWidget);
    expect(source.loads, isEmpty);
    await _tap(tester, _row('c'));
    expect(source.loads, ['c']);
  });

  testWidgets('immediate Go uses the new search even before the next frame',
      (tester) async {
    await _mount(tester, model);
    await _shortcut(tester);
    await tester.enterText(_search, 'missing');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();
    expect(_search, findsOneWidget);
    expect(source.loads, isEmpty);
    await tester.enterText(_search, 'Resin');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();
    expect(source.loads, ['c']);
    expect(model.messages.single.content, 'Question in c');
    expect(_search, findsNothing);
  });

  testWidgets(
      'long press filters by folder and title without changing drawer search',
      (tester) async {
    model.chatFolders = [
      ChatFolder(id: 'lab', name: 'Lab', chats: [model.resin])
    ];
    await model.searchChatHistory('Glass');
    final s = await _mount(tester, model);
    await tester.longPress(_history);
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsNothing);
    await tester.enterText(_search, 'no match');
    await tester.pumpAndSettle();
    expect(find.text(s.Chat_no_matching_chats), findsOneWidget);
    await _tap(tester, find.byTooltip(s.Chat_clear_search));
    expect(_row('b'), findsOneWidget);
    await tester.enterText(_search, 'notes LAB');
    await tester.pumpAndSettle();
    expect(_row('b'), findsNothing);
    await _tap(tester, _row('c'));
    expect(source.loads, ['c']);
    expect(model.chatSearchQuery, 'Glass');
    expect(model.filteredChats, [model.glass]);
  });

  testWidgets('drawer switch button dismisses both surfaces on selection',
      (tester) async {
    await _mount(tester, model);
    await _tap(tester, _history);
    await _tap(tester, find.byKey(const Key('chat-history-switch')));
    expect(_search, findsOneWidget);
    await _tap(tester, _row('c'));
    expect(source.loads, ['c']);
    expect(_search, findsNothing);
    expect(find.byType(Drawer), findsNothing);
    expect(_history.hitTestable(), findsOneWidget);
  });

  testWidgets('shortcut in drawer search closes the drawer on selection',
      (tester) async {
    await _mount(tester, model);
    await _tap(tester, _history);
    await tester.enterText(
        find.byKey(const Key('chat-history-search')), 'resin');
    await tester.pump(const Duration(milliseconds: 400));
    await _shortcut(tester);
    await _tap(tester, _row('b'));
    expect(model.chatSearchQuery, 'resin');
    expect(source.loads, ['b']);
    expect(find.byType(Drawer), findsNothing);
    expect(_history.hitTestable(), findsOneWidget);
  });

  test('a stale retry cannot pull the reader back to a failed chat', () async {
    source.fail = model.resin.id;
    await model.selectChat(model.resin);
    final notice = model.activeError!;
    await model.selectChat(model.glass);
    await model.retryError(notice.id);
    expect(source.loads, ['c', 'b']);
    expect(model.selectedChat, model.glass);
    expect(model.messages.single.content, 'Question in b');
  });

  test('recent IDs stay bounded and expire with the account', () async {
    for (var i = 0; i < 30; i++) {
      model.selectedChat = Chat(id: '$i', title: 'Study $i');
    }
    expect(
        model.recentChatIds, ['28', '27', '26', '25', '24', '23', '22', '21']);
    await model.clearChatStateOnLogout();
    model.isLoggedIn = true;
    model.user = User(id: 'owner', email: 'owner@example.test');
    expect(model.recentChatIds, isEmpty);
  });

  testWidgets('switching while sending requires confirmation', (tester) async {
    final s = await _mount(tester, model);
    model.sending = true;
    await _shortcut(tester);
    await _tap(tester, _row('b'));
    expect(find.text(s.Chat_history_switch_confirm), findsOneWidget);
    expect(source.loads, isEmpty);
    await _tap(tester, find.text(s.Chat_cancel));
    expect(model.selectedChat, model.carbon);
    await _shortcut(tester);
    await _tap(tester, _row('b'));
    model.sending = false;
    await _tap(tester, find.text(s.Chat_history_switch_action));
    expect(source.loads, ['b']);
    expect(model.selectedChat, model.glass);
  });

  testWidgets('logout retires the open switcher and its private titles',
      (tester) async {
    await _mount(tester, model);
    await _shortcut(tester);
    expect(_row('b'), findsOneWidget);
    await model.clearChatStateOnLogout();
    await tester.pumpAndSettle();
    expect(_search, findsNothing);
    expect(find.text(model.glass.title), findsNothing);
    expect(source.loads, isEmpty);
    await _shortcut(tester);
    expect(_search, findsNothing);
  });

  testWidgets('320px at 2x with a keyboard keeps a long result accessible',
      (tester) async {
    model.glass.title = 'A very long glass layup study in a folder';
    model.glass.updatedAt = 1735689600;
    model.chatFolders = [
      ChatFolder(id: 'f', name: 'Experimental materials', chats: [model.glass])
    ];
    await _mount(tester, model, narrow: true);
    await _shortcut(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 390);
    await tester.enterText(_search, 'Glass');
    await tester.pumpAndSettle();
    expect(_row('b').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_search, findsNothing);
    expect(source.loads, isEmpty);
  });

  testWidgets('keyboard navigation follows a distant row in a lazy history',
      (tester) async {
    model.chats =
        List.generate(300, (i) => Chat(id: '$i', title: 'Project $i'));
    await _mount(tester, model);
    await _shortcut(tester);
    expect(_row('30'), findsNothing);
    for (var i = 0; i < 30; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
    }
    expect(_row('30').hitTestable(), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();
    expect(source.loads, ['30']);
  });
}
