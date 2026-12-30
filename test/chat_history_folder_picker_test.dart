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
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/chat/views/chat_history_folder_picker.dart';
import 'package:swiftcomp/util/app_theme.dart';

class _History extends Fake implements ChatUseCase {
  final moves = <(String, String?)>[];
  final created = <String>[];
  Completer<ChatFolder>? pending;
  String? failId;

  @override
  Future<ChatFolder> createFolder(String name) async {
    created.add(name);
    if (pending != null) return pending!.future;
    return ChatFolder(id: 'created', name: name);
  }

  @override
  Future<Chat> updateChatFolder(Chat chat, String? folderId) async {
    moves.add((chat.id, folderId));
    if (chat.id == failId) throw StateError('Could not move this chat');
    return Chat(id: chat.id, title: chat.title, folderId: folderId);
  }

  @override
  Future<List<ChatFolder>> fetchFolders() async => [];
}

Finder _action(String id) => find.byKey(ValueKey('chat-folder-$id'));

void main() {
  late _History history;
  late ChatViewModel model;
  late Chat chat;
  Set<String>? moved;
  ChatFolder? picked;

  setUp(() {
    history = _History();
    moved = null;
    picked = null;
    chat = Chat(id: 'c', title: 'Sample layup', folderId: 'a');
    model = ChatViewModel(
      chatUseCase: history,
      authUseCase: MockAuthUseCase(),
      userUserCase: MockUserUseCase(),
    )
      ..user = User(id: 'owner', email: 'owner@example.test')
      ..isLoggedIn = true
      ..chats = [chat]
      ..chatFolders = [
        const ChatFolder(id: 'a', name: 'Tests'),
        const ChatFolder(id: 'b', name: 'Resin [A]', parentId: 'a'),
      ];
  });
  tearDown(() => model.dispose());

  Future<S> open(WidgetTester tester,
      {Locale? compact, List<Chat>? batch, bool directory = false}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize =
        compact == null ? const Size(390, 844) : const Size(320, 640);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: compact == null ? AppTheme.light() : AppTheme.dark(),
      locale: compact ?? const Locale('en'),
      localizationsDelegates: const [
        S.delegate,
        ...GlobalMaterialLocalizations.delegates
      ],
      supportedLocales: S.delegate.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(compact == null ? 1 : 2)),
        child: child!,
      ),
      home: Scaffold(
          body: Builder(
              builder: (context) => TextButton(
                    onPressed: () async {
                      if (directory) {
                        picked = await showChatFolderDirectory(context, model);
                      } else if (batch != null) {
                        moved = await showChatHistoryBatchFolderPicker(
                            context, model, batch);
                      } else {
                        await showChatHistoryFolderPicker(context, model, chat);
                      }
                    },
                    child: const Text('Open'),
                  ))),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    return S.of(tester.element(find.byType(BottomSheet)));
  }

  testWidgets('current folder is inert and a nested folder shows its parent',
      (tester) async {
    await open(tester);
    final selected = _action('destination-a');
    expect(tester.widget<ListTile>(selected).selected, isTrue);
    expect(tester.widget<ListTile>(selected).onTap, isNull);
    await tester.enterText(_action('search'), '  [a]  tests RESIN ');
    await tester.pumpAndSettle();
    expect(selected, findsNothing);
    expect(find.text('Tests'), findsOneWidget);
    expect(history.moves, isEmpty);
    await tester.tap(_action('destination-b'));
    await tester.pumpAndSettle();
    expect(history.moves, [('c', 'b')]);
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('partial chat summaries infer membership and allow removal',
      (tester) async {
    chat.folderId = null;
    model.chatFolders = [
      ChatFolder(id: 'a', name: 'Tests', chats: [chat])
    ];
    await open(tester);
    expect(tester.widget<ListTile>(_action('destination-a')).selected, isTrue);
    await tester.tap(_action('remove'));
    await tester.pumpAndSettle();
    expect(history.moves, [('c', null)]);
  });

  testWidgets('long lists stay lazy, filtering and clearing return to the top',
      (tester) async {
    model.chatFolders = List.generate(
        500, (index) => ChatFolder(id: '$index', name: 'Study $index'));
    final s = await open(tester);
    expect(_action('destination-499'), findsNothing);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -800));
    await tester.pumpAndSettle();
    expect(_action('search').hitTestable(), findsOneWidget);
    expect(_action('destination-0'), findsNothing);
    await tester.enterText(_action('search'), '499');
    await tester.pumpAndSettle();
    expect(_action('destination-499').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip(s.Chat_clear_search));
    await tester.pumpAndSettle();
    expect(_action('destination-0').hitTestable(), findsOneWidget);
    expect(history.moves, isEmpty);
  });

  testWidgets('a missing folder can be created after explicit confirmation',
      (tester) async {
    final s = await open(tester);
    await tester.enterText(_action('search'), '  New material  ');
    await tester.pumpAndSettle();
    expect(find.text(s.Chat_no_matching_folders), findsOneWidget);
    await tester.tap(_action('create'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(_action('name')).controller!.text,
        'New material');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(s.Chat_no_matching_folders), findsOneWidget);
    expect(history.created, isEmpty);
    await tester.tap(_action('create'));
    await tester.pumpAndSettle();
    await tester.enterText(_action('name'), '   ');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull);
    await tester.enterText(_action('name'), '  Materials  ');
    await tester.pump();
    await tester.tap(find.text(s.Chat_save));
    await tester.pumpAndSettle();
    expect(history.created, ['Materials']);
    expect(history.moves, [('c', 'created')]);
  });

  testWidgets('logout closes the editor and rejects a pending save',
      (tester) async {
    model.chatFolders = [];
    final s = await open(tester);
    expect(find.text(s.Chat_no_folders), findsOneWidget);
    await tester.tap(_action('create'));
    await tester.pumpAndSettle();
    await tester.enterText(_action('name'), 'Confidential');
    await tester.pump();
    final submit =
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed!;
    await model.clearChatStateOnLogout();
    submit();
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(history.created, isEmpty);
    expect(history.moves, isEmpty);
  });

  testWidgets('a changed account rejects a previously visible destination',
      (tester) async {
    await open(tester);
    final move = tester.widget<ListTile>(_action('destination-b')).onTap!;
    model.user = User(id: 'next', email: 'next@example.test');
    move();
    await tester.pumpAndSettle();
    expect(history.moves, isEmpty);
  });

  testWidgets(
      'directory deduplicates pinned, paged, nested and open-folder members',
      (tester) async {
    final repeated = Chat(id: 'c', title: 'Pinned summary');
    final nested = Chat(id: 'nested', title: 'Folder summary');
    final pinned = Chat(id: 'p', title: 'Pinned only', folderId: 'b');
    model.chatFolders = [
      ChatFolder(id: 'a', name: 'Tests', chats: [repeated, nested]),
      model.chatFolders.last,
      const ChatFolder(id: 'empty', name: 'Unused'),
    ];
    model.pinnedChats = [repeated, pinned];
    model.selectedChatFolder = model.chatFolders.first;
    model.filteredChats = [
      nested,
      Chat(id: 'live', title: 'Only in open folder')
    ];
    expect(chatFolderCounts(model), {'a': 3, 'b': 1, 'empty': 0});
    final s = await open(tester, directory: true);
    expect(_action('remove'), findsNothing);
    expect(find.byTooltip(s.Chat_history_folder_count(3)), findsOneWidget);
    expect(tester.getTopLeft(_action('destination-b')).dy,
        lessThan(tester.getTopLeft(_action('destination-a')).dy));
    await tester.enterText(_action('search'), 'tests [a]');
    await tester.pumpAndSettle();
    expect(_action('destination-a'), findsNothing);
    await tester.tap(_action('destination-b'));
    await tester.pumpAndSettle();
    expect(picked?.id, 'b');
    expect(model.selectedChatFolder?.id, 'a');
    expect(history.moves, isEmpty);
  });

  testWidgets('directory creates a folder without assigning a chat',
      (tester) async {
    model.chatFolders = [];
    final s = await open(tester, directory: true);
    expect(find.text(s.Chat_no_folders), findsOneWidget);
    await tester.tap(_action('create'));
    await tester.pumpAndSettle();
    await tester.enterText(_action('name'), ' Project ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(history.created, ['Project']);
    expect(picked?.id, 'created');
    expect(history.moves, isEmpty);
  });

  testWidgets('mixed batches skip existing members and count unique successes',
      (tester) async {
    final other = Chat(id: 'other', title: 'Other');
    final failed = Chat(id: 'failed', title: 'Failed', folderId: 'b');
    model.chats.addAll([other, failed]);
    model.pinnedChats = [chat];
    history.failId = failed.id;
    final s = await open(tester, batch: [chat, other, failed, other]);
    expect(find.text(s.Chat_history_selected(3)), findsOneWidget);
    await tester.tap(_action('destination-a'));
    await tester.pumpAndSettle();
    expect(history.moves, [('other', 'a'), ('failed', 'a')]);
    expect(model.pinnedChats.single.id, 'c');
    expect(moved, {'c', 'other'});
  });

  testWidgets('remove skips unfiled rows, including pinned ones',
      (tester) async {
    final unfiled = Chat(id: 'new', title: 'Unfiled');
    model.pinnedChats = [unfiled];
    await open(tester, batch: [chat, unfiled]);
    await tester.tap(_action('remove'));
    await tester.pumpAndSettle();
    expect(history.moves, [('c', null)]);
    expect(moved, {'c', 'new'});
  });

  testWidgets('one pinned chat can reject a move without creating a folder',
      (tester) async {
    model.pinnedChats = [chat];
    final s = await open(tester);
    await tester.tap(_action('create'));
    await tester.pumpAndSettle();
    await tester.enterText(_action('name'), 'Project');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text(s.Chat_history_move_unpin(1)), findsOneWidget);
    final staleConfirm =
        tester.widget<FilledButton>(_action('confirm')).onPressed!;
    await tester.tap(find.text(s.Chat_cancel));
    staleConfirm();
    await tester.pumpAndSettle();
    expect(
        tester.widget<TextField>(_action('name')).controller!.text, 'Project');
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(history.moves, isEmpty);
    expect(history.created, isEmpty);
  });

  testWidgets('confirmation counts only pins that would be lost',
      (tester) async {
    final staying = Chat(id: 's', title: 'Stays', folderId: 'b');
    model.pinnedChats = [chat, staying];
    final s = await open(tester, batch: [chat, staying]);
    await tester.tap(_action('destination-b'));
    await tester.pumpAndSettle();
    expect(find.text(s.Chat_history_move_unpin(1)), findsOneWidget);
    expect(find.text(s.Chat_history_move_confirm), findsOneWidget);
    expect(history.moves, isEmpty);
    await tester.tap(_action('confirm'));
    await tester.pumpAndSettle();
    expect(history.moves, [('c', 'b')]);
    expect(moved, {'c', 's'});
  });

  testWidgets('a deleted selection does not create an orphan folder',
      (tester) async {
    await open(tester, batch: [chat]);
    await tester.tap(_action('create'));
    await tester.pumpAndSettle();
    await tester.enterText(_action('name'), 'Labs');
    model.chats = [];
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(history.created, isEmpty);
    expect(history.moves, isEmpty);
    expect(moved, isEmpty);
  });

  testWidgets('a new pin during creation cannot be silently removed',
      (tester) async {
    history.pending = Completer<ChatFolder>();
    await open(tester, batch: [chat]);
    await tester.tap(_action('create'));
    await tester.pumpAndSettle();
    await tester.enterText(_action('name'), 'Labs');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(history.created, ['Labs']);
    model.pinnedChats = [chat];
    history.pending!.complete(const ChatFolder(id: 'new', name: 'Labs'));
    await tester.pumpAndSettle();
    expect(history.moves, isEmpty);
    expect(moved, isEmpty);
  });

  testWidgets('logout while confirming a move ignores the old confirmation',
      (tester) async {
    model.pinnedChats = [chat];
    await open(tester, batch: [chat]);
    await tester.tap(_action('remove'));
    await tester.pumpAndSettle();
    final confirm = tester.widget<FilledButton>(_action('confirm')).onPressed!;
    await model.clearChatStateOnLogout();
    confirm();
    await tester.pumpAndSettle();
    expect(history.moves, isEmpty);
    expect(moved, isNull);
    expect(find.byType(BottomSheet), findsNothing);
  });

  for (final locale in S.delegate.supportedLocales) {
    testWidgets('folder unpin confirmation fits 320px at 2x in $locale',
        (tester) async {
      model.pinnedChats = [chat];
      await open(tester, compact: locale);
      await tester.dragUntilVisible(_action('destination-b'),
          find.byType(CustomScrollView), const Offset(0, -160));
      await tester.pumpAndSettle();
      await tester.tap(_action('destination-b'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(_action('confirm'));
      await tester.pumpAndSettle();
      await tester.tap(_action('confirm'));
      await tester.pumpAndSettle();
      expect(history.moves, [('c', 'b')]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('320px 2x folder search and creation in $locale',
        (tester) async {
      final s = await open(tester, compact: locale);
      final field = _action('search');
      expect(tester.widget<TextField>(field).decoration!.hintText,
          s.Chat_search_folders);
      await tester.enterText(field, 'Layup');
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      await tester.pumpAndSettle();
      await tester.ensureVisible(_action('create'));
      await tester.pumpAndSettle();
      await tester.tap(_action('create'));
      await tester.pumpAndSettle();
      await tester.enterText(_action('name'), '  Matrix  ');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(history.created, ['Matrix']);
      expect(history.moves, [('c', 'created')]);
      expect(tester.takeException(), isNull);
    });
  }
}
