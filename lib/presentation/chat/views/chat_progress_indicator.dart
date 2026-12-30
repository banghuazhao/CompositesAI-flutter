import 'dart:math' as math;

import 'package:domain/chat/entities/chat_stream_event.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../model/chat_response_issue.dart';

/// Waiting for the answer, an active tool, or a terminal stream event.
class ChatResponseActivity extends StatelessWidget {
  const ChatResponseActivity({
    super.key,
    required Message this.message,
    required this.isStreaming,
    this.attempt = ChatResponseAttempt.initial,
  });

  /// Show the same activity before the first assistant message is created.
  const ChatResponseActivity.waiting(
      {super.key, this.attempt = ChatResponseAttempt.initial})
      : message = null,
        isStreaming = true;

  final Message? message;
  final bool isStreaming;
  final ChatResponseAttempt attempt;

  _ChatActivity? _latestVisibleActivity(S? strings) {
    final current = message;
    if (current == null) return null;
    for (final status in current.statusHistory.reversed) {
      if (status.hidden) continue;
      final text = chatToolStatusDescription(status, strings: strings);
      if (text.isNotEmpty) {
        return _ChatActivity(status: status, description: text);
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.maybeOf(context);
    final latest = _latestVisibleActivity(strings);
    final interrupted = latest?.status.action == 'response_interrupted';
    final stopped = latest?.status.action == 'response_stopped';
    final running =
        isStreaming && message?.isDone != true && !interrupted && !stopped;
    final waiting = running && (message?.content.trim().isEmpty ?? true);
    final toolActive = running && latest?.status.done == false;
    final showThinking = waiting && !toolActive;
    // Keep a just-completed step until the first token. A terminal event
    // wins even when the stream has not yet finished closing.
    final showStatus =
        latest != null && (interrupted || stopped || waiting || toolActive);
    if (!showThinking && !showStatus) return const SizedBox.shrink();

    final title = !showThinking
        ? latest!.description
        : switch (attempt) {
            ChatResponseAttempt.initial =>
              strings?.Chat_thinking ?? 'Thinking…',
            ChatResponseAttempt.retry =>
              strings?.Chat_retrying_response ?? 'Trying again…',
            ChatResponseAttempt.regenerate =>
              strings?.Chat_regenerating ?? 'Generating another version…',
          };
    final completed = showThinking && showStatus ? latest.description : null;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final motion = running && !MediaQuery.disableAnimationsOf(context);
    final style = theme.textTheme.bodyMedium!.copyWith(
      color: interrupted ? scheme.error : scheme.onSurfaceVariant,
      fontWeight: FontWeight.w500,
      height: 1.45,
    );
    final labels = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 4,
      children: [
        Text(title, style: style, maxLines: 2, overflow: TextOverflow.ellipsis),
        if (completed != null)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.check_circle_outline_rounded,
                  size: 15, color: scheme.primary),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  completed,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
      ],
    );
    return Semantics(
      container: true,
      liveRegion: isStreaming,
      excludeSemantics: true,
      label: completed == null ? title : '$title\n$completed',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 26,
              height: math.max(
                  22,
                  MediaQuery.textScalerOf(context).scale(style.fontSize!) *
                      style.height!),
              child: Center(
                child: _StatusIcon(
                  isRunning: running,
                  isInterrupted: interrupted,
                  isStopped: stopped,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              // Keep the wave mounted and the text anchored. Only a new phase
              // fades in, so streaming updates never restart the animation.
              child: !motion
                  ? labels
                  : AnimatedSize(
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOutCubic,
                      alignment: AlignmentDirectional.topStart,
                      child: TweenAnimationBuilder<double>(
                        key: ValueKey((showThinking, latest?.status.action)),
                        duration: const Duration(milliseconds: 130),
                        tween: Tween(begin: .72, end: 1),
                        curve: Curves.easeOut,
                        builder: (_, opacity, child) =>
                            Opacity(opacity: opacity, child: child),
                        child: labels,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WaitingDots extends StatefulWidget {
  const _WaitingDots();

  @override
  State<_WaitingDots> createState() => _WaitingDotsState();
}

class _WaitingDotsState extends State<_WaitingDots>
    with SingleTickerProviderStateMixin {
  late final _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1350),
  )..repeat();

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        key: const Key('chat-response-dots'),
        size: const Size(26, 20),
        painter: _DotWave(_wave, Theme.of(context).colorScheme.primary),
      ),
    );
  }
}

/// Repaint only the indicator, without rebuilding the message or its semantics.
class _DotWave extends CustomPainter {
  _DotWave(this.wave, this.color) : super(repaint: wave);

  final Animation<double> wave;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (var i = 0; i < 3; i++) {
      // One gentle rise per dot, followed by a brief rest between waves.
      final phase = (wave.value + .3 - i * .16) % 1;
      final pulse =
          phase < .6 ? .5 - .5 * math.cos(2 * math.pi * phase / .6) : 0.0;
      final center = Offset(
        size.width * (i + .5) / 3,
        size.height / 2 + 1 - 3 * pulse,
      );
      paint.color = color.withValues(alpha: .38 + .62 * pulse);
      canvas.drawCircle(center, 2.4 + .7 * pulse, paint);
    }
  }

  @override
  bool shouldRepaint(_DotWave oldDelegate) =>
      wave != oldDelegate.wave || color != oldDelegate.color;
}

/// Legacy expandable activity card kept for tests and interrupted responses.
class ChatProgressIndicator extends StatefulWidget {
  const ChatProgressIndicator({
    super.key,
    required this.statuses,
    required this.isStreaming,
  });

  final List<ToolStatus> statuses;
  final bool isStreaming;

  @override
  State<ChatProgressIndicator> createState() => _ChatProgressIndicatorState();
}

class _ChatProgressIndicatorState extends State<ChatProgressIndicator> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final strings = S.maybeOf(context);
    final activities = widget.statuses
        .where((status) => !status.hidden)
        .map(
          (status) => _ChatActivity(
            status: status,
            description: chatToolStatusDescription(status, strings: strings),
          ),
        )
        .where((activity) => activity.description.isNotEmpty)
        .toList(growable: false);
    if (activities.isEmpty) return const SizedBox.shrink();

    final latest = activities.last;
    final interrupted = latest.status.action == 'response_interrupted';
    final stopped = latest.status.action == 'response_stopped';
    final running = widget.isStreaming && !interrupted && !stopped;
    final canExpand = activities.length > 1;
    final scheme = Theme.of(context).colorScheme;
    final heading = interrupted || stopped
        ? latest.description
        : running
            ? strings?.Chat_activity_working ?? 'Working'
            : strings?.Chat_activity_complete ?? 'Activity complete';

    return Semantics(
      container: true,
      liveRegion: widget.isStreaming,
      expanded: canExpand ? _expanded : null,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 620),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: canExpand
                  ? () => setState(() => _expanded = !_expanded)
                  : null,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
                child: Row(
                  children: [
                    _StatusIcon(
                      isRunning: running,
                      isInterrupted: interrupted,
                      isStopped: stopped,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            heading,
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(
                                  color: interrupted
                                      ? scheme.error
                                      : scheme.onSurface,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          if (heading != latest.description) ...[
                            const SizedBox(height: 1),
                            Text(
                              latest.description,
                              maxLines: _expanded ? 3 : 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: interrupted
                                        ? scheme.error
                                        : scheme.onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (canExpand)
                      Icon(
                        _expanded
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        color: scheme.onSurfaceVariant,
                      ),
                  ],
                ),
              ),
            ),
            AnimatedCrossFade(
              firstChild: const SizedBox(width: double.infinity),
              secondChild: _ActivityHistory(activities: activities),
              crossFadeState: _expanded
                  ? CrossFadeState.showSecond
                  : CrossFadeState.showFirst,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActivityHistory extends StatelessWidget {
  const _ActivityHistory({required this.activities});

  final List<_ChatActivity> activities;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            S.maybeOf(context)?.Chat_activity ?? 'Activity',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 8),
          for (var index = 0; index < activities.length; index++)
            Padding(
              padding: EdgeInsets.only(
                bottom: index == activities.length - 1 ? 0 : 8,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      activities[index].status.done == true
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_checked_rounded,
                      size: 14,
                      color: activities[index].status.done == true
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      activities[index].description,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _StatusIcon extends StatelessWidget {
  const _StatusIcon({
    required this.isRunning,
    required this.isInterrupted,
    required this.isStopped,
  });

  final bool isRunning;
  final bool isInterrupted;
  final bool isStopped;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (isStopped) {
      return Icon(Icons.stop_circle_outlined,
          size: 18, color: scheme.onSurfaceVariant);
    }
    if (isRunning) {
      if (MediaQuery.disableAnimationsOf(context)) {
        return Icon(Icons.hourglass_top_rounded,
            size: 16, color: scheme.primary);
      }
      return const _WaitingDots();
    }
    return Icon(
      isInterrupted
          ? Icons.error_outline_rounded
          : Icons.check_circle_outline_rounded,
      size: 18,
      color: isInterrupted ? scheme.error : scheme.primary,
    );
  }
}

class _ChatActivity {
  const _ChatActivity({
    required this.status,
    required this.description,
  });

  final ToolStatus status;
  final String description;
}

/// Translate only built-in event labels and known templates. Other tool
/// descriptions are authored by the backend and retain their original wording.
String chatToolStatusDescription(ToolStatus status, {S? strings}) {
  final query = status.query;
  final description = status.description.trim();
  final count = status.urls.length;

  switch (status.action) {
    case 'response_interrupted':
      return strings?.Chat_response_interrupted ?? 'Response interrupted';
    case 'response_stopped':
      return strings?.Chat_response_stopped ?? 'Response stopped';
    case 'knowledge_search':
      if (description.isNotEmpty &&
          description != 'Searching Knowledge…' &&
          description != 'Searching Knowledge for “{{searchQuery}}”') {
        break;
      }
      if (query.isEmpty) {
        return strings?.Chat_searching_knowledge ?? 'Searching Knowledge…';
      }
      return strings?.Chat_searching_knowledge_for(query) ??
          'Searching Knowledge for “$query”';
    case 'web_search':
      if (description == 'Generating search query') {
        return strings?.Chat_generating_web_query ?? description;
      }
      if (description == 'No search query generated') {
        return strings?.Chat_no_web_query ?? description;
      }
      if (description.isEmpty) {
        if (query.isEmpty) {
          return strings?.Chat_searching_web ?? 'Searching the web…';
        }
        return strings?.Chat_searching_web_for(query) ?? 'Searching “$query”';
      }
  }

  if ((description == 'Found {{count}} relevant sources' &&
          (status.action == 'web_search' ||
              status.action == 'sources_found')) ||
      (status.action == 'sources_found' && description.isEmpty)) {
    return strings?.Chat_sources_found(count) ??
        'Found $count relevant sources';
  }
  if (description.isNotEmpty) {
    return description
        .replaceAll('{{count}}', '$count')
        .replaceAll('{{searchQuery}}', query);
  }
  if (query.isNotEmpty) {
    return strings?.Chat_searching_for(query) ?? 'Searching for “$query”';
  }
  final words = status.action.replaceAll('_', ' ').trim();
  if (words.isEmpty) return '';
  return '${words[0].toUpperCase()}${words.substring(1)}';
}
