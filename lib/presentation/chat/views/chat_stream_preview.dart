import 'dart:async';

import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../model/chat_stream_markdown.dart';

/// Smooth short network bursts without queuing tokens behind the server.
/// Mounting an existing response, replacing text and reaching a terminal
/// state all show the latest snapshot immediately.
class ChatStreamPreview extends StatefulWidget {
  const ChatStreamPreview({
    super.key,
    required this.source,
    required this.builder,
  });

  final String source;
  final Widget Function(String markdown) builder;

  @override
  State<ChatStreamPreview> createState() => _ChatStreamPreviewState();
}

class _ChatStreamPreviewState extends State<ChatStreamPreview> {
  late String _visible = widget.source;
  Timer? _reveal;
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled;
    if (_reduceMotion) _finish();
  }

  @override
  void didUpdateWidget(ChatStreamPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    final source = widget.source;
    if (source == oldWidget.source) return;
    final added = source.length - oldWidget.source.length;
    if (_reduceMotion ||
        _reveal?.isActive == true ||
        added < 8 ||
        added > 512 ||
        !source.startsWith(oldWidget.source)) {
      _finish();
      return;
    }
    // Split only the new suffix, never a UTF-16 pair or a family emoji.
    final suffix = source.substring(oldWidget.source.length).characters;
    if (suffix.length < 8) {
      _finish();
      return;
    }
    _visible =
        oldWidget.source + suffix.take((suffix.length + 1) ~/ 2).toString();
    _reveal = Timer(const Duration(milliseconds: 32), () => setState(_finish));
  }

  void _finish() {
    _reveal?.cancel();
    _visible = widget.source;
  }

  @override
  void dispose() {
    _reveal?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(streamingMarkdown(_visible));
}

/// A small activity cue below the answer. Only the dot animates, and it
/// rests between bursts so that stationary text remains easy to read.
class ChatWritingStatus extends StatelessWidget {
  const ChatWritingStatus(
      {super.key, required this.stopping, this.revision = 0});

  final bool stopping;
  final int revision;

  @override
  Widget build(BuildContext context) {
    final strings = S.maybeOf(context);
    final theme = Theme.of(context);
    final color = stopping
        ? theme.colorScheme.onSurfaceVariant
        : theme.colorScheme.primary;
    final dot = DecoratedBox(
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
      child: const SizedBox.square(dimension: 7),
    );
    return Semantics(
      liveRegion: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: 18,
            child: Center(
              child: stopping || MediaQuery.disableAnimationsOf(context)
                  ? dot
                  : TweenAnimationBuilder<double>(
                      key: ValueKey(revision),
                      tween: Tween(begin: 1.24, end: 1),
                      duration: const Duration(milliseconds: 320),
                      curve: Curves.easeOut,
                      builder: (_, scale, child) =>
                          Transform.scale(scale: scale, child: child),
                      child: dot,
                    ),
            ),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              stopping
                  ? strings?.Chat_stopping ?? 'Stopping…'
                  : strings?.Chat_writing ?? 'Writing…',
              style: theme.textTheme.labelMedium
                  ?.copyWith(color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
