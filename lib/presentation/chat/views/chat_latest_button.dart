import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:swiftcomp/generated/l10n.dart';

/// Overlays a jump-to-latest action on the selected conversation's message list.
///
/// [child] must contain the vertical scrollable using [scrollController]. The
/// wrapper observes its metrics notifications, including changes from streaming
/// content and viewport resizing. When [keepLatestVisible] is enabled, changes
/// to the layout keep readers at the end only if they were already there. The parent
/// positions the action above its composer using [bottomOffset], and marks the
/// conversation unavailable while loading, logged out, or starting a new chat.
class ChatLatestOverlay extends StatefulWidget {
  const ChatLatestOverlay({
    super.key,
    required this.child,
    required this.scrollController,
    required this.conversationId,
    required this.sessionToken,
    required this.isConversationLoaded,
    this.bottomOffset = 12,
    this.keepLatestVisible = false,
    this.isStreaming = false,
    this.onJumpToLatest,
  });

  final Widget child;
  final ScrollController scrollController;
  final String? conversationId;

  /// A stable token that changes on logout or account/session replacement.
  final Object sessionToken;
  final bool isConversationLoaded;
  final double bottomOffset;
  final bool keepLatestVisible;
  final bool isStreaming;
  final VoidCallback? onJumpToLatest;

  /// An explicit expansion should leave its heading in view. Resume automatic
  /// following once the reader moves back to the end of the conversation.
  static void preserveReadingPosition(BuildContext context) {
    final overlay = context.findAncestorStateOfType<_ChatLatestOverlayState>();
    overlay?._pinnedPosition = null;
    overlay?._cancelJump();
  }

  @override
  State<ChatLatestOverlay> createState() => _ChatLatestOverlayState();
}

class _ChatLatestOverlayState extends State<ChatLatestOverlay>
    with SingleTickerProviderStateMixin {
  static const _minimumExtentAfter = 180.0;
  static const _maximumSettleFrames = 4;
  bool _visible = false;
  bool _refreshQueued = false;
  bool _routeCurrent = true;
  int _identityRevision = 0;
  int _jumpSequence = 0;
  ScrollPosition? _jumpPosition;
  double? _lastJumpPixels;
  bool _applyingJump = false;
  ScrollPosition? _pinnedPosition;
  late final Ticker _follow;
  Duration _lastTick = Duration.zero;
  final _touches = <int>{};
  bool _reduceMotion = false;
  bool _finishing = false;
  double? _viewport;

  bool get _available =>
      widget.isConversationLoaded &&
      (widget.conversationId?.trim().isNotEmpty ?? false) &&
      _routeCurrent;

  @override
  void initState() {
    super.initState();
    _follow = createTicker(_followFrame);
    widget.scrollController.addListener(_onScrollChanged);
    _scheduleRefresh();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _routeCurrent = ModalRoute.isCurrentOf(context) ?? true;
    if (!_routeCurrent) {
      _pinnedPosition = null;
      _cancelJump();
    }
    _scheduleRefresh();
  }

  @override
  void didUpdateWidget(covariant ChatLatestOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.keepLatestVisible && oldWidget.keepLatestVisible) {
      _pinnedPosition = null;
      _cancelJump();
    }
    // The action bar and suggested follow-ups can appear in the final frame.
    _finishing |= oldWidget.isStreaming && !widget.isStreaming;
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController.removeListener(_onScrollChanged);
      widget.scrollController.addListener(_onScrollChanged);
    }
    if (oldWidget.scrollController != widget.scrollController ||
        oldWidget.conversationId != widget.conversationId ||
        oldWidget.sessionToken != widget.sessionToken ||
        oldWidget.isConversationLoaded != widget.isConversationLoaded) {
      _identityRevision++;
      _refreshQueued = false;
      _visible = false;
      _pinnedPosition = null;
      _finishing = false;
      _viewport = null;
      _cancelJump();
    }
    _scheduleRefresh();
  }

  @override
  void dispose() {
    _cancelJump();
    _follow.dispose();
    widget.scrollController.removeListener(_onScrollChanged);
    super.dispose();
  }

  void _cancelJump() {
    _follow.stop();
    _jumpSequence++;
    _jumpPosition = null;
    _lastJumpPixels = null;
  }

  void _onScrollChanged() {
    if (_applyingJump) return;
    _follow.stop();
    if (widget.keepLatestVisible) _rememberEnd(_position());
    if (_jumpPosition != null) {
      final position = _position();
      // An intervening drag, wheel/scrollbar action or external scroll takes
      // precedence over a pending correction of the lazy list's end estimate.
      if (!identical(position, _jumpPosition) ||
          position!.pixels != _lastJumpPixels) {
        _cancelJump();
      }
    }
    _scheduleRefresh();
  }

  void _rememberEnd(ScrollPosition? position) {
    _pinnedPosition = widget.keepLatestVisible &&
            _available &&
            position != null &&
            position.extentAfter <= 0.5
        ? position
        : null;
  }

  // Ease towards the current end, even if another line wraps mid-motion.
  // No queued animateTo calls, and a pointer or external scroll can take over
  // before the next frame. The time constant is independent of refresh rate.
  void _followFrame(Duration elapsed) {
    final position = _position();
    if (!_available ||
        !widget.keepLatestVisible ||
        position == null ||
        !identical(position, _pinnedPosition) ||
        _touches.isNotEmpty ||
        position.isScrollingNotifier.value) {
      _follow.stop();
      return;
    }
    final gap = position.extentAfter;
    final dt = (elapsed - _lastTick).inMicroseconds;
    _lastTick = elapsed;
    final remaining = _reduceMotion ? 0.0 : gap * math.exp(-dt / 38000);
    if (remaining <= .75) {
      _follow.stop();
      if (gap > 0) _applyJump(position);
      _scheduleRefresh();
    } else if (dt > 0) {
      _moveTo(position, position.maxScrollExtent - remaining);
    }
  }

  void _releasePointer(PointerEvent event) {
    _touches.remove(event.pointer);
    if (_touches.isEmpty) _scheduleRefresh();
  }

  ScrollPosition? _position() {
    // Reading controller.position asserts when there are zero or multiple
    // positions. A controller in transition must not expose a usable action.
    final positions = widget.scrollController.positions;
    if (positions.length != 1) return null;
    final position = positions.single;
    if (!position.hasPixels ||
        !position.hasContentDimensions ||
        position.axis != Axis.vertical ||
        !position.pixels.isFinite ||
        !position.maxScrollExtent.isFinite ||
        !position.minScrollExtent.isFinite ||
        position.maxScrollExtent < position.minScrollExtent) {
      return null;
    }
    return position;
  }

  void _scheduleRefresh() {
    if (!mounted || _refreshQueued) return;
    _refreshQueued = true;
    final revision = _identityRevision;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      if (!mounted || revision != _identityRevision) return;
      _refreshQueued = false;
      final position = _available ? _position() : null;
      final resized = _viewport != position?.viewportDimension;
      _viewport = position?.viewportDimension;
      // Scroll metrics update after viewport, padding and lazy-list changes.
      // Keep the old end anchored, even when a short thread just grew taller
      // than the space left above the keyboard.
      if (widget.keepLatestVisible &&
          position != null &&
          identical(position, _pinnedPosition) &&
          _jumpPosition == null &&
          _touches.isEmpty &&
          !position.isScrollingNotifier.value &&
          position.extentAfter > 0.5) {
        if (!_reduceMotion &&
            !resized &&
            (widget.isStreaming || _finishing || _follow.isActive)) {
          if (!_follow.isActive) {
            _lastTick = Duration.zero;
            _follow.start();
          }
        } else {
          _jumpToLatest(revision);
        }
      }
      _finishing = false;
      if (!_follow.isActive && _touches.isEmpty) _rememberEnd(position);
      final visible = position != null &&
          !_follow.isActive &&
          !identical(position, _pinnedPosition) &&
          position.extentAfter.isFinite &&
          position.extentAfter >=
              (widget.isStreaming ? 48 : _minimumExtentAfter);
      if (visible != _visible) setState(() => _visible = visible);
    });
    // Scroll and metrics listeners may fire during layout. Refresh after the
    // frame rather than calling setState from either listener directly.
    binding.ensureVisualUpdate();
  }

  void _jumpToLatest(int revision) {
    if (!mounted ||
        revision != _identityRevision ||
        !_available ||
        ModalRoute.isCurrentOf(context) == false) {
      return;
    }
    final position = _position();
    if (position == null) {
      _scheduleRefresh();
      return;
    }
    _cancelJump();
    final sequence = _jumpSequence;
    _jumpPosition = position;
    _applyJump(position);
    _settleJump(revision, sequence, position, _maximumSettleFrames);
    _scheduleRefresh();
  }

  void _applyJump(ScrollPosition position) {
    _lastJumpPixels = position.maxScrollExtent;
    _moveTo(position, _lastJumpPixels!);
  }

  void _moveTo(ScrollPosition position, double target) {
    _applyingJump = true;
    try {
      position.jumpTo(target);
    } finally {
      _applyingJump = false;
    }
  }

  void _settleJump(int revision, int sequence, ScrollPosition position,
      int remainingFrames) {
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      if (!mounted ||
          revision != _identityRevision ||
          sequence != _jumpSequence) {
        return;
      }
      if (!_available ||
          ModalRoute.isCurrentOf(context) == false ||
          !identical(_position(), position) ||
          position.pixels != _lastJumpPixels) {
        _cancelJump();
        return;
      }
      if (position.extentAfter <= 0.5 || remainingFrames == 0) {
        _cancelJump();
        return;
      }
      _applyJump(position);
      _scheduleRefresh();
      _settleJump(revision, sequence, position, remainingFrames - 1);
    });
    binding.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    final revision = _identityRevision;
    final label = widget.isStreaming
        ? S.maybeOf(context)?.Chat_resume_following ??
            'Jump to latest and follow response'
        : S.maybeOf(context)?.Chat_jump_to_latest ?? 'Jump to latest';
    final colors = Theme.of(context).colorScheme;
    final bottom = widget.bottomOffset.isFinite && widget.bottomOffset >= 0
        ? widget.bottomOffset
        : 12.0;
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) {
        if (notification.depth == 0 &&
            notification.metrics.axis == Axis.vertical) {
          _scheduleRefresh();
        }
        return false;
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.depth == 0 &&
              notification.metrics.axis == Axis.vertical &&
              ((notification is ScrollStartNotification &&
                      notification.dragDetails != null) ||
                  (notification is UserScrollNotification &&
                      notification.direction != ScrollDirection.idle))) {
            _pinnedPosition = null;
            _cancelJump();
          }
          return false;
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            Listener(
              onPointerDown: (event) {
                _touches.add(event.pointer);
                _cancelJump();
              },
              onPointerUp: _releasePointer,
              onPointerCancel: _releasePointer,
              child: widget.child,
            ),
            if (_available && _visible)
              Positioned(
                left: 16,
                right: 16,
                bottom: bottom,
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Tooltip(
                    message: label,
                    excludeFromSemantics: true,
                    child: FilledButton(
                      key: const ValueKey('chat-jump-to-latest'),
                      style: FilledButton.styleFrom(
                        fixedSize: const Size.square(48),
                        minimumSize: const Size.square(48),
                        padding: EdgeInsets.zero,
                        shape: CircleBorder(
                            side: BorderSide(color: colors.outlineVariant)),
                        foregroundColor: colors.primary,
                        backgroundColor: colors.surface,
                        elevation: 2,
                        shadowColor: colors.shadow.withValues(alpha: .24),
                      ),
                      onPressed: () {
                        if (!mounted ||
                            revision != _identityRevision ||
                            !_available ||
                            ModalRoute.isCurrentOf(context) == false) {
                          return;
                        }
                        widget.onJumpToLatest?.call();
                        _jumpToLatest(revision);
                      },
                      child: Badge(
                        isLabelVisible: widget.isStreaming,
                        backgroundColor: colors.primary,
                        smallSize: 7,
                        child: Icon(Icons.arrow_downward_rounded,
                            size: 22, semanticLabel: label),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
