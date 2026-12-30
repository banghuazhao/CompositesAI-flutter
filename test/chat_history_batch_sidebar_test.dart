import 'dart:async';

import 'package:domain/auth/entities/user.dart';
import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_folder.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/chat/views/chat_list.dart';
import 'package:swiftcomp/util/app_theme.dart';

/// The archive endpoint toggles. An unintended repeat would undo the first write.
class _History extends Fake implements ChatUseCase {
  final rows = {
    'a': Chat(id: 'a', title: 'Carbon laminate'),
    'b': Chat(id: 'b', title: 'Carbon samples', folderId: 'lab'),
    'c': Chat(id: 'c', title: 'Glass laminate'),
    'd': Chat(id: 'd', title: 'Past project'),
    'e': Chat(id: 'e', title: 'Older project'),
  };
  final archived = {'d', 'e'};
  final toggles = <String>[];
  final deletes = <String>[];
  final failures = <String>{};
  int archiveReads = 0;
  Completer<void>? pending;

  Iterable<Chat> get live =>
      rows.values.where((chat) => !archived.contains(chat.id));

  @override
  Future<List<Chat>> fetchChats({int? page}) async => live.toList();

  @override
  Future<List<Chat>> fetchPinnedChats() async =>
      live.where((chat) => chat.id == 'b').toList();

  @override
  Future<List<ChatFolder>> fetchFolders() async => [
        ChatFolder(
            id: 'lab',
            name: 'Laboratory',
            chats: live.where((chat) => chat.folderId == 'lab').toList())
      ];

  @override
  Future<List<Chat>> fetchArchivedChats() async {
    archiveReads++;
    return [for (final id in archived) rows[id]!];
  }

  Future<void> _write(String id) async {
    final wait = pending;
    pending = null;
    if (wait != null) await wait.future;
    if (failures.contains(id)) throw StateError('offline');
  }

  @override
  Future<Chat> archiveChat(Chat chat) async {
    toggles.add(chat.id);
    await _write(chat.id);
    if (!archived.add(chat.id)) archived.remove(chat.id);
    return rows[chat.id]!;
  }

  @override
  Future<void> deleteChat(Chat chat) async {
    deletes.add(chat.id);
    await _write(chat.id);
    rows.remove(chat.id);
    archived.remove(chat.id);
  }
}

Finder _key(String name) => find.byKey(Key('chat-history-$name'));

Future<void> _tap(WidgetTester tester, String name) async {
  final target = _key(name);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _selectAll(WidgetTester tester, {String? query}) async {
  if (query != null) {
    await tester.enterText(_key('search'), query);
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
  }
  await _tap(tester, 'manage');
  await _tap(tester, 'select-all');
}

void main() {
  late _History history;
  late ChatViewModel model;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    history = _History();
    model = ChatViewModel(
      chatUseCase: history,
      authUseCase: MockAuthUseCase(),
      userUserCase: MockUserUseCase(),
    )
      ..isLoggedIn = true
      ..user = User(id: 'one', email: 'one@example.test')
      ..allChatsLoaded = true
      ..chats = await history.fetchChats()
      ..pinnedChats = await history.fetchPinnedChats()
      ..chatFolders = await history.fetchFolders()
      ..selectedChat = history.rows['c'];
  });
  tearDown(() => model.dispose());

  Future<S> open(WidgetTester tester, {bool compact = false}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize =
        compact ? const Size(320, 680) : const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<ChatViewModel>.value(
      value: model,
      child: MaterialApp(
        theme: compact ? AppTheme.dark() : AppTheme.light(),
        locale: compact ? const Locale('zh') : const Locale('en'),
        supportedLocales: S.delegate.supportedLocales,
        localizationsDelegates: const [
          S.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(compact ? 2 : 1)),
          child: child!,
        ),
        home: const Scaffold(drawer: ChatList(), body: SizedBox.expand()),
      ),
    ));
    await tester.pumpAndSettle();
    tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
    await tester.pumpAndSettle();
    return S.of(tester.element(find.byType(ChatList)));
  }

  testWidgets('cancel keeps selection and delete affects only listed matches',
      (tester) async {
    model.composerTextController.text = 'Unrelated draft';
    final s = await open(tester);
    await _selectAll(tester, query: 'carbon');
    expect(_key('row-c'), findsNothing);
    await _tap(tester, 'batch-delete');
    expect(history.deletes, isEmpty);
    await tester.tap(find.text(s.Chat_cancel));
    await tester.pumpAndSettle();
    expect(history.deletes, isEmpty);
    expect(find.text(s.Chat_history_selected(2)), findsOneWidget);

    await _tap(tester, 'batch-delete');
    await _tap(tester, 'confirm');
    expect(history.deletes, unorderedEquals(['a', 'b']));
    expect(history.toggles, isEmpty);
    expect(model.pinnedChats, isEmpty);
    expect(model.chatFolders.single.chats, isEmpty);
    expect(model.selectedChat?.id, 'c');
    expect(model.composerTextController.text, 'Unrelated draft');
    expect(_key('undo'), findsNothing);
    await _tap(tester, 'exit-selection');
    expect(tester.widget<TextField>(_key('search')).controller!.text, 'carbon');
    expect(_key('row-a'), findsNothing);
    expect(_key('row-b'), findsNothing);
  });

  testWidgets(
      'failed deletes keep only affected drafts and retry needs confirmation',
      (tester) async {
    history.failures.add('b');
    for (final id in ['a', 'b']) {
      model.selectedChat = history.rows[id];
      model.composerTextController.text = 'Private note $id';
    }
    await model.chatCollections.setFavorites(['a', 'b'], true);
    final s = await open(tester);
    await _selectAll(tester, query: 'carbon');
    await _tap(tester, 'batch-delete');
    expect(find.textContaining('Private note'), findsNothing);
    await _tap(tester, 'confirm');
    expect(history.deletes, unorderedEquals(['a', 'b']));
    expect(find.text(s.Chat_history_selected(1)), findsOneWidget);
    expect(_key('row-a'), findsNothing);
    expect(_key('row-b'), findsOneWidget);
    expect(model.hasDraft('a'), isFalse);
    expect(model.hasDraft('b'), isTrue);
    expect(model.chatCollections.isFavorite('a'), isFalse);
    expect(model.chatCollections.isFavorite('b'), isTrue);

    history.failures.clear();
    await _tap(tester, 'retry');
    expect(history.deletes, hasLength(2));
    await _tap(tester, 'confirm');
    expect(history.deletes.skip(2), ['b']);
    expect(model.selectedChat, isNull);
    expect(model.hasDraft('b'), isFalse);
    expect(model.chatCollections.isFavorite('b'), isFalse);
  });

  testWidgets('archive instead leaves drafts intact and undo checks the server',
      (tester) async {
    model.selectedChat = history.rows['a'];
    model.composerTextController.text = 'Retain after restore';
    await open(tester);
    await _selectAll(tester, query: 'carbon');
    await _tap(tester, 'batch-delete');
    await _tap(tester, 'archive-instead');
    expect(history.deletes, isEmpty);
    expect(history.archived, containsAll(['a', 'b']));
    expect(model.hasDraft('a'), isTrue);
    // A different client already restored one member of the batch.
    history.archived.remove('b');
    final reads = history.archiveReads;
    await _tap(tester, 'undo');
    expect(history.archiveReads, greaterThan(reads));
    expect(history.toggles.skip(2), ['a']);
    expect(history.archived, {'d', 'e'});
    expect(model.hasDraft('a'), isTrue);
    expect(model.chatSearchQuery, 'carbon');
    expect(model.filteredChats.map((c) => c.id), unorderedEquals(['a', 'b']));
  });

  testWidgets('stop finishes the in-flight archive without starting later rows',
      (tester) async {
    final s = await open(tester);
    await _selectAll(tester);
    await _tap(tester, 'apply');
    final pending = history.pending = Completer<void>();
    await tester.tap(_key('confirm'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(history.toggles, hasLength(1));
    await tester.tap(_key('stop'));
    await tester.pump();
    pending.complete();
    await tester.pumpAndSettle();
    expect(history.toggles, hasLength(1));
    expect(find.text(s.Chat_history_selected(2)), findsOneWidget);
    await _tap(tester, 'apply');
    await _tap(tester, 'confirm');
    expect(history.toggles, unorderedEquals(['a', 'b', 'c']));
  });

  testWidgets('a single archive remains reversible after reopening history',
      (tester) async {
    final s = await open(tester);
    await tester.longPress(_key('row-a'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.Chat_archive));
    await tester.pumpAndSettle();
    expect(history.toggles, ['a']);
    expect(_key('row-a'), findsNothing);
    final scaffold = tester.state<ScaffoldState>(find.byType(Scaffold));
    scaffold.closeDrawer();
    await tester.pumpAndSettle();
    scaffold.openDrawer();
    await tester.pumpAndSettle();
    await _tap(tester, 'undo');
    expect(history.toggles, ['a', 'a']);
    expect(_key('row-a'), findsOneWidget);
    expect(_key('undo'), findsNothing);
    expect(history.deletes, isEmpty);
  });

  testWidgets('quick restore keeps the open chat and archive search intact',
      (tester) async {
    model.composerTextController.text = 'Active chat draft';
    await open(tester);
    await _tap(tester, 'archived');
    await tester.enterText(_key('search'), 'project');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    await _tap(tester, 'restore-d');
    expect(history.toggles, ['d']);
    expect(_key('row-d'), findsNothing);
    expect(_key('row-e'), findsOneWidget);
    expect(model.showingArchivedChats, isTrue);
    expect(
        tester.widget<TextField>(_key('search')).controller!.text, 'project');
    expect(model.selectedChat?.id, 'c');
    expect(model.composerTextController.text, 'Active chat draft');
  });

  testWidgets(
      'archived items can be restored or permanently deleted at 320px and 2x',
      (tester) async {
    await open(tester, compact: true);
    await _tap(tester, 'archived');
    await _selectAll(tester, query: 'Past');
    await _tap(tester, 'apply');
    await _tap(tester, 'confirm');
    expect(history.toggles, ['d']);
    expect(history.archived, {'e'});
    expect(model.historyIndex.byId.containsKey('d'), isTrue);

    await _tap(tester, 'exit-selection');
    await tester.enterText(_key('search'), '');
    await tester.pumpAndSettle();
    await _selectAll(tester);
    await _tap(tester, 'batch-delete');
    expect(_key('archive-instead'), findsNothing);
    await _tap(tester, 'confirm');
    expect(history.deletes, ['e']);
    expect(history.archived, isEmpty);
    expect(model.filteredChats, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('inverse selection and review stay within the current search',
      (tester) async {
    final s = await open(tester);
    await _selectAll(tester, query: 'carbon');
    await _tap(tester, 'row-a');
    await _tap(tester, 'selection-menu');
    await _tap(tester, 'invert');
    await _tap(tester, 'selected-only');
    expect(_key('row-a'), findsOneWidget);
    expect(_key('row-b'), findsNothing);
    expect(_key('row-c'), findsNothing);
    await _tap(tester, 'selection-menu');
    await _tap(tester, 'clear-selection');
    expect(find.text(s.Chat_history_selected(0)), findsOneWidget);
    expect(history.deletes, isEmpty);
    expect(history.toggles, isEmpty);
  });

  testWidgets(
      'desktop selection shortcuts respect review mode and search scope',
      (tester) async {
    final s = await open(tester);
    await _tap(tester, 'manage');
    await _tap(tester, 'row-b');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await _tap(tester, 'row-c');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(find.text(s.Chat_history_selected(3)), findsOneWidget);
    await _tap(tester, 'row-a');
    await _tap(tester, 'selected-only');
    expect(_key('select-all'), findsNothing);
    expect(_key('row-a'), findsNothing);
    Future<void> all(LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(key);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(key);
      await tester.pumpAndSettle();
    }

    await all(LogicalKeyboardKey.metaLeft);
    expect(find.text(s.Chat_history_selected(2)), findsOneWidget);
    await _tap(tester, 'selected-only');
    await all(LogicalKeyboardKey.metaLeft);
    expect(find.text(s.Chat_history_selected(3)), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_key('selection'), findsNothing);
    await tester.enterText(_key('search'), 'carbon');
    await _tap(tester, 'manage');
    await all(LogicalKeyboardKey.controlLeft);
    expect(find.text(s.Chat_history_selected(2)), findsOneWidget);
    expect(history.deletes, isEmpty);
    expect(history.toggles, isEmpty);
  });

  testWidgets(
      'the row menu starts a selection and archived tags can be searched',
      (tester) async {
    await model.chatCollections.setLabel(['e'], 'Review', true);
    final s = await open(tester);
    await tester.longPress(_key('row-a'));
    await tester.pumpAndSettle();
    await _tap(tester, 'select-a');
    expect(find.text(s.Chat_history_selected(1)), findsOneWidget);
    await _tap(tester, 'exit-selection');
    await _tap(tester, 'archived');
    await tester.enterText(_key('search'), 'review');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(_key('row-d'), findsNothing);
    expect(_key('row-e'), findsOneWidget);
    await _tap(tester, 'restore-e');
    expect(history.toggles, ['e']);
    expect(model.chatCollections.labelsFor('e'), ['Review']);
  });

  testWidgets('exclusions protect favorites, pinned chats and unsent drafts',
      (tester) async {
    final disposable = Chat(id: 'f', title: 'Spare notes');
    history.rows['f'] = disposable;
    model.chats.add(disposable);
    model.composerTextController.text = 'Keep this draft';
    await model.chatCollections.setFavorites(['a'], true);
    await open(tester);
    await _selectAll(tester);
    await _tap(tester, 'selection-menu');
    await _tap(tester, 'exclude-saved');
    await _tap(tester, 'selection-menu');
    await _tap(tester, 'exclude-drafts');
    await _tap(tester, 'batch-delete');
    await _tap(tester, 'confirm');
    expect(history.deletes, ['f']);
    expect(model.chatCollections.isFavorite('a'), isTrue);
    expect(model.pinnedChats.single.id, 'b');
    expect(model.hasDraft('c'), isTrue);
  });

  testWidgets('a pending deletion cannot cross a login with reused chat IDs',
      (tester) async {
    await open(tester);
    await _selectAll(tester);
    await _tap(tester, 'batch-delete');
    final pending = history.pending = Completer<void>();
    await tester.tap(_key('confirm'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final id = history.deletes.single;
    await model.clearChatStateOnLogout();
    final next = Chat(id: id, title: 'Other account');
    model
      ..isLoggedIn = true
      ..user = User(id: 'two', email: 'two@example.test')
      ..chats = [next]
      ..selectedChat = next;
    pending.complete();
    await tester.pumpAndSettle();
    expect(history.deletes, [id]);
    expect(model.chats, [next]);
    expect(model.selectedChat, same(next));
    expect(_key('retry'), findsNothing);
  });
}
