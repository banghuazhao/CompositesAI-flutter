import 'dart:async';

import 'package:domain/auth/entities/user.dart';
import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_folder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';

class _History extends Fake implements ChatUseCase {
  List<Chat> archive = [];
  List<Chat> recent = [];
  List<ChatFolder> folders = [];
  List<Chat> pinned = [];
  final deleted = <String>[];
  final toggled = <String>[];
  final failures = <String>{};
  int archiveReads = 0;
  int recentReads = 0;
  bool failArchiveRead = false;
  Chat? archiveResponse;
  Completer<void>? nextDelete;
  Completer<List<Chat>>? nextArchived;
  Completer<List<Chat>>? nextRecent;
  Completer<List<ChatFolder>>? nextFolders;

  @override
  Future<List<Chat>> fetchArchivedChats() {
    archiveReads++;
    if (failArchiveRead) return Future.error(StateError('offline'));
    final pending = nextArchived;
    nextArchived = null;
    return pending?.future ?? Future.value(List.unmodifiable(archive));
  }

  @override
  Future<List<Chat>> fetchChats({int? page}) {
    recentReads++;
    final pending = nextRecent;
    nextRecent = null;
    return pending?.future ?? Future.value(List.unmodifiable(recent));
  }

  @override
  Future<List<Chat>> fetchPinnedChats() async => List.unmodifiable(pinned);

  @override
  Future<List<ChatFolder>> fetchFolders() {
    final pending = nextFolders;
    nextFolders = null;
    return pending?.future ?? Future.value(folders);
  }

  @override
  Future<void> deleteChat(Chat chat) async {
    deleted.add(chat.id);
    if (failures.contains(chat.id)) throw StateError('offline');
    final pending = nextDelete;
    nextDelete = null;
    if (pending != null) await pending.future;
  }

  @override
  Future<Chat> archiveChat(Chat chat) async {
    toggled.add(chat.id);
    if (archiveResponse != null) return archiveResponse!;
    if (failures.contains(chat.id)) throw TimeoutException('offline');
    if (archive.any((row) => row.id == chat.id)) {
      archive.removeWhere((row) => row.id == chat.id);
    } else {
      archive.add(chat);
    }
    return chat;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _History source;
  late ChatViewModel model;
  final a = Chat(id: 'a', title: 'Carbon sample');
  final b = Chat(id: 'b', title: 'Glass sample');
  final c = Chat(id: 'c', title: 'Foam sample');
  final other = Chat(id: 'other', title: 'Other project');
  final folder = ChatFolder(id: 'lab', name: 'Lab', chats: [a, b]);
  const delete = ChatHistoryAction.delete;
  const archive = ChatHistoryAction.archive;
  const restore = ChatHistoryAction.restore;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    source = _History();
    model = ChatViewModel(
      chatUseCase: source,
      authUseCase: MockAuthUseCase(),
      userUserCase: MockUserUseCase(),
    )
      ..isLoggedIn = true
      ..user = User(id: 'owner', email: 'owner@example.test')
      ..chats = List.unmodifiable([a, b, c]);
  });
  tearDown(() => model.dispose());

  test(
      'permanent delete affects only successful IDs and preserves other drafts',
      () async {
    model.pinnedChats = [a];
    model.chatFolders = [folder];
    model.selectedChat = b;
    model.composerTextController.text = 'Retain';
    model.selectedChat = a;
    model.composerTextController.text = 'Delete';
    final store = model.chatCollections;
    await store.setFavorites(['a', 'b'], true);
    await store.setLabel(['a', 'b'], 'Review', true);
    await model.searchChatHistory('sample');
    source.failures.add('b');
    final progress = <(int, int)>[];
    final changed = await model.changeChatHistory(
      [Chat(id: 'a', title: 'stale'), a, b, other, c, c],
      action: delete,
      onProgress: (i, n) => progress.add((i, n)),
    );
    expect(changed, {'a', 'c'});
    expect(progress, [(1, 1), (2, 1), (3, 1), (4, 2)]);
    expect(source.deleted, ['a', 'b', 'c']);
    expect(model.chats, [b]);
    expect(model.pinnedChats, isEmpty);
    expect(model.chatFolders.single.chats, [b]);
    expect(model.filteredChats, [b]);
    expect(model.recentChatIds, ['b']);
    expect(model.selectedChat, isNull);
    expect(model.hasDraft('a'), isFalse);
    expect(model.hasDraft('b'), isTrue);
    expect(store.isFavorite('a'), isFalse);
    expect(store.isFavorite('b'), isTrue);
    expect(store.labelsFor('a'), isEmpty);
    expect(store.labelsFor('b'), ['Review']);
    expect(model.activeError?.hasRetry, isFalse);
    model.selectedChat = b;
    expect(model.composerTextController.text, 'Retain');
    source.failures.clear();
    expect(await model.changeChatHistory([a, b, c], action: delete), {'b'});
    expect(source.deleted, ['a', 'b', 'c', 'b']);
  });

  test('deletion reserves every ID and stop waits for the current write',
      () async {
    final call = source.nextDelete = Completer<void>();
    final progress = <(int, int)>[];
    var stop = false;
    final result = model.changeChatHistory([a, b, c],
        action: delete,
        shouldStop: () => stop,
        onProgress: (i, n) => progress.add((i, n)));
    expect(source.deleted, ['a']);
    expect(model.isOrganizingChat('b'), isTrue);
    await model.archiveChat(b);
    await model.deleteChat(b);
    expect(await model.setChatsPinned([b], pinned: true), isEmpty);
    expect(source.toggled, isEmpty);
    stop = true;
    call.complete();
    expect(await result, {'a'});
    expect(progress, [(1, 1)]);
    expect(source.deleted, ['a']);
    expect(model.chats, [b, c]);
    expect(model.isOrganizingChat('b'), isFalse);
    expect(
        await model
            .changeChatHistory([b, c], action: delete, shouldStop: () => true),
        isEmpty);
    expect(source.deleted, ['a']);
  });

  test('changing scope cancels queued deletes even for overlapping matches',
      () async {
    final call = source.nextDelete = Completer<void>();
    final action = model.changeChatHistory([a, b], action: delete);
    await model.searchChatHistory('sample');
    call.complete();
    expect(await action, {'a'});
    expect(source.deleted, ['a']);
    expect(model.chatSearchQuery, 'sample');
    expect(model.filteredChats, [b, c]);
  });

  test('archive deletes do not toggle, including after a late refresh',
      () async {
    source.archive = [a, b];
    await model.showArchivedChats();
    final call = source.nextDelete = Completer<void>();
    final action = model.changeChatHistory([a, c], action: delete);
    final read = source.nextArchived = Completer<List<Chat>>();
    final refresh = model.refreshChatHistory();
    call.complete();
    expect(await action, {'a'});
    read.complete([a, b]);
    await refresh;
    expect(model.showingArchivedChats, isTrue);
    expect(model.filteredChats, [b]);
    expect(model.archivedChats, [b]);
    expect(model.chats, [b, c]);
    expect(source.toggled, isEmpty);
    expect(model.canUndoChatArchive, isFalse);
  });

  test('a stale page, pinned list and folder cannot resurrect a deleted chat',
      () async {
    final page = source.nextRecent = Completer<List<Chat>>();
    final folders = source.nextFolders = Completer<List<ChatFolder>>();
    source.folders = [
      ChatFolder(id: 'lab', name: 'Lab', chats: [b])
    ];
    source.pinned = [a];
    final loading = model.fetchChats();
    final folderLoading = model.refreshChatOrganization();
    expect(await model.changeChatHistory([a], action: delete), {'a'});
    folders.complete([folder]);
    await folderLoading;
    expect(model.chatFolders.single.chats, [b]);
    page.complete([a, b, c]);
    await loading;
    expect(model.chats, [b, c]);
    expect(model.pinnedChats, isEmpty);
    expect(model.historyIndex.byId.containsKey('a'), isFalse);
  });

  test('undo verifies archive once, restores only found IDs and keeps search',
      () async {
    await model.searchChatHistory('sample');
    await model.chatCollections.setFavorites(['a', 'b'], true);
    model.selectedChat = a;
    model.composerTextController.text = 'Unsent';
    final archived = await model.changeChatHistory([a, b], action: archive);
    expect(model.hasDraft('a'), isTrue);
    expect(model.chatCollections.isFavorite('a'), isTrue);
    expect(model.canUndoChatArchive, isTrue);
    source.archive = [b, other];
    source.recent = [a, b];
    expect(await model.undoChatArchive({...archived, 'other'}), {'b'});
    expect(source.toggled, ['a', 'b', 'b']);
    expect(source.archiveReads, 1);
    expect(source.recentReads, 1);
    expect(model.chatSearchQuery, 'sample');
    expect(model.filteredChats, [a, b, c]);
    expect(model.hasDraft('a'), isTrue);
    expect(model.selectedChat, isNull);
    expect(model.canUndoChatArchive, isFalse);
    expect(await model.undoChatArchive(archived), isEmpty);
    expect(source.archiveReads, 1);
  });

  test(
      'archive state changed elsewhere refreshes history without a blind toggle',
      () async {
    await model.archiveChat(a);
    source.archive.clear();
    source.recent = [a];
    expect(await model.undoChatArchive({'a'}), isEmpty);
    expect(source.toggled, ['a']);
    expect(source.recentReads, 1);
    expect(model.chats, [a, b, c]);
    expect(model.canUndoChatArchive, isFalse);
  });

  test('verification failure keeps undo, overlapping and old undo are ignored',
      () async {
    await model.archiveChat(a);
    source.failArchiveRead = true;
    expect(await model.undoChatArchive({'a'}), isEmpty);
    expect(model.canUndoChatArchive, isTrue);
    source.failArchiveRead = false;
    final read = source.nextArchived = Completer<List<Chat>>();
    final undo = model.undoChatArchive({'a'});
    expect(await model.undoChatArchive({'a'}), isEmpty);
    await model.archiveChat(b);
    read.complete([a]);
    expect(await undo, isEmpty);
    expect(source.toggled, ['a', 'b']);
    expect(await model.undoChatArchive({'a', 'b'}), {'b'});
    expect(source.toggled, ['a', 'b', 'b']);
    expect(model.chats, contains(b));
    expect(model.chats, isNot(contains(a)));
  });

  test('an interrupted undo can resume without toggling successes twice',
      () async {
    final changed = await model.changeChatHistory([a, b], action: archive);
    bool stop = false;
    final done = await model.undoChatArchive(changed,
        shouldStop: () => stop, onProgress: (i, n) => stop = i == 1);
    expect(done, {'a'});
    expect(model.canUndoChatArchive, isTrue);
    expect(await model.undoChatArchive(changed), {'b'});
    expect(source.toggled, ['a', 'b', 'a', 'b']);
    expect(model.canUndoChatArchive, isFalse);
  });

  test('retry verifies a timeout that may have committed on the server',
      () async {
    source.failures.add('a');
    expect(await model.changeChatHistory([a], action: archive), isEmpty);
    source.failures.clear();
    source.archive = [a];
    expect(await model.changeChatHistory([a], action: archive), {'a'});
    expect(source.toggled, ['a']);
    expect(model.chats, [b, c]);
    await model.showArchivedChats();
    source.failures.add('a');
    expect(await model.changeChatHistory([a], action: restore), isEmpty);
    source.failures.clear();
    source.archive.clear();
    expect(await model.changeChatHistory([a], action: restore), {'a'});
    expect(source.toggled, ['a', 'a']);
    expect(model.filteredChats, isEmpty);
    expect(model.chats, contains(a));
    expect(model.canUndoChatArchive, isFalse);
  });

  test('reject malformed and unrelated archive responses before changing rows',
      () async {
    source.archiveResponse = b;
    expect(await model.changeChatHistory([a], action: archive), isEmpty);
    expect(model.chats, [a, b, c]);
    expect(model.canUndoChatArchive, isFalse);
    source.archive = [other];
    await model.showArchivedChats();
    source.archiveResponse = Chat(id: '', title: 'Missing ID');
    expect(await model.changeChatHistory([other], action: restore), isEmpty);
    expect(model.filteredChats, [other]);
    expect(source.recentReads, 0);
    expect(model.activeError, isNotNull);
  });

  test('an older restore refresh cannot append its fallback over a newer page',
      () async {
    source.archive = [other];
    await model.showArchivedChats();
    final page = source.nextRecent = Completer<List<Chat>>();
    final restoring = model.changeChatHistory([other], action: restore);
    await Future<void>.delayed(Duration.zero);
    expect(source.recentReads, 1);
    source.recent = [c];
    await model.fetchChats();
    page.complete([other, a]);
    expect(await restoring, {'other'});
    expect(model.chats, [c]);
    expect(model.filteredChats, isEmpty);
  });

  test('logout while reloading after restore never appends a previous title',
      () async {
    source.archive = [other];
    await model.showArchivedChats();
    final folders = source.nextFolders = Completer<List<ChatFolder>>();
    final restoring = model.changeChatHistory([other], action: restore);
    await Future<void>.delayed(Duration.zero);
    expect(source.nextFolders, isNull);
    await model.clearChatStateOnLogout();
    model
      ..isLoggedIn = true
      ..user = User(id: 'new', email: 'new@example.test')
      ..chats = [c];
    folders.complete([folder]);
    expect(await restoring, isEmpty);
    expect(model.chats, [c]);
    expect(model.chatFolders, isEmpty);
    expect(model.activeError, isNull);
  });

  test('logout discards pending deletes and undo, even for reused IDs',
      () async {
    await model.archiveChat(c);
    final pending = source.nextDelete = Completer<void>();
    final request = model.changeChatHistory([a, b], action: delete);
    await model.clearChatStateOnLogout();
    model
      ..isLoggedIn = true
      ..user = User(id: 'new', email: 'new@example.test')
      ..chats = [a, b, c];
    await model.chatCollections.setFavorites(['a'], true);
    pending.complete();
    expect(await request, isEmpty);
    expect(source.deleted, ['a']);
    expect(model.chats, [a, b, c]);
    expect(model.chatCollections.isFavorite('a'), isTrue);
    expect(await model.undoChatArchive({'c'}), isEmpty);
    expect(source.archiveReads, 0);
  });
}
