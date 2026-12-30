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
  List<Chat> recent = [];
  List<Chat> pinned = [];
  List<Chat> archived = [];
  List<Chat> folder = [];
  final toggled = <String>[];
  final failures = <String>{};
  Completer<Chat>? nextToggle;
  Completer<Chat>? nextPin;
  Completer<List<Chat>>? nextPage;
  Completer<List<Chat>>? nextPinned;
  int pinRequests = 0;
  int mainLoads = 0;
  int folderLoads = 0;
  int pinnedLoads = 0;

  @override
  Future<List<Chat>> fetchChats({int? page}) {
    mainLoads++;
    final pending = nextPage;
    nextPage = null;
    return pending?.future ?? Future.value(List.of(recent));
  }

  @override
  Future<List<Chat>> fetchPinnedChats() {
    pinnedLoads++;
    final pending = nextPinned;
    nextPinned = null;
    return pending?.future ?? Future.value(List.of(pinned));
  }

  @override
  Future<List<ChatFolder>> fetchFolders() async {
    folderLoads++;
    return [ChatFolder(id: 'f', name: 'Folder', chats: folder)];
  }

  @override
  Future<List<Chat>> fetchChatsByFolder(String folderId) async => folder;

  @override
  Future<List<Chat>> fetchArchivedChats() async => List.unmodifiable(archived);

  @override
  Future<Chat> archiveChat(Chat chat) {
    toggled.add(chat.id);
    if (failures.contains(chat.id)) return Future.error(StateError('offline'));
    final pending = nextToggle;
    nextToggle = null;
    return pending?.future ?? Future.value(chat);
  }

  @override
  Future<Chat> togglePin(Chat chat) {
    pinRequests++;
    final pending = nextPin;
    nextPin = null;
    return pending?.future ?? Future.value(chat);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final a = Chat(id: 'a', title: 'Carbon test');
  final b = Chat(id: 'b', title: 'Glass test');
  final c = Chat(id: 'c', title: 'Fiber test');
  late _History source;
  late ChatViewModel model;

  setUp(() {
    source = _History();
    model = ChatViewModel(
      chatUseCase: source,
      authUseCase: MockAuthUseCase(),
      userUserCase: MockUserUseCase(),
    )
      ..isLoggedIn = true
      ..user = User(id: 'a', email: 'a@example.test');
  });
  tearDown(() => model.dispose());

  test('archive updates all sources and keeps drafts after partial failure',
      () async {
    model.chats = List.unmodifiable([a, b]);
    model.pinnedChats = [a];
    model.chatFolders = [
      ChatFolder(id: 'f', name: 'Materials', chats: List.unmodifiable([b, c])),
    ];
    model.composerTextController.text = 'New draft';
    model.selectedChat = a;
    model.composerTextController.text = 'My draft';
    await model.searchChatHistory('test');
    source.failures.add('b');
    final count = await model.setChatsArchived([a, b, c, a], archived: true);
    expect(count, 2);
    expect(source.toggled, ['a', 'b', 'c']);
    expect(source.mainLoads, 0);
    expect(model.selectedChat, isNull);
    expect(model.composerTextController.text, 'New draft');
    expect(model.hasDraft('a'), isTrue);
    expect(model.chatSearchQuery, 'test');
    expect(model.chats, [b]);
    expect(model.pinnedChats, isEmpty);
    expect(model.filteredChats, [b]);
    expect(model.chatFolders.single.chats, [b]);
    expect(model.activeError, isNotNull);
    source.failures.clear();
    await model.archiveChat(b);
    expect(model.filteredChats, isEmpty);
  });

  test('restore reloads history just once and keeps the selected chat open',
      () async {
    source.archived = [a, b, c];
    source.pinned = [a];
    source.folder = [c];
    source.failures.add('b');
    await model.showArchivedChats();
    model.selectedChat = a;
    model.composerTextController.text = 'Draft';
    final revision = model.chatSelectionRevision;
    final count =
        await model.setChatsArchived(model.filteredChats, archived: false);
    expect(count, 2);
    expect(source.toggled, ['a', 'b', 'c']);
    expect(
        (source.mainLoads, source.pinnedLoads, source.folderLoads), (1, 1, 1));
    expect(model.pinnedChats, [a]);
    expect(model.chatFolders.single.chats, [c]);
    expect(model.archivedChats, [b]);
    expect(model.filteredChats, [b]);
    expect(model.showingArchivedChats, isTrue);
    expect(model.selectedChat, same(a));
    expect(model.chatSelectionRevision, revision);
    expect(model.composerTextController.text, 'Draft');
  });

  for (final archive in [true, false]) {
    test('batch reserves queued IDs against other toggles (archive=$archive)',
        () async {
      if (archive) {
        model.chats = [a, b];
      } else {
        source.archived = [a, b];
        await model.showArchivedChats();
      }
      final pending = source.nextToggle = Completer<Chat>();
      final action = model.setChatsArchived([a, b], archived: archive);
      final repeat = await model.setChatsArchived([b, a], archived: archive);
      if (archive) {
        await model.archiveChat(b);
      } else {
        await model.restoreChat(b);
      }
      expect(repeat, 0);
      expect(source.toggled, ['a']);
      pending.complete(a);
      expect(await action, 2);
      expect(await model.setChatsArchived([a, b], archived: archive), 0);
      expect(source.toggled, ['a', 'b']);
    });

    test('stale snapshots and tab mismatches never toggle (archive=$archive)',
        () async {
      final stale = Chat(id: 'a', title: 'Older title');
      if (archive) {
        model.chats = [a, b];
      } else {
        source.archived = [a, b];
        await model.showArchivedChats();
      }
      expect(await model.setChatsArchived([a], archived: !archive), 0);
      final pending = source.nextToggle = Completer<Chat>();
      final action = model.setChatsArchived([stale, a, b], archived: archive);
      final fresh = Chat(id: 'b', title: 'New title');
      if (archive) {
        model.chats = [fresh];
      } else {
        source.archived = [fresh];
        await model.showArchivedChats();
      }
      pending.complete(a);
      expect(await action, 1);
      expect(source.toggled, ['a']);
      expect(archive ? model.chats : model.filteredChats, [fresh]);
    });
  }

  test('archive supports members loaded from the active folder only', () async {
    source.folder = [a, b];
    model.chats = [c];
    await model.filterChatsByFolder(const ChatFolder(id: 'f', name: 'Folder'));
    expect(await model.setChatsArchived([a, c], archived: true), 1);
    expect(source.toggled, ['a']);
    expect(model.filteredChats, [b]);
    expect(model.selectedChatFolder?.id, 'f');
    expect(model.chats, [c]);
  });

  test('changing the search during a batch respects the new view', () async {
    model.chats = [a, b, c];
    final pending = source.nextToggle = Completer<Chat>();
    final batch = model.setChatsArchived([a, b], archived: true);
    await model.searchChatHistory('Fiber');
    pending.complete(a);
    expect(await batch, 1);
    expect(source.toggled, ['a']);
    expect(model.chatSearchQuery, 'Fiber');
    expect(model.filteredChats, [c]);
    expect(model.chats, [b, c]);
  });

  test('logout cancels remaining work and releases IDs for another session',
      () async {
    source.archived = [a, b];
    await model.showArchivedChats();
    final pending = source.nextToggle = Completer<Chat>();
    final batch = model.setChatsArchived([a, b], archived: false);
    await model.clearChatStateOnLogout();
    final other = Chat(id: 'a', title: 'Another account');
    model
      ..isLoggedIn = true
      ..user = User(id: 'b', email: 'b@example.test')
      ..chats = [other, c];
    expect(await model.setChatsArchived([other], archived: true), 1);
    pending.complete(a);
    expect(await batch, 0);
    expect(source.toggled, ['a', 'a']);
    expect(model.chats, [c]);
    expect(source.mainLoads, 0);
    expect(model.activeError, isNull);
  });

  test('two pin taps do not reverse each other and failures release the guard',
      () async {
    model.chats = [a];
    final pending = source.nextPin = Completer<Chat>();
    final request = model.togglePin(a);
    await model.togglePin(a);
    expect(source.pinRequests, 1);
    pending.completeError(StateError('offline'));
    await request;
    source.pinned = [a];
    await model.togglePin(a);
    expect(source.pinRequests, 2);
    expect(model.pinnedChats, [a]);
  });

  test('a late first page cannot replace a newer background refresh', () async {
    final pending = source.nextPage = Completer<List<Chat>>();
    final refresh = model.fetchChats();
    expect(model.isLoadingChats, isTrue);
    source.recent = [b];
    source.pinned = [a];
    await model.togglePin(a);
    expect(model.isLoadingChats, isFalse);
    pending.complete([c]);
    await refresh;
    expect(model.chats, [b]);
    expect(model.pinnedChats, [a]);
    expect(source.pinnedLoads, 1);
  });

  test('stale pinned response cannot clear the latest loading state', () async {
    final pending = source.nextPinned = Completer<List<Chat>>();
    final first = model.fetchChats();
    await Future<void>.delayed(Duration.zero);
    expect(source.pinnedLoads, 1);
    final page = source.nextPage = Completer<List<Chat>>();
    final second = model.fetchChats();
    pending.complete([c]);
    await first;
    expect(model.isLoadingChats, isTrue);
    expect(model.pinnedChats, isEmpty);
    source.pinned = [a];
    page.complete([b]);
    await second;
    expect(model.chats, [b]);
    expect(model.pinnedChats, [a]);
    expect(model.isLoadingChats, isFalse);
  });
}
