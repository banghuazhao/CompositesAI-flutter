import '../../common/domain_exceptions.dart';

enum ChatQuotaKind { queries, tokens }

/// A server-declared allowance, distinct from temporary rate limiting.
class ChatQuotaException extends TooManyRequestsException {
  ChatQuotaException({
    required this.kind,
    this.resetAt,
    this.limit,
    this.used,
    String? message,
  }) : super(message ?? 'Chat allowance reached');

  final ChatQuotaKind kind;
  final DateTime? resetAt;
  final int? limit;
  final int? used;

  String get code => switch (kind) {
        ChatQuotaKind.queries => 'QUERY_LIMIT_EXCEEDED',
        ChatQuotaKind.tokens => 'TOKEN_LIMIT_EXCEEDED',
      };

  static ChatQuotaException? fromPayload(Object? payload, {DateTime? now}) {
    if (payload is! Map) return null;

    final kind = switch (payload['code']) {
      'QUERY_LIMIT_EXCEEDED' => ChatQuotaKind.queries,
      'TOKEN_LIMIT_EXCEEDED' => ChatQuotaKind.tokens,
      _ => null,
    };
    if (kind == null) return null;

    final isQuery = kind == ChatQuotaKind.queries;
    final epoch = _nonnegativeInteger(
      payload[isQuery ? 'query_reset_at' : 'token_reset_at'],
    );
    final delay = _nonnegativeInteger(payload['query_reset_time']);
    final receivedAt = (now ?? DateTime.now()).toUtc();
    final maximumEpoch = 253402300799;
    final resetAt = epoch != null && epoch > 0 && epoch <= maximumEpoch
        ? DateTime.fromMillisecondsSinceEpoch(epoch * 1000, isUtc: true)
        : isQuery && delay != null && delay <= maximumEpoch
            ? receivedAt.add(Duration(seconds: delay))
            : null;
    final message = payload['message'] ?? payload['content'];
    return ChatQuotaException(
      kind: kind,
      resetAt: resetAt,
      limit: _nonnegativeInteger(
        payload[isQuery ? 'query_limit' : 'token_limit'],
      ),
      used: isQuery ? null : _nonnegativeInteger(payload['daily_token_count']),
      message: message is String ? message : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'code': code,
        'message': message,
        if (resetAt != null)
          (kind == ChatQuotaKind.queries ? 'query_reset_at' : 'token_reset_at'):
              resetAt!.millisecondsSinceEpoch ~/ 1000,
        if (limit != null)
          (kind == ChatQuotaKind.queries ? 'query_limit' : 'token_limit'):
              limit,
        if (used != null) 'daily_token_count': used,
      };

  static int? _nonnegativeInteger(Object? value) =>
      value is int && value >= 0 ? value : null;
}
