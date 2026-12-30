import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';

typedef BackupChatMetadata = ({
  Object session,
  int revision,
  String? folder,
  bool pinned,
  bool archived,
});

/// Queries every history source independently of the sidebar's loaded pages.
/// Metadata is owned only by the returned rows, never by ID or by UI rows.
class ChatBackupDiscovery {
  final _metadata = Expando<BackupChatMetadata>();

  BackupChatMetadata? metadataFor(Chat chat) => _metadata[chat];

  Future<List<Chat>?> discover({
    required ChatUseCase source,
    required Object session,
    required int revision,
    required int pageSize,
    required bool includeArchived,
    required bool Function() isCurrent,
    required void Function(int count) onProgress,
  }) async {
    final rows = <String, Chat>{};
    final folders = <String, String>{};
    final pinned = <String>{};
    final archived = <String>{};
    final confirmed = <String>{};
    int count() => rows.length - (includeArchived ? 0 : archived.length);

    void add(List<Chat> items, {String? folder, bool preview = false}) {
      final previous = count();
      for (final item in items) {
        if (item.id.trim().isEmpty) throw const FormatException();
        // A stale folder preview cannot supersede an explicit status from
        // the recent, pinned or full folder endpoint.
        if (item.archived != null &&
            (!preview || !confirmed.contains(item.id))) {
          if (!preview) confirmed.add(item.id);
          if (item.archived!) {
            archived.add(item.id);
          } else {
            archived.remove(item.id);
          }
        }
        final row = rows.putIfAbsent(
          item.id,
          () => Chat(
            id: item.id,
            title: item.title,
            createdAt: item.createdAt,
            updatedAt: item.updatedAt,
          ),
        );
        if (row.title.isEmpty) row.title = item.title;
        if (row.createdAt == 0) row.createdAt = item.createdAt;
        if (row.updatedAt == 0) row.updatedAt = item.updatedAt;
        if (item.folderId?.isNotEmpty == true) {
          row.folderId = item.folderId;
        } else {
          row.folderId ??= folder;
        }
      }
      if (count() != previous) onProgress(count());
    }

    try {
      if (!isCurrent()) return null;
      for (var page = 1;; page++) {
        final items = await source.fetchChats(page: page);
        if (!isCurrent()) return null;
        final previous = rows.length;
        add(items);
        // Some servers ignore page and return the same full set forever.
        if (items.length < pageSize) break;
        if (rows.length == previous || !isCurrent()) return null;
      }
      if (!isCurrent()) return null;
      final pins = await source.fetchPinnedChats();
      if (!isCurrent()) return null;
      pinned.addAll(pins.map((row) => row.id));
      add(pins);

      if (!isCurrent()) return null;
      final summaries = await source.fetchFolders();
      if (!isCurrent()) return null;
      for (final folder in summaries) {
        if (folder.id.trim().isEmpty) return null;
        folders[folder.id] = folder.name;
        add(folder.chats, folder: folder.id, preview: true);
        if (!isCurrent()) return null;
      }
      // Folder summaries can be previews and may omit older conversations.
      for (final id in folders.keys) {
        final members = await source.fetchChatsByFolder(id);
        if (!isCurrent()) return null;
        add(members, folder: id);
        if (!isCurrent()) return null;
      }
      if (includeArchived) {
        final archive = await source.fetchArchivedChats();
        if (!isCurrent()) return null;
        add(archive);
        archived.addAll(archive.map((row) => row.id));
        if (!isCurrent()) return null;
      }
    } catch (_) {
      // An incomplete list must not be presented as a complete backup.
      return null;
    }
    // Apply exclusions only after fetching all pages. A page containing
    // archived summaries still counts towards the server's page size.
    if (!includeArchived) rows.removeWhere((id, _) => archived.contains(id));
    for (final chat in rows.values) {
      _metadata[chat] = (
        session: session,
        revision: revision,
        folder: folders[chat.folderId],
        pinned: pinned.contains(chat.id),
        archived: archived.contains(chat.id),
      );
    }
    return rows.values.toList(growable: false);
  }
}
