import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:swiftcomp/generated/l10n.dart';

/// Observe touch without competing with the text selection recognizers on
/// either side of the conversation. The original row always stays mounted.
class ChatSwipeReply extends StatefulWidget {
  const ChatSwipeReply({
    super.key,
    required this.canStart,
    required this.onReply,
    required this.child,
  });

  final bool Function() canStart;
  final VoidCallback? onReply;
  final Widget child;

  @override
  State<ChatSwipeReply> createState() => _ChatSwipeReplyState();
}

class _ChatSwipeReplyState extends State<ChatSwipeReply>
    with SingleTickerProviderStateMixin {
  static const _threshold = 60.0;
  static const _limit = 76.0;
  late final _distance = AnimationController(vsync: this, upperBound: _limit);
  PointerDownEvent? _start;
  VoidCallback? _reply;
  bool _dragging = false;
  bool _feedback = false;
  double _cueTop = 0;

  @override
  void dispose() {
    _distance.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.touch) return;
    if (_start != null) {
      _finish();
      return;
    }
    if (widget.onReply == null || !widget.canStart()) return;
    final insets = MediaQuery.systemGestureInsetsOf(context);
    final width = MediaQuery.sizeOf(context).width;
    if (event.position.dx < 24 + insets.left ||
        event.position.dx > width - 24 - insets.right) {
      return;
    }
    _start = event;
    // Keep the action bound to the original message and conversation revision
    // even when the same row gets rebuilt between pointer down and release.
    _reply = widget.onReply;
    _feedback = false;
  }

  void _move(PointerMoveEvent event) {
    final start = _start;
    if (start == null || event.pointer != start.pointer) return;
    final delta = event.position - start.position;
    if (!_dragging && delta.distance <= kTouchSlop) return;
    final dx =
        Directionality.of(context) == TextDirection.ltr ? delta.dx : -delta.dx;
    if (widget.onReply == null ||
        !widget.canStart() ||
        dx <= delta.dy.abs() * 1.4 ||
        (!_dragging &&
            event.timeStamp - start.timeStamp >= kLongPressTimeout)) {
      _finish();
      return;
    }
    if (!_dragging) {
      _dragging = true;
      final height = context.size!.height;
      _cueTop = (start.localPosition.dy - 16)
          .clamp(0.0, height < 32 ? 0.0 : height - 32);
    }
    _distance.value = dx;
    if (!_feedback && dx >= _threshold) {
      _feedback = true;
      // A nested code/table scroller can claim this same pointer event.
      scheduleMicrotask(() {
        if (mounted && identical(_start, start)) {
          HapticFeedback.selectionClick();
        }
      });
    }
  }

  void _finish({bool released = false, bool reset = false}) {
    final reply = _reply;
    final dragged = _dragging;
    _start = null;
    _reply = null;
    _dragging = false;
    if (!dragged) return;
    final armed = _distance.value >= _threshold;
    if (reset || MediaQuery.disableAnimationsOf(context)) {
      _distance.value = 0;
    } else {
      _distance.animateWith(ScrollSpringSimulation(
        SpringDescription.withDampingRatio(mass: 1, stiffness: 420),
        _distance.value,
        0,
        0,
      ));
    }
    if (released && armed) reply?.call();
  }

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context);
    final colors = Theme.of(context).colorScheme;
    return NotificationListener<ScrollStartNotification>(
      onNotification: (notification) {
        if (notification.metrics.axis == Axis.horizontal) _finish(reset: true);
        return false;
      },
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: (e) {
          if (_start?.pointer == e.pointer) _finish(released: true);
        },
        onPointerCancel: (e) {
          if (_start?.pointer == e.pointer) _finish();
        },
        child: AnimatedBuilder(
          animation: _distance,
          child: widget.child,
          builder: (context, child) {
            final dx = _distance.value;
            final armed = dx >= _threshold;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Transform.translate(
                  offset: Offset(direction == TextDirection.ltr ? dx : -dx, 0),
                  child: child,
                ),
                if (dx > 0)
                  PositionedDirectional(
                    start: 4,
                    top: _cueTop,
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: (dx / _threshold).clamp(0, 1),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: armed
                                ? colors.primary
                                : colors.surfaceContainerHighest,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.reply_rounded,
                            semanticLabel:
                                S.maybeOf(context)?.Chat_swipe_reply ??
                                    'Swipe to quote',
                            size: 19,
                            color: armed
                                ? colors.onPrimary
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
