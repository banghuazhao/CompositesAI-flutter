import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_folder.dart';

/// One searchable row per conversation, with membership even for summaries
/// that omit folderId and only occur in the nested folder response.
class ChatHistoryIndex {
  ChatHistoryIndex(
      Iterable<Chat> pinned, Iterable<Chat> chats, List<ChatFolder> folders,
      {required this.membership}) {
    for (final folder in folders) {
      _folders[folder.id] = folder.name;
    }
    for (final chat in pinned
        .followedBy(chats)
        .followedBy(folders.expand((f) => f.chats))) {
      if (chat.id.isNotEmpty) byId.putIfAbsent(chat.id, () => chat);
    }
  }

  final byId = <String, Chat>{};
  final Map<String, String> membership;
  final _folders = <String, String>{};

  String? folderOf(Chat chat) => _folders[membership[chat.id]];
}

/// Space-separated terms are literal and may occur in any order. Keep exact
/// titles and phrases ahead of scattered terms and folder-only matches.
class ChatHistoryQuery {
  ChatHistoryQuery(String input)
      : _phrase = input.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  final String _phrase;
  late final _terms = _phrase.split(' ').toSet().toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  bool get isEmpty => _phrase.isEmpty;

  late final RegExp? highlight = isEmpty
      ? null
      : RegExp(
          _terms.map(RegExp.escape).join('|'),
          caseSensitive: false,
          unicode: true,
        );

  bool matchesTitle(String title) =>
      isEmpty || _terms.every(title.toLowerCase().contains);

  List<Chat> search(
    Iterable<Chat> source, {
    String? Function(Chat)? folderOf,
    List<String> Function(String)? labelsFor,
  }) {
    if (isEmpty) return source.toList();
    final buckets = List.generate(4, (_) => <Chat>[]);
    for (final chat in source) {
      final title = chat.title.trim().toLowerCase();
      if (title == _phrase) {
        buckets[0].add(chat);
      } else if (title.contains(_phrase)) {
        buckets[1].add(chat);
      } else if (_terms.every(title.contains)) {
        buckets[2].add(chat);
      } else {
        final folder = folderOf?.call(chat)?.toLowerCase() ?? '';
        final labels =
            labelsFor?.call(chat.id).map((name) => name.toLowerCase());
        if (_terms.every((term) =>
            title.contains(term) ||
            folder.contains(term) ||
            labels?.any((name) => name.contains(term)) == true)) {
          buckets[3].add(chat);
        }
      }
    }
    return buckets.expand((bucket) => bucket).toList();
  }
}
