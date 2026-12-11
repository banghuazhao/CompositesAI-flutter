import 'message.dart';

/// All saved turns and the currently selected path through them.
class ChatHistory {
  ChatHistory({
    required Iterable<Message> messages,
    required this.currentId,
    Map<String, String> preferredChildren = const {},
  })  : messagesById = Map.unmodifiable({
          for (final message in messages) message.id: message,
        }),
        preferredChildren = Map.unmodifiable(preferredChildren);

  /// Older conversations may contain only an ordered array of turns.
  factory ChatHistory.linear(List<Message> messages) {
    for (var index = 0; index < messages.length; index++) {
      messages[index]
        ..parentId = index == 0 ? null : messages[index - 1].id
        ..childrenIds = [
          if (index + 1 < messages.length) messages[index + 1].id,
        ];
    }
    return ChatHistory(messages: messages, currentId: messages.lastOrNull?.id);
  }

  final Map<String, Message> messagesById;
  final String? currentId;
  final Map<String, String> preferredChildren;

  List<Message> get activeMessages => pathTo(currentId);

  List<Message> pathTo(String? messageId) {
    final reversed = <Message>[];
    final visited = <String>{};
    var next = messageId;
    while (next != null && visited.add(next)) {
      final message = messagesById[next];
      if (message == null) break;
      reversed.add(message);
      next = message.parentId;
    }
    return reversed.reversed.toList();
  }
}
