import 'package:domain/chat/entities/message.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A search result gives the list a new scroll origin. The old pixel offset
/// no longer identifies the line the reader was looking at.
class ChatReadingPosition {
  ChatReadingPosition._(
      this._scope, this._count, this.index, this.message, this._top)
      : _content = message.content;

  final Object _scope;
  final int _count;
  final int index;
  final Message message;
  final String _content;
  final double _top;

  bool isCurrent(Object scope, List<Message> messages) =>
      scope == _scope &&
      messages.length == _count &&
      identical(messages.elementAtOrNull(index), message) &&
      message.content == _content;
}

/// Per-screen, in-memory history. A reload creates new Message instances, so
/// keep only IDs and a content check across switches, never the messages.
class ChatReadingHistory {
  static const _limit = 24;
  final _positions = <String, _ReadingBookmark>{};
  Object? _owner;

  void clear() {
    _positions.clear();
    _owner = null;
  }

  void bind(Object owner) {
    if (_owner == owner) return;
    clear();
    _owner = owner;
  }

  void remember(
      String chatId, ChatReadingPosition position, List<Message> messages) {
    final message = position.message;
    if (message.id.isEmpty || messages.last.id.isEmpty) return;
    _positions.remove(chatId);
    _positions[chatId] = _ReadingBookmark(
      index: position.index,
      top: position._top,
      id: message.id,
      contentCheck: _contentCheck(message),
      count: messages.length,
      lastId: messages.last.id,
    );
    if (_positions.length > _limit) _positions.remove(_positions.keys.first);
  }

  ChatReadingPosition? take(
      String chatId, Object scope, List<Message> messages) {
    final saved = _positions.remove(chatId);
    if (saved == null ||
        messages.length != saved.count ||
        messages.last.id != saved.lastId) {
      return null;
    }
    final message = messages[saved.index];
    if (message.id != saved.id ||
        _contentCheck(message) != saved.contentCheck) {
      return null;
    }
    return ChatReadingPosition._(
        scope, messages.length, saved.index, message, saved.top);
  }

  static int _contentCheck(Message message) => Object.hash(
      message.parentId, message.role, message.content.length, message.content);
}

class _ReadingBookmark {
  const _ReadingBookmark({
    required this.index,
    required this.top,
    required this.id,
    required this.contentCheck,
    required this.count,
    required this.lastId,
  });
  final int index;
  final double top;
  final String id;
  final int contentCheck;
  final int count;
  final String lastId;
}

/// Only the attached rows participate. No keys or scroll listeners are
/// needed for messages outside the lazy viewport.
class ChatReadingRows {
  final _attached = <_ReadingBoundary>{};

  ChatReadingPosition? capture(Object scope, List<Message> messages) {
    ChatReadingPosition? first;
    for (final row in _attached) {
      final message = row.message;
      if (message == null ||
          !identical(messages.elementAtOrNull(row.index), message)) {
        continue;
      }
      final top = row.top;
      if (top == null || top + row.size.height <= 0) continue;
      if (first == null || top < first._top) {
        first = ChatReadingPosition._(
            scope, messages.length, row.index, message, top);
      }
    }
    return first;
  }

  /// The caller has centered a fresh list on [saved.index]. Restore the
  /// partially visible portion of that row after layout, including when it
  /// spans several screens. Never fight a subsequent scroll or navigation.
  void restore(ChatReadingPosition saved, ScrollController controller,
      {required bool Function() isCurrent}) {
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      if (!isCurrent()) return;
      final position = controller.positions.singleOrNull;
      if (position == null || !position.hasContentDimensions) return;

      void correct() {
        if (position.isScrollingNotifier.value) return;
        final top = _attached
            .where((row) =>
                row.index == saved.index &&
                identical(row.message, saved.message))
            .firstOrNull
            ?.top;
        if (top == null) return;
        final offset = (position.pixels + top - saved._top)
            .clamp(position.minScrollExtent, position.maxScrollExtent);
        if ((offset - position.pixels).abs() > .5) {
          position.jumpTo(offset.toDouble());
        }
      }

      correct();
      if (saved.index == 0) return;
      // ChatMessageViewport aligns its two slivers after the first frame.
      final pixels = position.pixels;
      binding.addPostFrameCallback((_) {
        if (isCurrent() &&
            identical(controller.positions.singleOrNull, position) &&
            position.pixels == pixels) {
          correct();
        }
      });
      binding.ensureVisualUpdate();
    });
  }
}

/// Tag the existing row boundary so reading position can be measured before
/// replacing the viewport, without retaining disposed row contexts.
class ChatReadingRow extends RepaintBoundary {
  const ChatReadingRow({
    super.key,
    required this.rows,
    required this.index,
    required this.message,
    required super.child,
  });

  final ChatReadingRows rows;
  final int index;
  final Message? message;

  @override
  _ReadingBoundary createRenderObject(BuildContext context) =>
      _ReadingBoundary(rows, index, message);

  @override
  void updateRenderObject(BuildContext context, _ReadingBoundary renderObject) {
    assert(identical(renderObject.rows, rows));
    renderObject
      ..index = index
      ..message = message;
  }
}

class _ReadingBoundary extends RenderRepaintBoundary {
  _ReadingBoundary(this.rows, this.index, this.message);

  final ChatReadingRows rows;
  int index;
  Message? message;

  double? get top {
    if (!hasSize || size.height <= 0) return null;
    final viewport = RenderAbstractViewport.maybeOf(this);
    if (viewport == null) return null;
    final value = localToGlobal(Offset.zero, ancestor: viewport).dy;
    return value.isFinite && value < viewport.paintBounds.height ? value : null;
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    rows._attached.add(this);
  }

  @override
  void detach() {
    rows._attached.remove(this);
    super.detach();
  }
}
