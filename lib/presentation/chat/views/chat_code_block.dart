import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:swiftcomp/generated/l10n.dart';

import 'chat_reading_style.dart';

/// A fenced code sample. Wrapping changes layout only, never the source text.
class ChatCodeBlock extends StatefulWidget {
  const ChatCodeBlock({
    super.key,
    required this.language,
    required this.code,
    required this.isStreaming,
    required this.useAnswerSelection,
  });

  final String language;
  final String code;
  final bool isStreaming;
  final bool useAnswerSelection;

  @override
  State<ChatCodeBlock> createState() => _ChatCodeBlockState();
}

class _ChatCodeBlockState extends State<ChatCodeBlock> {
  final _horizontal = ScrollController(keepScrollOffset: false);
  bool _wrap = false;
  bool _showLeftEdge = false;
  bool _showRightEdge = false;
  bool _copied = false;
  bool _copying = false;
  bool _copyFailed = false;
  Timer? _resetCopied;
  int _copyRevision = 0;

  @override
  void didUpdateWidget(covariant ChatCodeBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.code != widget.code ||
        oldWidget.language != widget.language) {
      _copyRevision++;
      _resetCopied?.cancel();
      _copying = _copied = _copyFailed = false;
    }
  }

  Future<void> _copyCode(int revision) async {
    if (!mounted ||
        revision != _copyRevision ||
        _copying ||
        widget.code.isEmpty) {
      return;
    }
    _resetCopied?.cancel();
    setState(() {
      _copying = true;
      _copied = _copyFailed = false;
    });
    try {
      await Clipboard.setData(ClipboardData(text: widget.code));
    } catch (_) {
      if (!mounted || revision != _copyRevision) return;
      setState(() {
        _copying = false;
        _copyFailed = true;
      });
      return;
    }
    if (!mounted || revision != _copyRevision) return;
    setState(() {
      _copying = false;
      _copied = true;
    });
    _resetCopied = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  void dispose() {
    _resetCopied?.cancel();
    _horizontal.dispose();
    super.dispose();
  }

  Widget _header(BuildContext context, S? strings) {
    final colors = Theme.of(context).colorScheme;
    final revision = _copyRevision;
    final language = widget.isStreaming
        ? (strings?.Chat_code_streaming(widget.language) ??
            '${widget.language} - streaming')
        : widget.language;
    final label = Text(
      language,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: ChatReadingStyle.metadata(context).copyWith(
        fontWeight: FontWeight.w600,
        fontSize: 13,
      ),
    );
    final controls = Wrap(
      alignment: WrapAlignment.end,
      children: [
        IconButton(
          key: const Key('chat-code-wrap'),
          tooltip: _wrap
              ? strings?.Chat_unwrap_code ?? 'Turn off line wrapping'
              : strings?.Chat_wrap_code ?? 'Wrap lines',
          isSelected: _wrap,
          color: _wrap ? colors.primary : colors.onSurfaceVariant,
          onPressed: () {
            if (!mounted) return;
            if (!_wrap && _horizontal.hasClients) _horizontal.jumpTo(0);
            setState(() => _wrap = !_wrap);
          },
          icon: const Icon(Icons.wrap_text_rounded, size: 20),
          selectedIcon: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(Icons.wrap_text_rounded,
                  size: 20, color: colors.onPrimaryContainer),
            ),
          ),
        ),
        IconButton(
          tooltip: _copied
              ? strings?.Chat_copied ?? 'Copied'
              : strings?.Chat_copy_code ?? 'Copy code',
          onPressed: widget.code.isEmpty || _copying
              ? null
              : () => _copyCode(revision),
          icon: _copying
              ? const SizedBox.square(
                  dimension: ChatReadingStyle.iconSize,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(
                  _copied ? Icons.check : Icons.copy,
                  color: _copied ? colors.primary : null,
                  size: ChatReadingStyle.iconSize,
                ),
        ),
      ],
    );
    return Container(
      key: const Key('chat-code-header'),
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsetsDirectional.only(start: 14, end: 4),
      color: ChatReadingStyle.codeHeader(context),
      child: IconButtonTheme(
        data: IconButtonThemeData(
          style: IconButton.styleFrom(
            minimumSize: const Size.square(48),
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.padded,
          ),
        ),
        child: LayoutBuilder(builder: (context, constraints) {
          if (constraints.maxWidth <
              96 + MediaQuery.textScalerOf(context).scale(42)) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [const SizedBox(height: 10), label, controls],
            );
          }
          return Row(children: [Expanded(child: label), controls]);
        }),
      ),
    );
  }

  bool _updateEdges(ScrollMetrics metrics) {
    if (metrics.axis != Axis.horizontal) return false;
    final left = metrics.extentBefore > 1;
    final right = metrics.extentAfter > 1;
    if (_showLeftEdge != left || _showRightEdge != right) {
      setState(() {
        _showLeftEdge = left;
        _showRightEdge = right;
      });
    }
    return false;
  }

  Widget _edgeFade({required bool left}) {
    final color = ChatReadingStyle.codeSurface(context);
    return Positioned(
      key: ValueKey(left ? 'chat-code-left-edge' : 'chat-code-right-edge'),
      left: left ? 0 : null,
      right: left ? null : 0,
      top: 0,
      bottom: 10,
      width: 14,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: left ? Alignment.centerLeft : Alignment.centerRight,
              end: left ? Alignment.centerRight : Alignment.centerLeft,
              colors: [color, color.withAlpha(0)],
            ),
          ),
        ),
      ),
    );
  }

  Widget _source(BuildContext context, BoxConstraints constraints) {
    final style = ChatReadingStyle.code(context);
    // Keep the text mounted when wrapping changes so native selection and
    // the answer's quote menu retain the unmodified source.
    final scroll = ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: SingleChildScrollView(
        controller: _horizontal,
        scrollDirection: Axis.horizontal,
        physics: _wrap ? const NeverScrollableScrollPhysics() : null,
        child: SizedBox(
          width: _wrap ? constraints.maxWidth : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
            child: widget.useAnswerSelection
                ? Text(widget.code, style: style)
                : SelectableText(widget.code, style: style),
          ),
        ),
      ),
    );
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (event) => _updateEdges(event.metrics),
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (event) => _updateEdges(event.metrics),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            Scrollbar(
              controller: _horizontal,
              thumbVisibility: !_wrap,
              interactive: true,
              child: scroll,
            ),
            if (!_wrap && _showLeftEdge) _edgeFade(left: true),
            if (!_wrap && _showRightEdge) _edgeFade(left: false),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.maybeOf(context);
    return Container(
      key: const Key('chat-code-surface'),
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: ChatReadingStyle.codeSurface(context),
        borderRadius: BorderRadius.circular(ChatReadingStyle.codeRadius),
        border: Border.all(color: ChatReadingStyle.codeBorder(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SelectionContainer.disabled(child: _header(context, strings)),
          if (_copyFailed)
            SelectionContainer.disabled(
              child: Semantics(
                liveRegion: true,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                  child: Text(
                    strings?.Chat_code_copy_failed ??
                        'Could not copy this code.',
                    key: const Key('chat-code-copy-error'),
                    style: ChatReadingStyle.metadata(context,
                        color: Theme.of(context).colorScheme.error),
                  ),
                ),
              ),
            ),
          Directionality(
            textDirection: TextDirection.ltr,
            child: LayoutBuilder(builder: _source),
          ),
        ],
      ),
    );
  }
}
