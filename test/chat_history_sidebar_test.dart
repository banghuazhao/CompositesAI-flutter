import 'dart:async';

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
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/chat/views/chat_list.dart';
import 'package:swiftcomp/util/app_theme.dart';

class _Chats extends Fake implements ChatUseCase {
  final pages = <int?>[];
  final toggles = <String>[];
  final failures = <String>{};
  final pins = <String>[];
  final moves = <(String, String?)>[];
  final pinned = <Chat>[];
  List<Chat> recent = [];
  List<ChatFolder> folders = [];

  @override
  Future<Chat> togglePin(Chat chat) async {
    pins.add(chat.id);
    if (pinned.remove(chat)) {
      recent.add(chat);
    } else {
      recent.remove(chat);
      pinned.add(chat);
    }
    return chat;
  }

  @override
  Future<Chat> updateChatFolder(Chat chat, String? folderId) async {
    moves.add((chat.id, folderId));
    if (failures.contains(chat.id)) throw StateError('offline');
    pinned.remove(chat);
    recent.remove(chat);
    return Chat(id: chat.id, title: chat.title, folderId: folderId);
  }

  @override
  Future<Chat> archiveChat(Chat chat) async {
    toggles.add(chat.id);
    if (failures.contains(chat.id)) throw StateError('offline');
    return chat;
  }

  late var nextPage = Completer<List<Chat>>();

  @override
  Future<List<Chat>> fetchChats({int? page}) {
    pages.add(page);
    return page == 1 ? Future.value(List.of(recent)) : nextPage.future;
  }

  @override
  Future<List<Chat>> fetchPinnedChats() async => List.of(pinned);

  @override
  Future<List<ChatFolder>> fetchFolders() async => folders;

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
  _Model(_Chats source)
      : super(
          chatUseCase: source,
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
  late _Chats source;
  late _Model model;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    source = _Chats();
    model = _Model(source);
  });
  tearDown(() => model.dispose());

  testWidgets('title search extends only on demand and uses the latest query',
      (tester) async {
    model.allChatsLoaded = false;
    await _open(tester, model);
    final search = find.byType(TextField);
    final older = find.text('Search older chats');
    expect(older, findsNothing);
    await tester.enterText(search, 'Resin');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('No matches in loaded chats.'), findsOneWidget);
    expect(older, findsOneWidget);
    await model.loadMoreChats();
    expect(source.pages, isEmpty);

    await tester.tap(older);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(older);
    await tester.enterText(search, 'CARBON');
    await tester.pump(const Duration(milliseconds: 400));
    expect(source.pages, [2]);
    source.nextPage.complete([
      model.chats.first,
      Chat(id: 'c', title: 'Carbon testing'),
      ...List.generate(ChatViewModel.chatListPageSize - 2,
          (i) => Chat(id: 'r-$i', title: 'Resin study $i')),
    ]);
    await tester.pumpAndSettle();
    expect(_row('a'), findsOneWidget);
    expect(_row('c'), findsOneWidget);
    expect(_row('r-0'), findsNothing);
    expect(model.chats.where((c) => c.id == 'a'), hasLength(1));
    expect(source.pages, [2]);

    source.nextPage = Completer<List<Chat>>();
    await tester.tap(older);
    source.nextPage.complete([Chat(id: 'd', title: 'Carbon fibers')]);
    await tester.pumpAndSettle();
    expect(source.pages, [2, 3]);
    expect(_row('d'), findsOneWidget);
    expect(older, findsNothing);
    expect(model.allChatsLoaded, isTrue);
  });

  testWidgets(
      'failed searches retry the same page and report exhausted history',
      (tester) async {
    model.allChatsLoaded = false;
    await _open(tester, model);
    await tester.enterText(find.byType(TextField), 'Resin');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Search older chats'));
    source.nextPage.completeError(Exception('offline'));
    await tester.pumpAndSettle();
    expect(model.allChatsLoaded, isFalse);
    expect(find.text('Search older chats'), findsOneWidget);
    source.nextPage = Completer<List<Chat>>()..complete([]);
    await model.retryError(model.activeError!.id);
    await tester.pumpAndSettle();
    expect(source.pages, [2, 2]);
    expect(find.text('No matching chats'), findsOneWidget);
    expect(find.text('Search older chats'), findsNothing);
  });

  test('a late search page cannot append after refreshing history', () async {
    model.allChatsLoaded = false;
    await model.searchChatHistory('Resin');
    final pending = model.searchOlderChats();
    await model.refreshChatHistory();
    source.nextPage.complete([Chat(id: 'stale', title: 'Resin')]);
    await pending;
    expect(source.pages, [2, 1]);
    expect(model.chats, isEmpty);
    expect(model.filteredChats, isEmpty);
    expect(model.isLoadingMoreChats, isFalse);
  });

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
    model.allChatsLoaded = false;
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
    expect(find.text('Search older chats'), findsNothing);
    await _tap(tester, find.byTooltip('Clear search'));
    expect(_row('other'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('chat-history-folder-back')));
    expect(_row('preview'), findsOneWidget);
    expect(model.selectedChatFolder, isNull);
  });

  testWidgets(
      'archive search stays scoped and stale searches cannot cross tabs',
      (tester) async {
    model.allChatsLoaded = false;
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
    expect(find.text('Search older chats'), findsNothing);
    await _tap(tester, find.byTooltip('Clear search'));
    expect(_row('archived'), findsOneWidget);
  });

  final manage = find.byKey(const Key('chat-history-manage'));
  final apply = find.byKey(const Key('chat-history-apply'));
  final selectAll = find.byKey(const Key('chat-history-select-all'));
  final confirm = find.byKey(const Key('chat-history-confirm'));
  final done = find.byKey(const Key('chat-history-exit-selection'));
  final search = find.byKey(const Key('chat-history-search'));

  Finder key(String name) => find.byKey(Key(name));

  testWidgets('stars update favorites without selecting or switching chats',
      (tester) async {
    await _open(tester, model);
    await _tap(tester, key('chat-favorite-b'));
    await _tap(tester, key('chat-history-favorites'));
    expect(_row('a'), findsNothing);
    expect(_row('b'), findsOneWidget);
    expect(model.chatCollections.isFavorite('b'), isTrue);
    await _tap(tester, key('chat-favorite-b'));
    expect(_row('b'), findsNothing);
    expect(model.chatCollections.isFavorite('b'), isFalse);
    expect(model.selections, isEmpty);
    expect(model.selectedChat!.id, 'a');
    await _tap(tester, key('chat-history-clear-filters'));
    expect(_row('b'), findsOneWidget);
  });

  testWidgets('favorites, pins, tags and folder search intersect by chat ID',
      (tester) async {
    final a = model.chats.first;
    model.pinnedChats = [a];
    model.chatFolders = [
      ChatFolder(id: 'f', name: 'Lab', chats: [a])
    ];
    await model.chatCollections.setFavorites(['a', 'b'], true);
    await model.chatCollections.setLabel(['a', 'b'], 'Review', true);
    await _open(tester, model);
    await _tap(tester, key('chat-history-favorites'));
    await _tap(tester, key('chat-history-labels'));
    await _tap(tester, key('chat-label-filter-Review'));
    expect(_row('b'), findsOneWidget);
    await _tap(tester, key('chat-history-pinned-only'));
    expect(_row('a'), findsOneWidget);
    expect(_row('b'), findsNothing);
    await tester.enterText(key('chat-history-search'), 'review LAB carbon');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(model.filteredChats, [a]);
    await model.chatCollections.setLabel(['a'], 'Review', false);
    await tester.pumpAndSettle();
    expect(_row('a'), findsNothing);
    expect(model.filteredChats, isEmpty);
    await _tap(tester, key('chat-history-clear-filters'));
    await _tap(tester, key('chat-history-labels'));
    await _tap(tester, key('chat-label-scope-unfiled'));
    expect(_row('a'), findsNothing);
    expect(_row('b'), findsOneWidget);
    expect(model.selections, isEmpty);
  });

  testWidgets('a category filter follows renaming and resets on deletion',
      (tester) async {
    await model.chatCollections.setLabel(['a'], 'First', true);
    await _open(tester, model);
    await _tap(tester, key('chat-history-labels'));
    await _tap(tester, key('chat-label-filter-First'));
    await _tap(tester, key('chat-history-labels'));
    await _tap(tester, key('chat-label-options-First'));
    await _tap(tester, find.text('Rename'));
    await tester.enterText(key('chat-label-name'), 'Priority');
    await _tap(tester, key('chat-label-save'));
    await _tap(tester, find.byType(CloseButton).last);
    expect(_row('a'), findsOneWidget);
    expect(_row('b'), findsNothing);
    await _tap(tester, key('chat-history-labels'));
    await _tap(tester, key('chat-label-options-Priority'));
    await _tap(tester, find.text('Delete'));
    await _tap(tester, key('chat-label-save'));
    await _tap(tester, find.byType(CloseButton).last);
    expect(_row('a'), findsOneWidget);
    expect(_row('b'), findsOneWidget);
    expect(model.chatCollections.labels, isEmpty);
  });

  testWidgets('reopening history keeps filters only within the current session',
      (tester) async {
    await model.chatCollections.setFavorites(['a', 'b'], true);
    await model.chatCollections.setLabel(['b'], 'Priority', true);
    final scaffold = await _open(tester, model);
    await _tap(tester, key('chat-history-favorites'));
    await _tap(tester, key('chat-history-labels'));
    await _tap(tester, key('chat-label-filter-Priority'));
    await _tap(tester, _row('b'));
    expect(model.selections, ['b']);
    scaffold.openDrawer();
    await tester.pumpAndSettle();
    expect(_row('a'), findsNothing);
    expect(_row('b'), findsOneWidget);
    scaffold.closeDrawer();
    await tester.pumpAndSettle();
    model.user = User(id: 'another', email: 'other@example.test');
    scaffold.openDrawer();
    await tester.pumpAndSettle();
    expect(_row('a'), findsOneWidget);
    expect(_row('b'), findsOneWidget);
    expect(model.chatCollections.labels, isEmpty);
    expect(model.chatCollections.favoriteCount, 0);
  });

  testWidgets('mixed selection only adds missing stars and pins once',
      (tester) async {
    final a = model.chats.first;
    model.pinnedChats = [a];
    source.pinned.add(a);
    source.recent = [model.chats.last];
    await model.chatCollections.setFavorites(['a'], true);
    await _open(tester, model);
    await _tap(tester, manage);
    await _tap(tester, selectAll);
    await _tap(tester, key('chat-history-batch-favorite'));
    expect(model.chatCollections.favoriteCount, 2);
    await _tap(tester, selectAll);
    await _tap(tester, key('chat-history-batch-pin'));
    expect(source.pins, ['b']);
    expect(model.pinnedChats.map((c) => c.id), ['a', 'b']);
    await _tap(tester, selectAll);
    await _tap(tester, key('chat-history-batch-pin'));
    expect(source.pins.skip(1), unorderedEquals(['a', 'b']));
    expect(model.pinnedChats, isEmpty);
    expect(model.selections, isEmpty);
  });

  testWidgets('only failed chats stay selected after a partial batch move',
      (tester) async {
    source.failures.add('b');
    model.chatFolders =
        source.folders = [const ChatFolder(id: 'f', name: 'Lab')];
    await _open(tester, model);
    await _tap(tester, manage);
    await _tap(tester, selectAll);
    await _tap(tester, key('chat-history-batch-move'));
    await _tap(tester, key('chat-folder-destination-f'));
    final strings = S.of(tester.element(find.byType(ChatList)));
    expect(find.text(strings.Chat_history_selected(1)), findsOneWidget);
    expect(find.text(strings.Chat_history_incomplete(1)), findsOneWidget);
    source.failures.clear();
    await _tap(tester, key('chat-history-batch-move'));
    await _tap(tester, key('chat-folder-destination-f'));
    expect(source.moves, [('a', 'f'), ('b', 'f'), ('b', 'f')]);
    expect(model.chatFolderMembership, {'a': 'f', 'b': 'f'});
  });

  testWidgets('batch labeling and confirmed move preserve stars and labels',
      (tester) async {
    model.pinnedChats = [model.chats.first];
    model.chatFolders =
        source.folders = [const ChatFolder(id: 'f', name: 'Lab')];
    await model.chatCollections.setFavorites(['a', 'b'], true);
    await _open(tester, model);
    await _tap(tester, key('chat-history-favorites'));
    await _tap(tester, manage);
    await _tap(tester, selectAll);
    await _tap(tester, key('chat-history-batch-labels'));
    await _tap(tester, key('chat-label-create'));
    await tester.enterText(key('chat-label-name'), 'New group');
    await _tap(tester, key('chat-label-save'));
    await _tap(tester, key('chat-labels-done'));
    await _tap(tester, key('chat-history-batch-move'));
    await _tap(tester, key('chat-folder-destination-f'));
    expect(source.moves, isEmpty);
    await _tap(tester, key('chat-folder-confirm'));
    expect(source.moves, unorderedEquals([('a', 'f'), ('b', 'f')]));
    expect(model.pinnedChats, isEmpty);
    expect(model.chatCollections.favoriteCount, 2);
    for (final id in ['a', 'b']) {
      expect(model.chatCollections.labelsFor(id), ['New group']);
    }
    await _tap(tester, done);
    await _tap(tester, key('chat-history-folders'));
    expect(
        find.descendant(
            of: key('chat-folder-count-f'), matching: find.text('2')),
        findsOneWidget);
    await _tap(tester, key('chat-folder-destination-f'));
    expect(model.selectedChatFolder?.id, 'f');
    expect(_row('project'), findsOneWidget);
  });

  testWidgets('combines title and folder terms, ranks phrases and deduplicates',
      (tester) async {
    final pinned = model.chats.first;
    final exact = Chat(id: 'exact', title: 'Lab carbon');
    final phrase = Chat(id: 'phrase', title: 'A lab carbon study');
    final terms = Chat(id: 'terms', title: 'Carbon in the lab');
    final nested = Chat(id: 'nested', title: 'Carbon [0/90]', folderId: 'f');
    model.chats.addAll([terms, phrase, exact, nested]);
    model.pinnedChats = [pinned];
    model.chatFolders = [
      ChatFolder(id: 'f', name: 'Lab materials', chats: [pinned])
    ];
    await _open(tester, model, size: const Size(390, 1000));
    await tester.enterText(search, 'LAB  carbon');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(model.filteredChats.toSet(), {exact, phrase, terms, pinned, nested});
    expect(_row('a'), findsOneWidget);
    expect(find.text('Lab materials'), findsNWidgets(2));
    await tester.enterText(search, 'lab carbon');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(model.filteredChats, [exact, phrase, terms, pinned, nested]);
    await tester.enterText(search, '[0/90] lab');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(model.filteredChats, [nested]);
    expect(source.pages, isEmpty);
  });

  testWidgets(
      'selection applies the latest query before select all and preserves it',
      (tester) async {
    model.chats.add(Chat(id: 'c', title: 'Notes on carbon'));
    model.composerTextController.text = 'Unsaved follow-up';
    await _open(tester, model);
    await tester.enterText(search, 'carbon');
    await tester.tap(manage);
    await tester.pumpAndSettle();
    expect(_row('b'), findsNothing);
    expect(_row('c'), findsOneWidget);
    await _tap(tester, selectAll);
    await _tap(tester, apply);
    await _tap(tester, find.text('Cancel'));
    expect(source.toggles, isEmpty);
    await _tap(tester, _row('a'));
    expect(model.selections, isEmpty);
    await _tap(tester, apply);
    await _tap(tester, confirm);
    expect(source.toggles, ['c']);
    expect(model.selectedChat?.id, 'a');
    expect(model.composerTextController.text, 'Unsaved follow-up');
    expect(find.text('Archived 1'), findsOneWidget);
    await _tap(tester, done);
    expect(tester.widget<TextField>(search).controller!.text, 'carbon');
    expect(_row('a'), findsOneWidget);
    expect(_row('c'), findsNothing);
    expect(_row('b'), findsNothing);
  });

  testWidgets('partial failure leaves only failed IDs selected for retry',
      (tester) async {
    source.failures.add('b');
    await _open(tester, model);
    await _tap(tester, manage);
    await _tap(tester, selectAll);
    await _tap(tester, apply);
    await _tap(tester, confirm);
    expect(source.toggles, ['a', 'b']);
    expect(find.text('1 selected'), findsOneWidget);
    expect(_row('a'), findsNothing);
    source.failures.clear();
    await _tap(tester, apply);
    await _tap(tester, confirm);
    expect(source.toggles, ['a', 'b', 'b']);
    expect(_row('b'), findsNothing);
    await _tap(tester, done);
    expect(model.chats, isEmpty);
  });

  testWidgets('draft search follows presence without indexing any draft text',
      (tester) async {
    model.composerTextController.text = 'PRIVATE draft';
    model.chatFolders = [
      ChatFolder(id: 'lab', name: 'Project', chats: [model.chats.first])
    ];
    await _open(tester, model);
    await _tap(tester, _drafts);
    await tester.enterText(search, 'private');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(_row('a'), findsNothing);
    await tester.enterText(search, 'carbon project');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(_row('a'), findsOneWidget);
    model.composerTextController.clear();
    await tester.pumpAndSettle();
    expect(_row('a'), findsNothing);
  });

  testWidgets(
      'management covers collapsed folders and cancels stale confirmations',
      (tester) async {
    final nested = Chat(id: 'hidden', title: 'Folder study');
    model.chatFolders = [
      ChatFolder(id: 'f', name: 'Lab', chats: [nested])
    ];
    await _open(tester, model);
    expect(_row('hidden'), findsNothing);
    await _tap(tester, manage);
    await _tap(tester, _row('hidden'));
    await _tap(tester, apply);
    final staleConfirm = tester.widget<FilledButton>(confirm).onPressed!;
    await model.clearChatStateOnLogout();
    await tester.pumpAndSettle();
    expect(confirm, findsNothing);
    staleConfirm();
    await tester.pumpAndSettle();
    expect(source.toggles, isEmpty);
  });

  for (final locale in S.delegate.supportedLocales) {
    testWidgets('archive multi-select restores at 320px and 2x in $locale',
        (tester) async {
      await _open(tester, model,
          size: const Size(320, 680), locale: locale, scale: 2);
      await _tap(tester, _archived);
      await _tap(tester, manage);
      await _tap(tester, selectAll);
      await _tap(tester, apply);
      await _tap(tester, confirm);
      expect(source.toggles, ['archived']);
      expect(model.filteredChats, isEmpty);
      await _tap(tester, done);
      expect(model.showingArchivedChats, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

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
      model.allChatsLoaded = false;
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
      await tester.enterText(find.byType(TextField), 'Resin');
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(strings.Chat_history_no_loaded_matches), findsOneWidget);
      expect(find.text(strings.Chat_search_older_chats), findsOneWidget);
      await _tap(tester, _drafts);
      expect(_row('a'), findsOneWidget);
      expect(_row('b'), findsNothing);
      await tester.enterText(find.byType(TextField), 'Resin');
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(strings.Chat_search_older_chats), findsNothing);
      await _tap(tester, _archived);
      expect(_row('archived'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
