import 'dart:async';

import 'package:domain/auth/entities/user.dart';
import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_file.dart';
import 'package:domain/chat/entities/chat_folder.dart';
import 'package:domain/chat/entities/chat_history.dart';
import 'package:domain/chat/entities/chat_model.dart';
import 'package:domain/chat/entities/chat_stream_event.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/util/others.dart';

Chat _chat(String id) => Chat(id: id, title: 'Study $id');

class _Linear extends Fake implements ChatUseCase {
  final messages = [Message(role: 'user', content: 'Older question')];

  @override
  Future<List<Message>> fetchMessages(Chat chat) async => messages;
}

class _History extends _Linear implements ChatHistoryUseCase {
  final pages = <int, List<Chat>>{};
  final folders = <ChatFolder>[];
  final members = <String, List<Chat>>{};
  final pinned = <Chat>[];
  final archived = <Chat>[];
  final saved = <String, ChatHistory>{};
  final calls = <String>[];
  Completer<List<Chat>>? pendingPage;
  Completer<ChatHistory>? pendingHistory;
  Completer<String>? pendingShare;
  late Stream<ChatStreamEvent> response;

  @override
  Future<List<Chat>> fetchChats({int? page}) async {
    calls.add('page:$page');
    return await pendingPage?.future ?? pages[page] ?? const [];
  }

  @override
  Future<List<Chat>> fetchPinnedChats() async {
    calls.add('pins');
    return pinned;
  }

  @override
  Future<List<ChatFolder>> fetchFolders() async {
    calls.add('folders');
    return folders;
  }

  @override
  Future<List<Chat>> fetchChatsByFolder(String folderId) async {
    calls.add('folder:$folderId');
    return members[folderId] ?? (throw StateError('offline'));
  }

  @override
  Future<List<Chat>> fetchArchivedChats() async {
    calls.add('archive');
    return archived;
  }

  @override
  Future<ChatHistory> fetchChatHistory(Chat chat) async {
    calls.add('load:${chat.id}');
    return await pendingHistory?.future ??
        saved[chat.id] ??
        (throw StateError('offline'));
  }

  @override
  Future<String> shareChat(Chat chat) {
    calls.add('publish:${chat.id}');
    return pendingShare!.future;
  }

  @override
  Future<void> deleteChat(Chat chat) async {
    calls.add('delete:${chat.id}');
  }

  @override
  Future<void> persistChatHistory(ChatHistory history, Chat chat,
      {bool Function()? isActive}) async {
    saved[chat.id] = history;
  }

  @override
  Stream<ChatStreamEvent> sendMessages(
    List<Message> messages,
    Chat chat,
    String id, {
    List<String> toolIds = const [],
    ChatModel? model,
  }) =>
      response;
}

ChatViewModel _model(ChatUseCase source) => ChatViewModel(
      chatUseCase: source,
      authUseCase: MockAuthUseCase(),
      userUserCase: MockUserUseCase(),
    )
      ..user = User(id: 'owner', email: 'owner@example.test')
      ..isLoggedIn = true;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _History source;
  late ChatViewModel model;
  late Chat first, second;
  late ChatHistory history;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPreferencesHelper.init();
    first = _chat('a');
    second = _chat('b');
    final ask = Message(role: 'user', content: 'Question', files: const [
      ChatFile(id: 'upload', name: 'paper.pdf', url: 'private')
    ]);
    final answer =
        Message(role: 'assistant', content: 'Chosen', parentId: ask.id)
          ..feedbackComment = 'private';
    final other =
        Message(role: 'assistant', content: 'Other', parentId: ask.id);
    history = ChatHistory(
      messages: [ask, answer, other],
      currentId: answer.id,
      preferredChildren: {ask.id: answer.id},
    );
    source = _History()..saved['a'] = history;
    model = _model(source)..chats = [first, second];
  });
  tearDown(() => model.dispose());

  test(
      'active export detaches the complete graph without selecting or fetching',
      () async {
    await model.selectChat(first);
    model.chats = [];
    model.composerTextController.text = 'Draft';
    model.messages.last.content = 'Updated';
    final path = model.messages;
    final revision = model.chatSelectionRevision;
    final snapshot = (await model.loadChatExport(first))!;
    expect(source.calls, ['load:a']);
    expect(model.messages, same(path));
    expect(model.chatSelectionRevision, revision);
    expect(model.composerTextController.text, 'Draft');
    expect(snapshot.activeCount, 2);
    expect(snapshot.backupCount, 3);
    expect(snapshot.history.preferredChildren, history.preferredChildren);
    final turns = snapshot.history.activeMessages;
    expect(turns.last.feedbackComment, isNull);
    expect(turns.first.files.single.name, 'paper.pdf');
    expect(turns.first.files.single.url, isEmpty);
    first.title = 'Renamed';
    path.first.childrenIds.clear();
    path.last.content = 'Changed again';
    expect(snapshot.chat.title, 'Study a');
    expect(turns.first.childrenIds, hasLength(2));
    expect(turns.last.content, 'Updated');
  });

  test(
      'background reads include local metadata without refreshing search or the composer',
      () async {
    final previous = _model(source);
    addTearDown(previous.dispose);
    await previous.chatCollections.setFavorites(['a'], true);
    await previous.chatCollections.setLabel(['a'], 'Research', true);
    final results = [first];
    model
      ..selectedChat = second
      ..messages = [Message(role: 'user', content: 'Current')]
      ..pinnedChats = [first]
      ..chatFolders = [
        ChatFolder(id: 'lab', name: 'Lab', chats: [first])
      ]
      ..chatSearchQuery = 'Study'
      ..filteredChats = results
      ..allChatsLoaded = false
      ..composerTextController.text = 'Working';
    var notifications = 0;
    model.addListener(() => notifications++);
    final snapshot = (await model.loadChatExport(first))!;
    expect(snapshot.labels, ['Research']);
    expect(snapshot.favorite, isTrue);
    expect(snapshot.pinned, isTrue);
    expect(snapshot.folder, 'Lab');
    expect(snapshot.chat.folderId, 'lab');
    expect(first.folderId, isNull);
    expect(snapshot.backupCount, 3);
    expect(snapshot.history.messagesById.values.first,
        isNot(same(history.activeMessages.first)));
    expect(model.selectedChat, same(second));
    expect(model.messages.single.content, 'Current');
    expect(model.composerTextController.text, 'Working');
    expect(model.filteredChats, same(results));
    expect(model.allChatsLoaded, isFalse);
    expect(notifications, 0);
    expect(source.calls, ['load:a']);
  });

  test('legacy fallback never rewrites parent links on fetched messages',
      () async {
    final legacy = _Linear();
    legacy.messages.first.parentId = 'original';
    final archived = _model(legacy)..archivedChats = [first];
    addTearDown(archived.dispose);
    final snapshot = (await archived.loadChatExport(first))!;
    expect(snapshot.archived, isTrue);
    expect(snapshot.history.activeMessages.single.parentId, isNull);
    expect(legacy.messages.single.parentId, 'original');
  });

  test('busy chat is skipped, and another read leaves its stream intact',
      () async {
    final reply = StreamController<ChatStreamEvent>();
    source.response = reply.stream;
    model.selectedChat = second;
    final sending = model.sendInputMessage('Can we continue?');
    await Future<void>.delayed(Duration.zero);
    expect(model.isSendingMessage, isTrue);
    expect(await model.loadChatExport(second), isNull);
    expect(await model.createChatShareLink(second), isNull);
    expect((await model.loadChatExport(first))!.backupCount, 3);
    expect(source.calls, ['load:a']);
    reply.add(const ChatStreamEvent(content: 'Yes.'));
    await reply.close();
    await sending;
    expect(model.messages.last.content, 'Yes.');
    expect(model.canExportChat(second), isTrue);
  });

  test(
      'no stale, empty, failed or cross-account reads reach export or global errors',
      () async {
    expect(await model.loadChatExport(_chat('a')), isNull);
    expect(source.calls, isEmpty);
    expect(await model.loadChatExport(second), isNull);
    source.saved['b'] = ChatHistory.linear([Message(role: 'assistant')]);
    expect(await model.loadChatExport(second), isNull);
    source.pendingHistory = Completer();
    final stale = model.loadChatExport(first);
    model.chats = [_chat('a'), second];
    source.pendingHistory!.complete(history);
    expect(await stale, isNull);
    source.pendingHistory = Completer();
    final expired = model.loadChatExport(second);
    await model.clearChatStateOnLogout();
    model
      ..isLoggedIn = true
      ..chats = [second];
    source.pendingHistory!.complete(history);
    expect(await expired, isNull);
    expect(model.activeError, isNull);
  });

  test('a publication is explicit, coalesced, and separate from copying',
      () async {
    const url = 'https://chat.example.test/s/posted';
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final writes = <Object?>[];
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        writes.add(call.arguments['text']);
      }
      return null;
    });
    addTearDown(() =>
        messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    source.pendingShare = Completer();
    final one = model.createChatShareLink(first);
    final two = model.createChatShareLink(first);
    source.pendingShare!.complete(url);
    expect(await one, url);
    expect(await two, url);
    expect(source.calls, ['publish:a']);
    expect(writes, isEmpty);
    expect(await model.copyShareLink(first), isTrue);
    expect(writes, [url]);
  });

  test('bad links and late responses are dropped without retry', () async {
    for (final link in [
      '/s/x',
      'javascript:foo',
      'https://host/s/',
      'https://u:p@host/s/x',
      'http://bad host/x'
    ]) {
      source.pendingShare = Completer()..complete(link);
      expect(await model.createChatShareLink(first), isNull);
    }
    source.pendingShare = Completer();
    final failed = model.createChatShareLink(first);
    source.pendingShare!.completeError(StateError('private'));
    expect(await failed, isNull);
    source.pendingShare = Completer();
    final stale = model.createChatShareLink(first);
    model.chats = [_chat('a')];
    source.pendingShare!.complete('https://example.test/s/late');
    expect(await stale, isNull);
    source.pendingShare = Completer();
    final old = model.createChatShareLink(model.chats.single);
    model.user = User(id: 'changed', email: 'changed@example.test');
    source.pendingShare!.complete('https://example.test/s/old');
    expect(await old, isNull);
    expect(source.calls, hasLength(8));
    expect(model.activeError, isNull);
  });

  Future<List<Chat>?> discover(
          {bool archive = false,
          bool Function()? current,
          void Function(int)? progress}) =>
      model.discoverBackupChats(
        includeArchived: archive,
        isCurrent: current ?? () => true,
        onProgress: progress ?? (_) {},
      );
  List<Chat> page() =>
      List.generate(ChatViewModel.chatListPageSize, (i) => _chat('row$i'));

  test('the archive option covers explicit flags without truncating pagination',
      () async {
    Chat flagged(String id, bool value) =>
        Chat(id: id, title: id, archived: value);
    source
      ..pages[1] = List.generate(
          ChatViewModel.chatListPageSize, (i) => flagged('legacy$i', true))
      ..pages[2] = [flagged('active', false)]
      ..pinned.add(flagged('archived-pin', true))
      ..folders.add(ChatFolder(id: 'lab', name: 'Lab', chats: [
        flagged('active', true),
        flagged('preview', true),
      ]))
      ..members['lab'] = [flagged('preview', false), flagged('a', true)];
    final progress = <int>[];
    final result = (await discover(progress: progress.add))!;
    expect(result.map((chat) => chat.id), ['active', 'preview']);
    expect(progress.last, 2);
    expect(source.calls, isNot(contains('archive')));
    final complete = (await discover(archive: true))!;
    final archived = complete.singleWhere((chat) => chat.id == 'a');
    expect((await model.loadChatExport(archived))!.archived, isTrue);
  });

  test('a successful delete revokes an earlier backup row during its read',
      () async {
    source.pages[1] = [first];
    final row = (await discover())!.single;
    source.pendingHistory = Completer();
    final loading = model.loadChatExport(row);
    await model.deleteChat(first);
    source.pendingHistory!.complete(history);
    expect(source.calls, contains('delete:a'));
    expect(await loading, isNull);
    expect(model.canExportChat(row), isFalse);
  });

  test(
      'backup walks pages, pins, folder previews and full lists, and optional archives independently',
      () async {
    source
      ..pages[1] = page()
      ..pages[2] = [first]
      ..pinned.addAll([_chat('a'), _chat('pin')])
      ..folders
          .add(ChatFolder(id: 'lab', name: 'Lab', chats: [_chat('preview')]))
      ..members['lab'] = [_chat('a'), _chat('deep')]
      ..archived.add(_chat('archive'))
      ..saved['archive'] = history;
    final original = model.chats;
    model
      ..selectedChat = second
      ..allChatsLoaded = false;
    final progress = <int>[];
    final result = (await discover(archive: true, progress: progress.add))!;
    expect(result.map((row) => row.id).skip(ChatViewModel.chatListPageSize),
        ['a', 'pin', 'preview', 'deep', 'archive']);
    expect(progress.last, result.length);
    expect(source.calls,
        ['page:1', 'page:2', 'pins', 'folders', 'folder:lab', 'archive']);
    expect(model.selectedChat, same(second));
    expect(model.chats, same(original));
    expect(model.allChatsLoaded, isFalse);
    expect(model.chatFolders, isEmpty);
    expect(model.pinnedChats, isEmpty);
    expect(model.archivedChats, isEmpty);
    final fromPage = result.firstWhere((row) => row.id == 'a');
    final snapshot = (await model.loadChatExport(fromPage))!;
    expect(snapshot.pinned, isTrue);
    expect(snapshot.folder, 'Lab');
    expect(first.folderId, isNull);
    expect((await model.loadChatExport(result.last))!.archived, isTrue);
    source.calls.clear();
    expect((await discover())!, hasLength(result.length - 1));
    expect(source.calls, isNot(contains('archive')));
    await model.clearChatStateOnLogout();
    model.isLoggedIn = true;
    expect(model.canExportChat(fromPage), isFalse);
  });

  test('repeated pages and missing folders cannot produce a partial inventory',
      () async {
    source
      ..pages[1] = page()
      ..pages[2] = page();
    expect(await discover(), isNull);
    expect(source.calls, ['page:1', 'page:2']);
    source.pages.clear();
    source.folders.add(const ChatFolder(id: 'unreachable', name: 'Lab'));
    expect(await discover(), isNull);
    expect(model.activeError, isNull);
  });

  test(
      'cancellation and logout stop discovery including late progress callbacks',
      () async {
    var current = true;
    expect(await discover(current: () => false), isNull);
    expect(source.calls, isEmpty);
    source.pages[1] = page();
    expect(
        await discover(
            current: () => current, progress: (_) => current = false),
        isNull);
    expect(source.calls, ['page:1']);
    source.pendingPage = Completer();
    final job = discover(progress: (_) => fail('expired callback'));
    await model.clearChatStateOnLogout();
    source.pendingPage!.complete(page());
    expect(await job, isNull);
    expect(source.calls, ['page:1', 'page:1']);
  });
}
