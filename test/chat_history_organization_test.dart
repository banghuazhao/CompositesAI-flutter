import 'dart:async';

import 'package:domain/auth/entities/user.dart';
import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_folder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';

class _History extends Fake implements ChatUseCase {
  final pages = <int, List<Chat>>{};
  final reads = <int>[];
  final pins = <String>[];
  final moves = <(String, String?)>[];
  final archives = <String>[];
  final names = <String>[];
  final failures = <String>{};
  List<Chat> pinned = [];
  List<ChatFolder> folders = [];
  List<Chat> folderRows = [];
  int pinnedReads = 0;
  int folderReads = 0;
  bool failRead = false;
  Completer<Chat>? nextWrite;
  Completer<ChatFolder>? nextCreation;
  Completer<List<ChatFolder>>? nextFolders;

  @override
  Future<List<Chat>> fetchChats({int? page}) async {
    reads.add(page!);
    if (failRead) throw StateError('offline');
    return List.unmodifiable(pages[page] ?? const []);
  }

  @override
  Future<List<Chat>> fetchPinnedChats() async {
    pinnedReads++;
    if (failRead) throw StateError('offline');
    return List.unmodifiable(pinned);
  }

  @override
  Future<List<ChatFolder>> fetchFolders() {
    folderReads++;
    final pending = nextFolders;
    nextFolders = null;
    return pending?.future ?? Future.value(folders);
  }

  @override
  Future<List<Chat>> fetchChatsByFolder(String folderId) async => folderRows;

  @override
  Future<ChatFolder> createFolder(String name) {
    names.add(name);
    return nextCreation?.future ??
        Future.value(ChatFolder(id: 'new', name: name));
  }

  Future<Chat> _write(Chat chat) {
    final pending = nextWrite;
    nextWrite = null;
    if (failures.contains(chat.id)) return Future.error(StateError('offline'));
    return pending?.future ?? Future.value(chat);
  }

  @override
  Future<Chat> togglePin(Chat chat) {
    pins.add(chat.id);
    return _write(chat);
  }

  @override
  Future<Chat> archiveChat(Chat chat) {
    archives.add(chat.id);
    return _write(chat);
  }

  @override
  Future<Chat> updateChatFolder(Chat chat, String? folderId) async {
    moves.add((chat.id, folderId));
    final updated = await _write(chat);
    updated.folderId = folderId;
    return updated;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Chat a, b, c;
  late _History source;
  late ChatViewModel model;
  const lab = ChatFolder(id: 'lab', name: 'Lab');

  setUp(() {
    a = Chat(id: 'a', title: 'Carbon study');
    b = Chat(id: 'b', title: 'Glass study');
    c = Chat(id: 'c', title: 'Resin study');
    source = _History();
    model = ChatViewModel(
      chatUseCase: source,
      authUseCase: MockAuthUseCase(),
      userUserCase: MockUserUseCase(),
    )
      ..isLoggedIn = true
      ..user = User(id: 'owner', email: 'a@example.test')
      ..chats = [a, b, c];
  });
  tearDown(() => model.dispose());

  test('mixed pins skip unchanged, duplicate and stale rows and refresh once',
      () async {
    model.pinnedChats = [a];
    model.selectedChat = b;
    model.composerTextController.text = 'Keep draft';
    await model.searchChatHistory('study');
    final stale = Chat(id: 'c', title: 'Old version');
    source.pages[1] = [c];
    source.pinned = [a, b];
    source.failures.add('c');
    final changed =
        await model.setChatsPinned([a, stale, b, c, b], pinned: true);
    expect(changed, {'b'});
    expect(source.pins, ['b', 'c']);
    expect(source.reads, [1]);
    expect(source.pinnedReads, 1);
    expect(model.pinnedChats, [a, b]);
    expect(model.chats, [c]);
    expect(model.filteredChats, [a, b, c]);
    expect(model.activeError, isNotNull);
    expect(model.selectedChat, b);
    expect(model.composerTextController.text, 'Keep draft');

    source.pinned = [];
    source.pages[1] = [a, b, c];
    expect(await model.setChatsPinned([a, b, c], pinned: false), {'a', 'b'});
    expect(source.pins, ['b', 'c', 'a', 'b']);
    expect(source.reads, [1, 1]);
    expect(source.pinnedReads, 2);
    expect(model.pinnedChats, isEmpty);
  });

  test('pinning from a later page retains the other loaded search results',
      () async {
    List<Chat> page(String prefix) => List.generate(
        ChatViewModel.chatListPageSize,
        (index) => Chat(id: '$prefix-$index', title: '$prefix sample $index'));
    source.pages[1] = page('recent');
    final older = source.pages[2] = page('older');
    await model.fetchChats();
    await model.loadMoreChats();
    await model.searchChatHistory('older');
    source.pinned = [older.first];
    expect(await model.setChatsPinned([older.first], pinned: true),
        {older.first.id});
    expect(source.reads, [1, 2, 1]);
    expect(model.filteredChats, older);
    expect(model.chats, contains(older.last));
    expect(model.chats, isNot(contains(older.first)));
    expect(model.canSearchOlderChats, isTrue);
    source.pages[2] = [...older.skip(1), a];
    await model.searchOlderChats();
    expect(model.chats, contains(a));
    expect(model.chats.where((row) => row.id == older.last.id), hasLength(1));
  });

  test('a successful toggle survives a failed read without a second toggle',
      () async {
    source.failRead = true;
    expect(await model.setChatsPinned([a], pinned: true), {'a'});
    expect(model.pinnedChats, [a]);
    expect(model.chats, [b, c]);
    expect(await model.setChatsPinned([a], pinned: true), isEmpty);
    expect(source.pins, ['a']);
    expect(model.isOrganizingChat(a.id), isFalse);
  });

  test('pin, archive and move reserve queued IDs across commands', () async {
    model.chatFolders = [lab];
    final pending = source.nextWrite = Completer<Chat>();
    final request = model.moveChatsToFolder([a, b], lab.id);
    expect(model.isOrganizingChat(a.id), isTrue);
    expect(model.isOrganizingChat(b.id), isTrue);
    await model.togglePin(b);
    await model.archiveChat(a);
    expect(await model.moveChatsToFolder([b], lab.id), isEmpty);
    expect(source.pins, isEmpty);
    expect(source.archives, isEmpty);
    pending.complete(Chat(id: a.id, title: a.title));
    expect(await request, {'a', 'b'});
    expect(source.moves, [('a', 'lab'), ('b', 'lab')]);
    expect(model.isOrganizingChat(b.id), isFalse);
    final row = model.historyIndex.byId[b.id]!;
    final archive = source.nextWrite = Completer<Chat>();
    final archiving = model.archiveChat(row);
    expect(await model.moveChatsToFolder([row], null), isEmpty);
    expect(await model.setChatsPinned([row], pinned: true), isEmpty);
    archive.complete(row);
    await archiving;
    expect(model.isOrganizingChat(b.id), isFalse);
  });

  test(
      'moves respect partial failures and nested membership even if previews lag',
      () async {
    final old = ChatFolder(id: 'old', name: 'Old', chats: [b, c]);
    final dest = ChatFolder(id: 'lab', name: 'Lab', chats: [a]);
    model.chats = [];
    model.pinnedChats = [a, b, c];
    model.chatFolders = [old, dest];
    model.selectedChat = b;
    model.composerTextController.text = 'Unsent';
    source.folders = [old, dest];
    source.failures.add('c');
    expect(await model.moveChatsToFolder([a, b, b, c], 'lab'), {'b'});
    expect(source.moves, [('b', 'lab'), ('c', 'lab')]);
    expect(source.folderReads, 1);
    expect(source.reads, isEmpty);
    expect(model.pinnedChats, [a, c]);
    expect(model.chatFolders.first.chats, [c]);
    expect(model.chatFolders.last.chats.map((chat) => chat.id),
        unorderedEquals(['a', 'b']));
    expect(model.selectedChat!.folderId, 'lab');
    expect(model.composerTextController.text, 'Unsent');
    await model.searchChatHistory('glass lab');
    expect(model.filteredChats.single.id, 'b');
    expect(model.activeError, isNotNull);
  });

  test('unfile uses active folder membership and never restores stale previews',
      () async {
    model.chats = [c];
    source.folderRows = [a, b];
    source.folders = [
      ChatFolder(id: 'lab', name: 'Lab', chats: [a, b])
    ];
    await model.filterChatsByFolder(lab);
    expect(model.chatFolderId(a), 'lab');
    expect(await model.moveChatsToFolder([a, c], null), {'a'});
    expect(model.filteredChats, [b]);
    expect(model.selectedChatFolder!.chats, [b]);
    expect(model.chats.map((row) => row.id), ['a', 'c']);
    expect(model.chats.first.folderId, isNull);
  });

  test('unavailable destinations and redundant moves do not unpin', () async {
    model.pinnedChats = [Chat(id: 'a', title: 'Pinned summary')];
    a.folderId = 'lab';
    model.chatFolders = [lab];
    expect(model.chatFolderId(model.pinnedChats.single), 'lab');
    expect(model.historyIndex.folderOf(model.pinnedChats.single), 'Lab');
    await model.searchChatHistory('Pinned Lab');
    expect(model.filteredChats, [model.pinnedChats.single]);
    model.clearChatFilters();
    expect(await model.moveChatsToFolder(model.pinnedChats, 'lab'), isEmpty);
    expect(await model.moveChatsToFolder([a], 'missing'), isEmpty);
    expect(await model.moveChatsToFolder([b], null), isEmpty);
    expect(source.moves, isEmpty);
    expect(model.pinnedChats, hasLength(1));
  });

  test('new folder survives an earlier read and a missing post-move preview',
      () async {
    final stale = source.nextFolders = Completer<List<ChatFolder>>();
    final oldLoad = model.refreshChatOrganization();
    final folder = await model.createChatFolder('  Materials  ');
    expect(model.chatFolders.single, folder);
    expect(source.names, ['Materials']);
    stale.complete([]);
    await oldLoad;
    expect(model.chatFolders.single, folder);
    expect(await model.moveChatsToFolder([a, b], folder!.id), {'a', 'b'});
    expect(model.chatFolders.single.chats.map((row) => row.id), ['a', 'b']);
    expect(model.chats, [c]);
    await model.searchChatHistory('materials');
    expect(model.filteredChats, hasLength(2));
  });

  test('a folder preview without rows cannot drop a previous successful move',
      () async {
    model.chatFolders = [lab];
    source.folders = [lab];
    expect(await model.moveChatsToFolder([a], lab.id), {'a'});
    expect(await model.moveChatsToFolder([b], lab.id), {'b'});
    expect(model.chatFolderMembership, {'a': 'lab', 'b': 'lab'});
    expect(model.historyIndex.byId.keys, unorderedEquals(['a', 'b', 'c']));
    expect(source.folderReads, 2);
  });

  test(
      'changing the query rechecks queued rows and leaves the new search intact',
      () async {
    model.chatFolders = [lab];
    final pending = source.nextWrite = Completer<Chat>();
    final moving = model.moveChatsToFolder([a, b], lab.id);
    await model.searchChatHistory('Resin');
    pending.complete(Chat(id: a.id, title: a.title));
    expect(await moving, {'a'});
    expect(model.filteredChats, [c]);
    expect(source.moves, [('a', lab.id)]);
    expect(model.chatFolderMembership, {'a': 'lab'});
    expect(model.isOrganizingChat('b'), isFalse);
  });

  test('blank, duplicate and malformed creation responses are safe', () async {
    expect(await model.createChatFolder(' '), isNull);
    final pending = source.nextCreation = Completer<ChatFolder>();
    final creation = model.createChatFolder('Lab');
    expect(await model.createChatFolder(' lab '), isNull);
    pending.complete(const ChatFolder(id: '', name: 'Lab'));
    expect(await creation, isNull);
    expect(source.names, ['Lab']);
    expect(model.chatFolders, isEmpty);
    expect(model.activeError, isNotNull);
    source.nextCreation = null;
    expect(await model.createChatFolder('Lab'), isNotNull);
  });

  test('late movement and creation cannot affect an account with reused IDs',
      () async {
    model.chatFolders = [lab];
    final pending = source.nextWrite = Completer<Chat>();
    final moving = model.moveChatsToFolder([a, b], lab.id);
    final creating = source.nextCreation = Completer<ChatFolder>();
    final folder = model.createChatFolder('Previous account');
    await model.clearChatStateOnLogout();
    model
      ..isLoggedIn = true
      ..user = User(id: 'next', email: 'b@example.test')
      ..chats = [a];
    expect(model.isOrganizingChat(a.id), isFalse);
    pending.complete(Chat(id: a.id, title: a.title));
    creating.complete(lab);
    expect(await moving, isEmpty);
    expect(await folder, isNull);
    expect(source.moves, [('a', 'lab')]);
    expect(source.folderReads, 0);
    expect(model.chatFolders, isEmpty);
    expect(model.chats.single.folderId, isNull);
  });
}
