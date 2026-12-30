import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../model/chat_error.dart';
import '../model/chat_response_issue.dart';

/// A persistent recovery action for the last turn, even after reopening
/// a conversation. Earlier turns retain their status without active buttons.
class ChatResponseRecovery extends StatelessWidget {
  const ChatResponseRecovery({
    super.key,
    required this.messageId,
    required this.issue,
    required this.unsent,
    required this.partial,
    required this.onRetry,
    required this.onContinue,
  });

  final String messageId;
  final ChatResponseIssue? issue;
  final bool unsent;
  final bool partial;
  final VoidCallback? onRetry;
  final VoidCallback? onContinue;

  String _title(S? strings) {
    if (unsent) return strings?.Chat_not_sent ?? 'Message not sent';
    if (issue == null) return strings?.Chat_answer_unanswered ?? 'No reply yet';
    if (issue!.restored) {
      return issue!.stopped
          ? strings?.Chat_regeneration_stopped ?? 'New version stopped'
          : strings?.Chat_version_restored ?? 'Previous response restored';
    }
    if (issue!.stopped) {
      return strings?.Chat_response_stopped ?? 'Response stopped';
    }
    if (partial) {
      return strings?.Chat_response_interrupted ?? 'Response interrupted';
    }
    return strings?.Chat_response_incomplete ?? 'No response received';
  }

  String? _detail(S? strings) {
    final detail = switch (issue?.failure?.type) {
      ChatErrorType.network => strings?.Chat_response_network ??
          'Check your connection and try again.',
      ChatErrorType.timeout =>
        strings?.Chat_response_timeout ?? 'The request timed out. Try again.',
      ChatErrorType.rateLimited => strings?.Chat_response_rate_limit ??
          'Too many requests. Please wait a moment.',
      ChatErrorType.serviceUnavailable => strings?.Chat_response_unavailable ??
          'The service is temporarily unavailable.',
      _ => null,
    };
    if (detail != null || issue?.restored != true) return detail;
    return issue!.stopped
        ? strings?.Chat_regeneration_kept ??
            'Your previous response is still available.'
        : strings?.Chat_regeneration_failed ??
            'Couldn’t generate another version.';
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.maybeOf(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final detail = _detail(strings);
    final stopped = issue?.stopped == true;
    final color = stopped || issue == null ? colors.primary : colors.tertiary;
    final retryLabel = issue == null
        ? strings?.Chat_get_response ?? 'Get response'
        : partial || stopped
            ? strings?.Chat_regenerate_short ?? 'Regenerate'
            : strings?.Chat_retry_response ?? 'Try again';
    final icon = switch (issue?.failure?.type) {
      ChatErrorType.network => Icons.wifi_off_rounded,
      ChatErrorType.timeout => Icons.timer_outlined,
      _ when stopped => Icons.stop_circle_outlined,
      _ when issue == null => Icons.chat_bubble_outline_rounded,
      _ => Icons.error_outline_rounded,
    };
    const hitSize = Size(48, 48);
    final retry = TextButton.icon(
      key: ValueKey(partial
          ? 'chat-inline-regenerate-$messageId'
          : 'chat-retry-$messageId'),
      onPressed: onRetry,
      style: TextButton.styleFrom(
          minimumSize: hitSize,
          padding: const EdgeInsets.symmetric(horizontal: 12)),
      icon: const Icon(Icons.refresh_rounded, size: 19),
      label: Text(retryLabel),
    );

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 10, 10),
          child: LayoutBuilder(builder: (context, constraints) {
            final label = Semantics(
              liveRegion: true,
              child: Row(
                children: [
                  Icon(icon, size: 21, color: color),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_title(strings),
                            style: theme.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w600)),
                        if (detail != null) ...[
                          const SizedBox(height: 3),
                          Text(detail,
                              style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant, height: 1.5)),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
            if (!partial &&
                detail == null &&
                constraints.maxWidth >=
                    21 * MediaQuery.textScalerOf(context).scale(14)) {
              return Row(children: [Expanded(child: label), retry]);
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                label,
                const SizedBox(height: 8),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (partial)
                      Tooltip(
                        message: strings?.Chat_continue_prompt ??
                            'Please continue from where the previous answer left off, without repeating it.',
                        child: FilledButton.tonalIcon(
                          key: ValueKey('chat-continue-$messageId'),
                          onPressed: onContinue,
                          style: FilledButton.styleFrom(
                              minimumSize: hitSize,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16)),
                          icon: const Icon(Icons.play_arrow_rounded, size: 20),
                          label: Text(
                              strings?.Chat_continue_response ?? 'Continue'),
                        ),
                      ),
                    retry,
                  ],
                ),
              ],
            );
          }),
        ),
      ),
    );
  }
}
