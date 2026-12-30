import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../model/chat_message_search.dart';

/// Paint only the selected occurrence over the laid-out text. Editing Markdown
/// to insert a mark can break links, code, citations and selection offsets.
class ChatSearchHighlight extends StatefulWidget {
  const ChatSearchHighlight({
    super.key,
    required this.match,
    required this.scrollController,
    required this.bottomInset,
    required this.claimReveal,
    required this.child,
  });

  final ChatMessageSearchMatch match;
  final ScrollController scrollController;
  final double bottomInset;
  final bool Function() claimReveal;
  final Widget child;

  @override
  State<ChatSearchHighlight> createState() => _ChatSearchHighlightState();
}

class _ChatSearchHighlightState extends State<ChatSearchHighlight> {
  final _body = GlobalKey();
  final _boxes = ValueNotifier<List<Rect>>(const []);
  bool _queued = false;

  @override
  void dispose() {
    _boxes.dispose();
    super.dispose();
  }

  void _schedule() {
    if (_queued) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      if (!mounted) return;
      final context = _body.currentContext;
      final root = context?.findRenderObject();
      if (context == null ||
          root is! RenderBox ||
          !root.attached ||
          !root.hasSize) {
        return;
      }
      final boxes = _locate(context, root);
      if (!listEquals(boxes, _boxes.value)) _boxes.value = boxes;
      if (!widget.claimReveal() || boxes.isEmpty) return;

      final position = widget.scrollController.positions.singleOrNull;
      final viewport = RenderAbstractViewport.maybeOf(root);
      if (position == null ||
          viewport == null ||
          !position.hasContentDimensions ||
          position.isScrollingNotifier.value) {
        return;
      }
      final height = position.viewportDimension - widget.bottomInset;
      final top =
          root.localToGlobal(boxes.first.topLeft, ancestor: viewport).dy;
      if (height <= 0 ||
          !top.isFinite ||
          (top >= 0 && top + boxes.first.height <= height)) {
        return;
      }
      final offset = position.pixels + top - height * .35;
      position.jumpTo(
          offset.clamp(position.minScrollExtent, position.maxScrollExtent));
    });
  }

  List<Rect> _locate(BuildContext context, RenderBox root) {
    final match = widget.match;
    var count = 0;
    List<Rect> selected = const [];
    void visit(Element element) {
      final widget = element.widget;
      if (widget is ButtonStyleButton ||
          widget is IconButton ||
          (widget is Offstage && widget.offstage)) {
        return;
      }
      if (element is RenderObjectElement) {
        final box = element.renderObject;
        final span = switch (box) {
          RenderParagraph() => box.text,
          RenderEditable() => box.text,
          _ => null,
        };
        if (span != null && box is RenderBox && box.attached && box.hasSize) {
          final text = span.toPlainText(includeSemanticsLabels: false);
          var end = 0;
          for (final hit in match.pattern.allMatches(text)) {
            if (hit.end <= end) continue;
            final range = CharacterRange.at(text, hit.start, hit.end);
            end = text.length - range.stringAfterLength;
            if (count++ != match.occurrenceIndex) continue;
            final selection = TextSelection(
                baseOffset: range.stringBeforeLength, extentOffset: end);
            final lines = switch (box) {
              RenderParagraph() => box.getBoxesForSelection(selection),
              RenderEditable() => box.getBoxesForSelection(selection),
              _ => const <TextBox>[],
            };
            final matrix = box.getTransformTo(root);
            var clip = Offset.zero & root.size;
            // Horizontal code/table viewports clip their text independently.
            for (var ancestor = box.parent;
                ancestor != null && ancestor != root;
                ancestor = ancestor.parent) {
              if (ancestor is RenderAbstractViewport) {
                clip = clip.intersect(MatrixUtils.transformRect(
                    ancestor.getTransformTo(root), ancestor.paintBounds));
              }
            }
            selected = lines
                .map((line) => MatrixUtils.transformRect(matrix, line.toRect())
                    .intersect(clip))
                .where((rect) => rect.isFinite && !rect.isEmpty)
                .toList(growable: false);
          }
        }
      }
      element.visitChildren(visit);
    }

    context.visitChildElements(visit);
    // Some literal Markdown (for example a link URL) isn't visible. Avoid
    // highlighting the wrong word when displayed and raw counts disagree.
    return count == match.occurrenceCount ? selected : const [];
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return NotificationListener<ScrollNotification>(
      onNotification: (_) {
        _schedule();
        return false;
      },
      child: NotificationListener<SizeChangedLayoutNotification>(
        onNotification: (_) {
          _schedule();
          return false;
        },
        child: SizeChangedLayoutNotifier(
          child: LayoutBuilder(builder: (context, _) {
            _schedule();
            return Stack(
              fit: StackFit.passthrough,
              children: [
                KeyedSubtree(key: _body, child: widget.child),
                Positioned.fill(
                  child: IgnorePointer(
                    child: ValueListenableBuilder<List<Rect>>(
                      valueListenable: _boxes,
                      builder: (_, boxes, __) => Stack(children: [
                        for (final (i, rect) in boxes.indexed)
                          Positioned.fromRect(
                            rect: rect,
                            child: DecoratedBox(
                              key: i == 0
                                  ? ValueKey(
                                      'chat-search-mark-${widget.match.messageIndex}')
                                  : null,
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFBC18)
                                    .withValues(alpha: dark ? .25 : .36),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                      ]),
                    ),
                  ),
                ),
              ],
            );
          }),
        ),
      ),
    );
  }
}
