import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:domain/auth/entities/user.dart';
import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_folder.dart';
import 'package:domain/chat/entities/chat_file.dart';
import 'package:domain/chat/entities/chat_source.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter/material.dart';

import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/chat/views/chat_list.dart';
import 'package:swiftcomp/util/app_theme.dart';
import 'package:swiftcomp/presentation/chat/model/chat_export_bundle.dart';
import 'package:swiftcomp/presentation/chat/views/chat_history_export.dart';
import 'package:swiftcomp/presentation/chat/views/chat_history_share.dart';
import 'package:swiftcomp/util/export/chat_export_destination.dart';

class _History extends Fake implements ChatUseCase {
  final rows = {
    'a': Chat(id: 'a', title: 'Carbon laminate'),
    'b': Chat(id: 'b', title: 'Carbon samples', folderId: 'lab'),
    'c': Chat(id: 'c', title: 'Glass laminate'),
    'd': Chat(id: 'd', title: 'Past project'),
    'e': Chat(id: 'e', title: 'Older project'),
  };
  final archived = {'d', 'e'};
  final reads = <String>[];
  final failures = <String>{};
  int archiveReads = 0;
  int published = 0;
  Completer<void>? pending;
  Completer<String>? link;
  bool failList = false;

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

  @override
  Future<List<Chat>> fetchChatsByFolder(String folderId) async {
    if (failList) throw StateError('offline');
    return [rows['b']!];
  }

  @override
  Future<List<Message>> fetchMessages(Chat chat) async {
    reads.add(chat.id);
    await pending?.future;
    if (failures.contains(chat.id)) throw StateError('offline');
    const privateUrl = 'https://example.test/hidden?token=secret';
    return [
      Message(role: 'user', content: 'Question ${chat.id}', files: const [
        ChatFile(id: 'private', name: 'laminate.pdf', url: privateUrl)
      ]),
      Message(
          role: 'assistant',
          content: 'Answer ${chat.id} [1]',
          sources: const [
            ChatSource(citationId: 1, name: 'laminate.pdf', url: privateUrl),
          ]),
    ];
  }

  @override
  Future<String> shareChat(Chat chat) async {
    published++;
    return link?.future ?? Future.value('https://example.test/s/${chat.id}');
  }
}

class _Destination extends ChatExportDestination {
  final saved = <String>[];
  final shared = <String>[];
  final copied = <String>[];
  final links = <String>[];
  final files = <Uint8List>[];
  bool fail = false;
  ChatExportOutcome result = ChatExportOutcome.success;
  @override
  Future<ChatExportOutcome> save({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
    required bool Function() isCurrent,
  }) async {
    if (fail) throw StateError('write error');
    expect(isCurrent(), isTrue);
    saved.add(fileName);
    files.add(bytes);
    return result;
  }

  @override
  Future<ChatExportOutcome> share(
    BuildContext context, {
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
  }) async {
    shared.add(fileName);
    files.add(bytes);
    return result;
  }

  @override
  Future<ChatExportOutcome> shareLink(BuildContext context, String link) async {
    links.add(link);
    return result;
  }

  @override
  Future<void> copy(String text) async {
    if (fail) throw StateError('denied');
    copied.add(text);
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
  late _Destination destination;
  late _History history;
  late ChatViewModel model;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    history = _History();
    destination = _Destination();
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

  BuildContext context(WidgetTester tester) =>
      tester.element(find.byType(ChatList));

  Future<void> showFile(WidgetTester tester, List<String> ids,
      {bool backup = false, ChatExportFormat? initial}) async {
    unawaited(showChatExport(
        context(tester), model, [for (final id in ids) history.rows[id]!],
        backupAll: backup, destination: destination, initialFormat: initial));
    await tester.pumpAndSettle();
  }

  Future<void> showLink(WidgetTester tester) async {
    unawaited(showChatShare(context(tester), model, history.rows['a']!,
        destination: destination));
    await tester.pumpAndSettle();
  }

  testWidgets('single row opens format options, no navigation or publication',
      (tester) async {
    final s = await open(tester);
    await tester.longPress(_key('row-a'));
    await tester.pumpAndSettle();
    await _tap(tester, 'export-a');
    expect(find.text(s.Chat_export_conversation), findsOneWidget);
    expect(history.reads, isEmpty);
    await _tap(tester, 'format-text');
    await _tap(tester, 'export-prepare');
    expect(find.text(s.Chat_history_export_summary(1, 2)), findsOneWidget);
    await _tap(tester, 'export-preview');
    expect(find.textContaining('Answer a', findRichText: true), findsWidgets);
    await _tap(tester, 'export-back');
    await _tap(tester, 'format-json');
    expect(find.textContaining(s.Chat_history_backup_info), findsOneWidget);
    await _tap(tester, 'export-close');
    expect(model.selectedChat!.id, 'c');
    expect(history.published, 0);
  });

  testWidgets(
      'filtered batch keeps selection, retries only unread rows and preserves draft',
      (tester) async {
    final s = await open(tester);
    model.composerTextController.text = 'Unrelated draft';
    history.failures.add('a');
    await _selectAll(tester, query: 'carbon');
    await _tap(tester, 'batch-export');
    expect(find.text(s.Chat_history_export_scope(2)), findsOneWidget);
    await _tap(tester, 'export-prepare');
    expect(find.text(s.Chat_history_export_incomplete(1)), findsOneWidget);
    expect(_key('export-save'), findsNothing);
    expect(history.reads, unorderedEquals(['a', 'b']));
    history.failures.clear();
    await _tap(tester, 'export-retry');
    expect(history.reads.last, 'a');
    expect(history.reads.length, 3);
    expect(find.text(s.Chat_history_export_summary(2, 4)), findsOneWidget);
    await _tap(tester, 'export-close');
    expect(find.text(s.Chat_history_selected(2)), findsOneWidget);
    expect(model.composerTextController.text, 'Unrelated draft');
    expect(model.selectedChat!.id, 'c');
    expect(history.published, 0);
  });

  testWidgets(
      'selecting only successful rows marks a partial backup explicitly',
      (tester) async {
    final s = await open(tester);
    history.failures.add('b');
    await showFile(tester, ['a', 'b', 'a']);
    await _tap(tester, 'format-json');
    await _tap(tester, 'export-prepare');
    expect(history.reads, ['a', 'b']);
    expect(destination.saved, isEmpty);
    await _tap(tester, 'export-partial');
    expect(find.text(s.Chat_history_export_incomplete(1)), findsOneWidget);
    await _tap(tester, 'export-save');
    expect(destination.saved.single, endsWith('-partial.json'));
    final data = jsonDecode(utf8.decode(destination.files.single));
    expect(data['scope'], 'selection');
    expect(data['exportedChats'], 1);
    expect(data['skippedChats'], 1);
    final chats = data['chats'] as List;
    expect(chats.single['id'], 'a');
    expect(history.published, 0);
  });

  testWidgets(
      'file destinations reuse reviewed bytes across failures and cancellation',
      (tester) async {
    final s = await open(tester);
    await showFile(tester, ['a', 'b'], initial: ChatExportFormat.markdown);
    expect(destination.files, isEmpty);
    expect(history.reads, ['a', 'b']);
    await tester.enterText(_key('export-name'), 'Report/1.md');
    destination.fail = true;
    await _tap(tester, 'export-save');
    expect(find.text(s.Chat_history_export_save_error), findsOneWidget);
    destination.fail = false;
    destination.result = ChatExportOutcome.cancelled;
    await _tap(tester, 'export-save');
    expect(find.text(s.Chat_history_export_cancelled), findsOneWidget);
    destination.result = ChatExportOutcome.success;
    await _tap(tester, 'export-save');
    expect(destination.saved.last, 'Report1.md');
    await _tap(tester, 'export-share');
    expect(destination.shared.single, 'Report1.md');
    expect(
        destination.files.every((f) => identical(f, destination.files.first)),
        isTrue);
    await _tap(tester, 'export-copy');
    final text = destination.copied.single;
    expect(text, utf8.decode(destination.files.last));
    expect(text, contains('laminate.pdf'));
    expect(text, isNot(contains('secret')));
    expect(text, isNot(contains('CompositesAI · CompositesAI\n')));
    expect(text.indexOf('Question b'), greaterThan(text.indexOf('Question a')));
    expect(history.reads, ['a', 'b']);
    expect(history.published, 0);
  });

  testWidgets(
      'account backup starts unfiltered, archives opt in, list errors are retriable',
      (tester) async {
    final s = await open(tester);
    await model.chatCollections.setFavorites(['a'], true);
    model.composerTextController.text = 'Private draft';
    history.failList = true;
    await showFile(tester, [], backup: true);
    await _tap(tester, 'export-prepare');
    expect(find.text(s.Chat_history_export_lookup_error), findsOneWidget);
    expect(history.reads, isEmpty);
    history.failList = false;
    await _tap(tester, 'export-prepare');
    expect(history.archiveReads, 0);
    expect(find.text(s.Chat_history_export_summary(3, 6)), findsOneWidget);
    await _tap(tester, 'export-back');
    await _tap(tester, 'backup-archived');
    await _tap(tester, 'export-prepare');
    await _tap(tester, 'export-copy');
    final content = destination.copied.single;
    expect(content, isNot(contains('Private draft')));
    expect(content, isNot(contains('secret')));
    final data = jsonDecode(content);
    expect(data['scope'], 'historyWithArchive');
    expect(data['skippedChats'], 0);
    final rows = data['chats'] as List;
    expect(rows.map((r) => r['id']), ['a', 'b', 'c', 'd', 'e']);
    expect(rows.first['favorite'], isTrue);
    expect(rows[1]['pinned'], isTrue);
    expect(rows[1]['folder'], 'Laboratory');
    expect(rows.last['archived'], isTrue);
    expect(model.selectedChat!.id, 'c');
    expect(model.showingArchivedChats, isFalse);
    expect(history.published, 0);
  });

  testWidgets(
      'backup and archived selection remain usable at 320px with 2x text',
      (tester) async {
    final s = await open(tester, compact: true);
    await _tap(tester, 'backup');
    await _tap(tester, 'backup-archived');
    await _tap(tester, 'export-prepare');
    expect(find.text(s.Chat_history_export_summary(5, 10)), findsOneWidget);
    await _tap(tester, 'export-preview');
    await _tap(tester, 'export-close');
    await _tap(tester, 'archived');
    await _selectAll(tester);
    await _tap(tester, 'batch-export');
    await _tap(tester, 'format-text');
    await _tap(tester, 'export-prepare');
    expect(find.text(s.Chat_history_export_summary(2, 4)), findsOneWidget);
    await _tap(tester, 'export-close');
    expect(model.showingArchivedChats, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'stop during a fetch does not start another or open a destination',
      (tester) async {
    await open(tester);
    history.pending = Completer<void>();
    await showFile(tester, ['a', 'b']);
    await tester.tap(_key('export-prepare'));
    await tester.pump();
    expect(history.reads, ['a']);
    await _tap(tester, 'export-stop');
    history.pending!.complete();
    await tester.pumpAndSettle();
    expect(history.reads, ['a']);
    expect(_key('export-save'), findsNothing);
    expect(destination.files, isEmpty);
  });

  testWidgets('public link is opt-in, reused on copy retry and system share',
      (tester) async {
    final s = await open(tester);
    await showLink(tester);
    expect(history.published, 0);
    await _tap(tester, 'link-file');
    expect(history.published, 0);
    await _tap(tester, 'export-close');
    await showLink(tester);
    destination.fail = true;
    await _tap(tester, 'copy-link');
    expect(find.text(s.Chat_history_export_copy_error), findsOneWidget);
    expect(history.published, 1);
    destination.fail = false;
    await _tap(tester, 'copy-link');
    expect(find.text(s.Chat_link_copied), findsOneWidget);
    expect(destination.copied.single, 'https://example.test/s/a');
    destination.result = ChatExportOutcome.unavailable;
    await _tap(tester, 'share-link');
    expect(find.text(s.Chat_history_export_unconfirmed), findsOneWidget);
    expect(destination.links, destination.copied);
    expect(history.published, 1);
  });

  testWidgets(
      'share waits for one publication and recovers from a bad response',
      (tester) async {
    final s = await open(tester);
    await showLink(tester);
    history.link = Completer<String>();
    await tester.tap(_key('share-link'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.widget<FilledButton>(_key('copy-link')).onPressed, isNull);
    history.link!.complete('bad link');
    await tester.pumpAndSettle();
    expect(find.text(s.Chat_history_link_error), findsOneWidget);
    expect(destination.links, isEmpty);
    history.link = Completer<String>();
    await tester.tap(_key('share-link'));
    await tester.pump(const Duration(milliseconds: 300));
    history.link!.complete('https://example.test/s/valid');
    await tester.pumpAndSettle();
    expect(destination.links, ['https://example.test/s/valid']);
    expect(destination.copied, isEmpty);
    expect(history.published, 2);
  });

  testWidgets('logout discards a file even when its preview is visible',
      (tester) async {
    await open(tester);
    await showFile(tester, ['a'], initial: ChatExportFormat.text);
    await _tap(tester, 'export-preview');
    expect(_key('export-save'), findsOneWidget);
    await model.clearChatStateOnLogout();
    await tester.pumpAndSettle();
    expect(_key('export-save'), findsNothing);
    expect(find.textContaining('Answer a', findRichText: true), findsNothing);
    expect(destination.files, isEmpty);
  });

  testWidgets('late public link cannot reach clipboard after logout',
      (tester) async {
    await open(tester);
    history.link = Completer<String>();
    await showLink(tester);
    await tester.tap(_key('copy-link'));
    await tester.pump();
    expect(history.published, 1);
    await model.clearChatStateOnLogout();
    history.link!.complete('https://example.test/s/late');
    await tester.pumpAndSettle();
    expect(_key('copy-link'), findsNothing);
    expect(destination.copied, isEmpty);
    expect(destination.links, isEmpty);
  });
}
