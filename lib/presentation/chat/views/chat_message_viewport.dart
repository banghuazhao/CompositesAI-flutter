import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Start layout at a search hit. Both halves stay lazy, even when a jump
/// skips hundreds of variable-height answers. Scroll in either direction
/// using the conversation's original controller.
class ChatMessageViewport extends StatefulWidget {
  const ChatMessageViewport({
    super.key,
    required this.controller,
    required this.index,
    required this.itemCount,
    required this.itemBuilder,
    required this.padding,
  });

  final ScrollController controller;
  final int index;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final EdgeInsets padding;

  @override
  State<ChatMessageViewport> createState() => _ChatMessageViewportState();
}

class _ChatMessageViewportState extends State<ChatMessageViewport> {
  final _before = GlobalKey();
  final _after = GlobalKey();
  double _anchor = 0;
  bool _scheduled = false;

  double _extent(GlobalKey key) {
    final sliver = key.currentContext?.findRenderObject() as RenderSliver?;
    return sliver?.geometry?.scrollExtent ?? 0;
  }

  // Near the end, reveal enough earlier messages to fill the space above
  // a short result. Recheck after folding, keyboard or window size changes.
  void _align() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) return;
      final position = widget.controller.positions.singleOrNull;
      if (position == null || !position.hasViewportDimension) return;
      final height = position.viewportDimension;
      if (height <= 0) return;
      final pixels =
          math.min(_extent(_before), math.max(12.0, height - _extent(_after)));
      final anchor = (pixels / height).clamp(0.0, 1.0);
      if ((anchor - _anchor).abs() * height > .5) {
        setState(() => _anchor = anchor);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    _align();
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) {
        if (notification.depth == 0) _align();
        return false;
      },
      child: CustomScrollView(
        key: const Key('chat-search-viewport'),
        controller: widget.controller,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        center: _after,
        anchor: _anchor,
        semanticChildCount: widget.itemCount,
        slivers: [
          SliverPadding(
            key: _before,
            padding: widget.padding.copyWith(bottom: 0),
            sliver: SliverList.builder(
              itemCount: widget.index,
              addSemanticIndexes: false,
              itemBuilder: (context, i) {
                final index = widget.index - i - 1;
                return IndexedSemantics(
                  index: index,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: widget.itemBuilder(context, index),
                  ),
                );
              },
            ),
          ),
          SliverPadding(
            key: _after,
            padding: widget.padding.copyWith(top: 0),
            sliver: SliverList.builder(
              itemCount: widget.itemCount - widget.index,
              semanticIndexOffset: widget.index,
              itemBuilder: (context, i) => Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 16),
                child: widget.itemBuilder(context, widget.index + i),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
