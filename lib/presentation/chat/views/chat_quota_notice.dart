import 'dart:async';

import 'package:domain/chat/entities/chat_quota.dart';
import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';

String chatQuotaTitle(BuildContext context, ChatQuotaException quota) {
  final strings = S.maybeOf(context);
  return switch (quota.kind) {
    ChatQuotaKind.queries =>
      strings?.Chat_quota_query_title ?? 'Daily query limit reached',
    ChatQuotaKind.tokens =>
      strings?.Chat_quota_token_title ?? 'Daily token limit reached',
  };
}

String chatQuotaMessage(
  BuildContext context,
  ChatQuotaException quota, {
  bool resetPassed = false,
}) {
  final strings = S.maybeOf(context);
  final reset = quota.resetAt?.toLocal();
  if (resetPassed) {
    return strings?.Chat_quota_can_retry ??
        'You can request this response again.';
  }
  if (reset == null) {
    return strings?.Chat_quota_wait ??
        'You can request a response again when your allowance resets.';
  }
  final material = MaterialLocalizations.of(context);
  final time = material.formatTimeOfDay(
    TimeOfDay.fromDateTime(reset),
    alwaysUse24HourFormat:
        MediaQuery.maybeOf(context)?.alwaysUse24HourFormat ?? false,
  );
  final dateTime = '${material.formatMediumDate(reset)}, $time';
  return strings?.Chat_quota_reset_at(dateTime) ??
      'Your allowance resets at $dateTime.';
}

/// Keeps the blocked turn and its retry visible after the snackbar goes away.
class ChatQuotaNotice extends StatefulWidget {
  const ChatQuotaNotice({
    super.key,
    required this.quota,
    this.onRetry,
  });

  final ChatQuotaException quota;
  final VoidCallback? onRetry;

  @override
  State<ChatQuotaNotice> createState() => _ChatQuotaNoticeState();
}

class _ChatQuotaNoticeState extends State<ChatQuotaNotice> {
  Timer? _resetTimer;
  bool _waiting = false;

  @override
  void initState() {
    super.initState();
    _scheduleReset();
  }

  @override
  void didUpdateWidget(ChatQuotaNotice oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.quota.resetAt != widget.quota.resetAt ||
        (oldWidget.onRetry == null) != (widget.onRetry == null)) {
      _scheduleReset();
    }
  }

  void _scheduleReset() {
    _resetTimer?.cancel();
    final delay = widget.quota.resetAt?.difference(DateTime.now());
    _waiting = delay != null && delay > Duration.zero;
    if (delay != null && _waiting && widget.onRetry != null) {
      _resetTimer = Timer(delay, () => setState(() => _waiting = false));
    }
  }

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.maybeOf(context);
    final color = Theme.of(context).colorScheme.onTertiaryContainer;

    return Semantics(
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.tertiaryContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                chatQuotaTitle(context, widget.quota),
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: color,
                    ),
              ),
              Text(
                chatQuotaMessage(
                  context,
                  widget.quota,
                  resetPassed: widget.quota.resetAt != null && !_waiting,
                ),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: color,
                    ),
              ),
              if (widget.onRetry != null)
                TextButton(
                  onPressed: _waiting ? null : widget.onRetry,
                  child: Text(strings?.Chat_quota_retry ?? 'Retry response'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
