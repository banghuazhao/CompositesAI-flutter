import 'package:domain/chat/entities/chat.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftcomp/presentation/chat/model/chat_history_groups.dart';

Chat _chat(String id, {int updated = 0, int created = 0}) =>
    Chat(id: id, title: id, updatedAt: updated, createdAt: created);

void main() {
  test('groups chats by local midnight across month and year boundaries', () {
    final now = DateTime(2026, 1, 3, 14);
    Chat daysAgo(int days) => _chat('$days',
        updated: DateTime(2026, 1, 3 - days).millisecondsSinceEpoch);
    final groups = groupChatHistory(
      [31, 8, 30, 7, 2, 1, 0].map(daysAgo),
      now: now.toUtc(),
    );
    expect(groups.keys, orderedEquals(ChatHistoryPeriod.values));
    expect(groups.values.map((rows) => rows.map((chat) => chat.id)), [
      ['0'],
      ['1'],
      ['2', '7'],
      ['8', '30'],
      ['31'],
    ]);
  });

  test('uses calendar days around daylight saving transitions', () {
    for (final today in [DateTime(2026, 3, 9), DateTime(2026, 11, 2)]) {
      final midnight = DateTime(today.year, today.month, today.day - 1);
      final first = _chat('first', updated: midnight.millisecondsSinceEpoch);
      final last = _chat('last', updated: today.millisecondsSinceEpoch - 1);
      final before =
          _chat('before', updated: midnight.millisecondsSinceEpoch - 1);
      expect(groupChatHistory([before, first, last], now: today), {
        ChatHistoryPeriod.yesterday: [last, first],
        ChatHistoryPeriod.previousWeek: [before],
      });
    }
  });

  test('normalizes seconds and milliseconds, preserves ties and source order',
      () {
    final now = DateTime(2026, 8, 20, 11);
    final ms = now.millisecondsSinceEpoch;
    final server = _chat('server', updated: ms ~/ 1000);
    final local = _chat('local', updated: ms);
    final recent = _chat('recent', updated: ms + 1);
    final source = [server, recent, local];
    expect(groupChatHistory(source, now: now), {
      ChatHistoryPeriod.today: [recent, server, local],
    });
    expect(source, [server, recent, local]);
    expect(server.updatedAt, ms ~/ 1000);
  });

  test('falls back to creation time and leaves undated chats last', () {
    final now = DateTime(2026, 4, 2, 13);
    final created =
        _chat('created', created: now.millisecondsSinceEpoch ~/ 1000);
    final old = _chat('old',
        updated: -1, created: DateTime(2025).millisecondsSinceEpoch);
    final invalid = _chat('invalid', updated: 8640000000000001);
    final missing = _chat('missing');
    expect(groupChatHistory([invalid, created, missing, old], now: now), {
      ChatHistoryPeriod.today: [created],
      ChatHistoryPeriod.earlier: [old, invalid, missing],
    });
    expect(groupChatHistory(const [], now: now), isEmpty);
  });
}
