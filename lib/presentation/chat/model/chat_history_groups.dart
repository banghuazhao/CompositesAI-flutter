import 'package:domain/chat/entities/chat.dart';

enum ChatHistoryPeriod {
  today,
  yesterday,
  previousWeek,
  previousMonth,
  earlier
}

/// Returns nonempty, newest-first sections without changing the source order.
/// The previous week covers 2–7 days ago and the previous month covers 8–30.
Map<ChatHistoryPeriod, List<Chat>> groupChatHistory(
  Iterable<Chat> chats, {
  DateTime? now,
}) {
  final local = (now ?? DateTime.now()).toLocal();
  // Construct calendar boundaries directly. A local day can be 23 or 25 hours.
  int midnight(int daysAgo) =>
      DateTime(local.year, local.month, local.day - daysAgo)
          .millisecondsSinceEpoch;
  final today = midnight(0);
  final yesterday = midnight(1);
  final week = midnight(7);
  final month = midnight(30);

  final ordered = [
    for (final (index, chat) in chats.indexed)
      (
        chat: chat,
        index: index,
        time: chatHistoryTimestamp(chat),
      ),
  ]..sort((a, b) {
      final byTime = b.time.compareTo(a.time);
      return byTime != 0 ? byTime : a.index.compareTo(b.index);
    });

  final groups = <ChatHistoryPeriod, List<Chat>>{};
  for (final entry in ordered) {
    final period = switch (entry.time) {
      0 => ChatHistoryPeriod.earlier,
      final t when t >= today => ChatHistoryPeriod.today,
      final t when t >= yesterday => ChatHistoryPeriod.yesterday,
      final t when t >= week => ChatHistoryPeriod.previousWeek,
      final t when t >= month => ChatHistoryPeriod.previousMonth,
      _ => ChatHistoryPeriod.earlier,
    };
    (groups[period] ??= []).add(entry.chat);
  }
  return groups;
}

int chatHistoryTimestamp(Chat chat) =>
    _millis(chat.updatedAt) ?? _millis(chat.createdAt) ?? 0;

int? _millis(int value) {
  if (value <= 0 || value > 8640000000000000) return null;
  // Server history uses Unix seconds. Local chat updates use milliseconds.
  return value < 100000000000 ? value * 1000 : value;
}
