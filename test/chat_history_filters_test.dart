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
  List<ChatFolder> folders = [];
  Completer<List<Chat>>? pendingFolder;
  Completer<List<Chat>>? pendingArchive;
  Completer<Chat>? pendingRestore;
  int toggles = 0;
  int mainLoads = 0;

  @override
  Future<List<Chat>> fetchChats({int? page}) async {
    mainLoads++;
    return List.of(recent);
  }

  @override
  Future<List<Chat>> fetchPinnedChats() async => List.of(pinned);

  @override
  Future<List<ChatFolder>> fetchFolders() async => folders;

  @override
  Future<List<Chat>> fetchChatsByFolder(String folderId) =>
      pendingFolder?.future ??
      Future.value(
          folders.singleWhere((folder) => folder.id == folderId).chats);

  @override
  Future<List<Chat>> fetchArchivedChats() =>
      pendingArchive?.future ?? Future.value(List<Chat>.unmodifiable(archived));

  @override
  Future<Chat> archiveChat(Chat chat) {
    toggles++;
    return pendingRestore?.future ?? Future.value(chat);
  }

  @override
  Future<Chat> updateChatTitle(Chat chat, String title) async =>
      Chat(id: chat.id, title: title, folderId: chat.folderId);

  @override
  Future<Chat> updateChatFolder(Chat chat, String? folderId) async =>
      Chat(id: chat.id, title: chat.title, folderId: folderId);

  @override
  Future<void> deleteChat(Chat chat) async {}
}

ChatFolder _folder(List<Chat> rows) =>
    ChatFolder(id: 'folder', name: 'Materials', chats: List.unmodifiable(rows));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final carbon = Chat(id: 'carbon', title: 'Carbon test');
  final glass = Chat(id: 'glass', title: 'Glass test');
  final resin = Chat(id: 'resin', title: 'Resin test');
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

  test('search includes each available title once and excludes archive results',
      () async {
    source.archived = [resin];
    model.chats = [carbon];
    model.pinnedChats = [carbon];
    model.chatFolders = [
      _folder([glass])
    ];
    await model.showArchivedChats();
    await model.searchChatHistory(' TEST ');
    expect(model.filteredChats, [carbon, glass]);

    source.recent = [glass];
    await model.refreshChatHistory();
    expect(model.filteredChats, [glass]);
    expect(model.chatSearchQuery, 'TEST');
  });

  test('rename and delete update folder summaries and active title matches',
      () async {
    model.chatFolders = [
      _folder([glass])
    ];
    await model.searchChatHistory('carbon');
    await model.updateChatTitle(glass, 'Carbon fiber');
    final renamed = model.filteredChats.single;
    expect(renamed.title, 'Carbon fiber');
    expect(model.chatFolders.single.chats, [renamed]);

    await model.updateChatTitle(renamed, 'Other');
    expect(model.filteredChats, isEmpty);
    await model.searchChatHistory('other');
    await model.deleteChat(model.filteredChats.single);
    expect(model.filteredChats, isEmpty);
    expect(model.chatFolders.single.chats, isEmpty);
  });

  test('refresh reloads only the active folder or archive', () async {
    source.folders = [
      _folder([carbon])
    ];
    await model.filterChatsByFolder(source.folders.single);
    source.folders = [
      _folder([glass])
    ];
    await model.refreshChatHistory();
    expect(model.filteredChats, [glass]);
    expect(model.selectedChatFolder?.chats, [glass]);
    expect(model.chatFolders.single.chats, [glass]);
    await model.showArchivedChats();
    source.archived = [resin];
    await model.refreshChatHistory();
    expect(model.filteredChats, [resin]);
    expect(source.mainLoads, 0);
  });

  test('moving a pinned row updates search, folder and recent membership',
      () async {
    model.chats = [resin];
    model.pinnedChats = [carbon];
    await model.searchChatHistory('carbon');
    source.folders = [
      _folder([carbon])
    ];
    await model.moveChatToFolder(carbon, 'folder');
    expect(model.pinnedChats, isEmpty);
    expect(model.chats, [resin]);
    expect(model.filteredChats, [carbon]);
    await model.filterChatsByFolder(source.folders.single);
    source.folders = [_folder([])];
    await model.moveChatToFolder(carbon, null);
    expect(model.filteredChats, isEmpty);
    expect(model.selectedChatFolder?.chats, isEmpty);
    expect(model.chats.map((chat) => chat.id), ['carbon', 'resin']);
  });

  test('clear cancels a loading filter and rejects late results', () async {
    final pending = source.pendingFolder = Completer<List<Chat>>();
    final request = model.filterChatsByFolder(_folder([]));
    expect(model.isLoadingChatFilters, isTrue);
    model.clearChatFilters();
    expect(model.isLoadingChatFilters, isFalse);
    pending.complete([carbon]);
    await request;
    expect(model.hasActiveChatFilter, isFalse);
    expect(model.filteredChats, isEmpty);
  });

  test('restore keeps the open conversation and draft and rejects repeat taps',
      () async {
    source.archived = [carbon, glass];
    await model.showArchivedChats();
    model.selectedChat = carbon;
    model.composerTextController.text = 'Unsent draft';
    final revision = model.chatSelectionRevision;
    final pending = source.pendingRestore = Completer<Chat>();
    final restore = model.restoreChat(carbon);
    await model.restoreChat(carbon);
    source.pinned = [carbon];
    pending.complete(carbon);
    await restore;
    await model.restoreChat(carbon);
    expect(source.toggles, 1);
    expect(model.showingArchivedChats, isTrue);
    expect(model.archivedChats, [glass]);
    expect(model.filteredChats, [glass]);
    expect(model.pinnedChats, [carbon]);
    expect(model.selectedChat, same(carbon));
    expect(model.chatSelectionRevision, revision);
    expect(model.composerTextController.text, 'Unsent draft');
  });

  test('restore from a stale archive row cannot toggle a chat', () async {
    source.archived = [carbon];
    await model.showArchivedChats();
    source.archived = [Chat(id: carbon.id, title: 'New snapshot')];
    await model.refreshChatHistory();
    await model.restoreChat(carbon);
    model.clearChatFilters();
    await model.restoreChat(source.archived.single);
    expect(source.toggles, 0);
  });

  test('leaving the archive while restoring preserves the new search',
      () async {
    source.archived = [carbon];
    await model.showArchivedChats();
    final pending = source.pendingRestore = Completer<Chat>();
    final restore = model.restoreChat(carbon);
    await model.searchChatHistory('glass');
    source.recent = [carbon, glass];
    pending.complete(carbon);
    await restore;
    expect(model.chatSearchQuery, 'glass');
    expect(model.filteredChats, [glass]);
  });

  test('an older refresh cannot reinsert a restored archive row', () async {
    source.archived = [carbon];
    await model.showArchivedChats();
    final pending = source.pendingRestore = Completer<Chat>();
    final restore = model.restoreChat(carbon);
    final stale = source.pendingArchive = Completer<List<Chat>>();
    final refresh = model.refreshChatHistory();
    source.pendingArchive = null;
    source.archived = [];
    pending.complete(carbon);
    await restore;
    stale.complete([carbon]);
    await refresh;
    expect(model.filteredChats, isEmpty);
    expect(model.archivedChats, isEmpty);
  });

  test('restore failure retains the row and allows another attempt', () async {
    source.archived = [glass];
    await model.showArchivedChats();
    final pending = source.pendingRestore = Completer<Chat>();
    final restore = model.restoreChat(glass);
    pending.completeError(StateError('failed'));
    await restore;
    expect(model.filteredChats, [glass]);
    expect(model.activeError, isNotNull);
    source.pendingRestore = null;
    await model.restoreChat(glass);
    expect(model.filteredChats, isEmpty);
    expect(source.toggles, 2);
  });

  test('a late restore cannot fetch history for another account', () async {
    source.archived = [carbon];
    await model.showArchivedChats();
    final pending = source.pendingRestore = Completer<Chat>();
    final restore = model.restoreChat(carbon);
    await model.clearChatStateOnLogout();
    pending.complete(carbon);
    await restore;
    expect(source.mainLoads, 0);
    expect(model.filteredChats, isEmpty);
    expect(model.archivedChats, isEmpty);
    expect(model.activeError, isNull);
  });
}
