import 'package:domain/auth/entities/user.dart';
import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_folder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/chat/views/chat_list.dart';
import 'package:swiftcomp/util/app_theme.dart';

class _Chats extends Fake implements ChatUseCase {
  @override
  Future<List<Chat>> fetchChatsByFolder(String folderId) async => [
        Chat(id: 'project', title: 'Lab measurements', folderId: folderId),
        Chat(id: 'other', title: 'Field notes', folderId: folderId),
      ];

  @override
  Future<List<Chat>> fetchArchivedChats() async =>
      [Chat(id: 'archived', title: 'Archived study')];
}

class _Model extends ChatViewModel {
  _Model()
      : super(
          chatUseCase: _Chats(),
          authUseCase: MockAuthUseCase(),
          userUserCase: MockUserUseCase(),
        ) {
    isLoggedIn = true;
    user = User(id: 'owner', email: 'owner@example.test');
    allChatsLoaded = true;
    chats = [
      Chat(id: 'a', title: 'Carbon laminates'),
      Chat(id: 'b', title: 'Glass laminates'),
    ];
    selectedChat = chats.first;
  }

  final selections = <String>[];

  @override
  Future<void> selectChat(Chat chat) async {
    selections.add(chat.id);
    selectedChat = chat;
    notifyListeners();
  }
}

Finder _row(String id) => find.byKey(ValueKey('chat-history-row-$id'));
Finder get _all => find.byKey(const Key('chat-history-all'));
Finder get _drafts => find.byKey(const Key('chat-history-drafts'));
Finder get _archived => find.byKey(const Key('chat-history-archived'));

Future<ScaffoldState> _open(
  WidgetTester tester,
  _Model model, {
  Size size = const Size(390, 844),
  Locale locale = const Locale('en'),
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider<ChatViewModel>.value(
    value: model,
    child: MaterialApp(
      theme: scale == 1 ? AppTheme.light() : AppTheme.dark(),
      locale: locale,
      supportedLocales: S.delegate.supportedLocales,
      localizationsDelegates: const [
        S.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: const Scaffold(drawer: ChatList(), body: SizedBox.expand()),
    ),
  ));
  await tester.pumpAndSettle();
  final scaffold = tester.state<ScaffoldState>(find.byType(Scaffold));
  scaffold.openDrawer();
  await tester.pumpAndSettle();
  return scaffold;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  late _Model model;
  setUp(() => model = _Model());
  tearDown(() => model.dispose());

  testWidgets(
      'long histories build lazily and keep search and new chat in reach',
      (tester) async {
    model.chats = List.generate(400, (i) => Chat(id: '$i', title: 'Study $i'));
    model.selectedChat = model.chats.first;
    final scaffold = await _open(tester, model);
    final search = find.byType(TextField);
    final create = find.byTooltip('New chat');
    final searchOrigin = tester.getTopLeft(search);
    final createOrigin = tester.getTopLeft(create);
    expect(_row('0'), findsOneWidget);
    expect(_row('399'), findsNothing);
    model.chatListScrollController.jumpTo(3000);
    await tester.pumpAndSettle();
    expect(_row('0'), findsNothing);
    expect(tester.getTopLeft(search), searchOrigin);
    expect(tester.getTopLeft(create), createOrigin);
    expect(search.hitTestable(), findsOneWidget);
    await tester.enterText(search, 'Study 399');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(_row('399').hitTestable(), findsOneWidget);
    await _tap(tester, create);
    expect(scaffold.isDrawerOpen, isFalse);
    expect(model.selectedChat, isNull);
  });

  testWidgets(
      'active chat closes the drawer without reloading the conversation',
      (tester) async {
    model.selectedChat = Chat(id: 'a', title: 'Current conversation');
    final scaffold = await _open(tester, model);
    await _tap(tester, _row('a'));
    expect(scaffold.isDrawerOpen, isFalse);
    expect(model.selections, isEmpty);
    scaffold.openDrawer();
    await tester.pumpAndSettle();
    await _tap(tester, _row('b'));
    expect(scaffold.isDrawerOpen, isFalse);
    expect(model.selections, ['b']);
  });

  testWidgets('pinned and folder chats stay out of the date sections',
      (tester) async {
    final now = DateTime.now();
    Chat daysAgo(int days) => Chat(
          id: 'day-$days',
          title: 'Study $days',
          updatedAt: DateTime(now.year, now.month, now.day - days, 12)
              .millisecondsSinceEpoch,
        );
    model.pinnedChats = [model.chats.first];
    model.chatFolders = [
      ChatFolder(
          id: 'f',
          name: 'Projects',
          isExpanded: true,
          chats: [model.chats.last]),
    ];
    model.chats.addAll([60, 12, 4, 1, 0].map(daysAgo));
    await _open(tester, model, size: const Size(430, 1500));
    expect(_row('a'), findsOneWidget);
    expect(_row('b'), findsOneWidget);
    final strings = S.of(tester.element(find.byType(ChatList)));
    final headings = [
      strings.Chat_history_today,
      strings.Chat_history_yesterday,
      strings.Chat_history_week,
      strings.Chat_history_month,
      strings.Chat_history_earlier,
    ];
    var last = 0.0;
    for (final title in headings) {
      final top = tester.getTopLeft(find.text(title)).dy;
      expect(top, greaterThan(last));
      last = top;
    }
  });

  testWidgets('drafts include pinned and folder chats without exposing text',
      (tester) async {
    model.pinnedChats = [model.chats.first];
    final folderChat = Chat(id: 'c', title: 'Notes in a folder');
    model.chatFolders = [
      ChatFolder(id: 'f', name: 'Projects', chats: [folderChat])
    ];
    model.composerTextController.text = 'PRIVATE content A';
    model.selectedChat = folderChat;
    model.composerTextController.text = 'PRIVATE content C';
    model.selectedChat = model.chats.last;
    await _open(tester, model);
    await _tap(tester, _drafts);
    expect(_row('a'), findsOneWidget);
    expect(_row('c'), findsOneWidget);
    expect(_row('b'), findsNothing);
    expect(find.textContaining('PRIVATE'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('PRIVATE')), findsNothing);
    await _tap(tester, _all);
    expect(_row('b'), findsOneWidget);
    expect(model.selections, isEmpty);
  });

  testWidgets('archived chat options offer restore and omit pin and move',
      (tester) async {
    await _open(tester, model);
    await _tap(tester, _archived);
    expect(_row('archived'), findsOneWidget);
    expect(_row('a'), findsNothing);
    final strings = S.of(tester.element(find.byType(ChatList)));
    await _tap(tester, find.byTooltip(strings.Chat_chat_options));
    expect(find.text(strings.Chat_restore), findsOneWidget);
    expect(find.text(strings.Chat_archive), findsNothing);
    expect(find.text(strings.Chat_pin), findsNothing);
    expect(find.text(strings.Chat_unpin), findsNothing);
    expect(find.text(strings.Chat_move_to_folder), findsNothing);
  });

  testWidgets('a new-chat draft can be resumed without previewing its text',
      (tester) async {
    model.onTapNewChat();
    model.composerTextController.text = 'PRIVATE new draft';
    model.selectedChat = model.chats.first;
    final scaffold = await _open(tester, model);
    await _tap(tester, _drafts);
    expect(find.textContaining('PRIVATE'), findsNothing);
    await _tap(tester, find.byKey(const Key('chat-history-new-draft')));
    expect(scaffold.isDrawerOpen, isFalse);
    expect(model.selectedChat, isNull);
    expect(model.composerTextController.text, 'PRIVATE new draft');
  });

  testWidgets('folder previews and scoped search never replace each other',
      (tester) async {
    model.chatFolders = [
      ChatFolder(
          id: 'lab',
          name: 'Test lab',
          chats: [Chat(id: 'preview', title: 'Preview title')])
    ];
    await _open(tester, model);
    await _tap(tester, find.byKey(const Key('chat-folder-expand-lab')));
    expect(_row('preview'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('chat-folder-lab')));
    expect(_row('preview'), findsNothing);
    await tester.enterText(find.byType(TextField), 'lab');
    await tester.pump(const Duration(milliseconds: 400));
    expect(_row('project'), findsOneWidget);
    expect(_row('other'), findsNothing);
    expect(_row('b'), findsNothing);
    expect(model.selectedChatFolder?.id, 'lab');
    await _tap(tester, find.byTooltip('Clear search'));
    expect(_row('other'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('chat-history-folder-back')));
    expect(_row('preview'), findsOneWidget);
    expect(model.selectedChatFolder, isNull);
  });

  testWidgets(
      'archive search stays scoped and stale searches cannot cross tabs',
      (tester) async {
    await _open(tester, model);
    final search = find.byType(TextField);
    await tester.enterText(search, 'Carbon');
    await _tap(tester, _archived);
    await tester.pump(const Duration(milliseconds: 400));
    expect(_row('archived'), findsOneWidget);
    await tester.enterText(search, 'Glass');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('No matching chats'), findsOneWidget);
    expect(_row('b'), findsNothing);
    expect(model.showingArchivedChats, isTrue);
    await _tap(tester, find.byTooltip('Clear search'));
    expect(_row('archived'), findsOneWidget);
  });

  testWidgets('search keeps focus with a compact keyboard viewport',
      (tester) async {
    await _open(tester, model, size: const Size(640, 360));
    final search = find.byType(TextField);
    await tester.enterText(search, 'Car');
    tester.view.viewInsets = const FakeViewPadding(bottom: 180);
    await tester.pumpAndSettle();
    final editor = tester.widget<EditableText>(find.byType(EditableText));
    expect(editor.focusNode.hasFocus, isTrue);
    expect(editor.controller.text, 'Car');
    expect(tester.takeException(), isNull);
  });

  testWidgets('long pressing a title opens its actions without selecting it',
      (tester) async {
    await _open(tester, model);
    await tester.longPress(_row('b'));
    await tester.pumpAndSettle();
    expect(find.text('Rename'), findsOneWidget);
    expect(model.selections, isEmpty);
  });

  for (final locale in S.delegate.supportedLocales) {
    testWidgets('compact drawer at 2x supports filtering in $locale',
        (tester) async {
      model.chats.first.title =
          'Long composite laminate characterisation study';
      model.composerTextController.text = 'PRIVATE material properties';
      await _open(tester, model,
          size: const Size(320, 640), locale: locale, scale: 2);
      final strings = S.of(tester.element(find.byType(ChatList)));
      expect(
          tester.widget<TextField>(find.byType(TextField)).decoration!.hintText,
          strings.Chat_search_chats);
      expect(find.byTooltip(strings.Chat_new_chat), findsOneWidget);
      await _tap(tester, _drafts);
      expect(_row('a'), findsOneWidget);
      expect(_row('b'), findsNothing);
      await _tap(tester, _archived);
      expect(_row('archived'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
