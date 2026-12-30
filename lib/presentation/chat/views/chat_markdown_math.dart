import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:gpt_markdown/custom_widgets/selectable_adapter.dart';
import 'package:swiftcomp/generated/l10n.dart';

import 'chat_reading_style.dart';

/// GptMarkdown puts both inline and display math inside auto-scaling
/// WidgetSpans. Use [standalone] when rendering outside the paragraph.
Widget buildChatMarkdownMath(
  BuildContext context,
  String tex,
  TextStyle textStyle,
  bool inline, {
  bool standalone = false,
}) {
  if (tex.trim().isEmpty) return const SizedBox.shrink();
  final size = textStyle.fontSize ?? 16;
  if (size <= 0) return const SizedBox.shrink();
  final formula = SelectableAdapter(
    // The adapter keeps the selection text for the lifetime of its render box.
    key: ValueKey(tex),
    selectedText: tex,
    child: SelectionContainer.disabled(
      child: Semantics(
        label: tex,
        excludeSemantics: true,
        child: Builder(builder: (context) {
          // Markdown caches the enclosing WidgetSpan across theme changes.
          final style = ChatReadingStyle.body(context).merge(textStyle);
          final scaler = standalone
              ? MediaQuery.textScalerOf(context)
              : TextScaler.noScaling;
          return Math.tex(
            tex,
            textStyle: style,
            textScaleFactor: scaler.scale(size) / size,
            mathStyle: inline ? MathStyle.text : MathStyle.display,
            onErrorFallback: (_) => Text(
              tex,
              textScaler: scaler,
              style: style.copyWith(fontFamily: 'monospace'),
            ),
          );
        }),
      ),
    ),
  );
  return Directionality(
    textDirection: TextDirection.ltr,
    child: inline
        ? _InlineEquation(formula)
        : _DisplayEquation(
            key: ValueKey(tex),
            tex: tex,
            embeddedSize: standalone ? null : size,
            child: formula,
          ),
  );
}

/// A horizontal viewport has no baseline of its own. Forward the actual
/// baseline from the math so fractions and subscripts align with the prose.
class _InlineEquation extends SingleChildRenderObjectWidget {
  _InlineEquation(Widget formula)
      : super(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            primary: false,
            child: _BaselineSource(child: formula),
          ),
        );

  @override
  _InlineViewport createRenderObject(BuildContext context) => _InlineViewport();
}

class _InlineViewport extends RenderProxyBox {
  late RenderBox source;

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      source.getDistanceToActualBaseline(baseline);
}

class _BaselineSource extends SingleChildRenderObjectWidget {
  const _BaselineSource({required super.child});

  @override
  RenderProxyBox createRenderObject(BuildContext context) {
    final source = RenderProxyBox();
    context.findAncestorRenderObjectOfType<_InlineViewport>()!.source = source;
    return source;
  }
}

class _DisplayEquation extends StatefulWidget {
  const _DisplayEquation({
    required super.key,
    required this.tex,
    required this.embeddedSize,
    required this.child,
  });

  final String tex;
  final double? embeddedSize;
  final Widget child;

  @override
  State<_DisplayEquation> createState() => _DisplayEquationState();
}

enum _CopyStatus { idle, copying, copied, failed }

class _DisplayEquationState extends State<_DisplayEquation> {
  final _scroll = ScrollController(keepScrollOffset: false);
  _CopyStatus _status = _CopyStatus.idle;
  Timer? _reset;

  @override
  void dispose() {
    _scroll.dispose();
    _reset?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    if (!mounted || _status == _CopyStatus.copying) return;
    _reset?.cancel();
    setState(() => _status = _CopyStatus.copying);
    try {
      await Clipboard.setData(ClipboardData(text: widget.tex));
      if (!mounted) return;
      setState(() => _status = _CopyStatus.copied);
      _reset = Timer(const Duration(seconds: 2), () {
        if (mounted) setState(() => _status = _CopyStatus.idle);
      });
    } catch (_) {
      if (mounted) setState(() => _status = _CopyStatus.failed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final strings = S.maybeOf(context);
    // Keep the copy target at 48 logical pixels after WidgetSpan scaling.
    final size = widget.embeddedSize;
    final scale = size == null
        ? 1.0
        : MediaQuery.textScalerOf(context).scale(size) / size;
    final target = 48 / scale;
    final copied = _status == _CopyStatus.copied;
    final copy = Semantics(
      liveRegion: true,
      child: IconButton(
        tooltip: copied
            ? strings?.Chat_copied ?? 'Copied'
            : strings?.Chat_copy_formula ?? 'Copy formula',
        onPressed: _status == _CopyStatus.copying ? null : _copy,
        icon: Icon(
          copied ? Icons.check_rounded : Icons.content_copy_rounded,
          size: ChatReadingStyle.iconSize / scale,
          color: copied ? colors.primary : colors.onSurfaceVariant,
        ),
        style: IconButton.styleFrom(
          minimumSize: Size.square(target),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
    );
    final equation = ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: Scrollbar(
        controller: _scroll,
        thumbVisibility: true,
        interactive: true,
        thickness: 3 / scale,
        child: SingleChildScrollView(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          padding:
              EdgeInsets.symmetric(vertical: 12 / scale, horizontal: 4 / scale),
          child: widget.child,
        ),
      ),
    );
    return Container(
      margin: EdgeInsets.symmetric(vertical: 6 / scale),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius:
            BorderRadius.circular(ChatReadingStyle.codeRadius / scale),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LayoutBuilder(builder: (context, constraints) {
            if (!constraints.hasBoundedWidth ||
                constraints.maxWidth < 3 * target) {
              return Column(children: [
                Center(child: equation),
                Align(alignment: Alignment.centerRight, child: copy),
              ]);
            }
            // Center short equations exactly. Long ones can reclaim the
            // leading gutter while leaving the copy action fixed on the right.
            return Stack(alignment: Alignment.centerRight, children: [
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Flexible(child: SizedBox(width: target)),
                ConstrainedBox(
                  constraints:
                      BoxConstraints(maxWidth: constraints.maxWidth - target),
                  child: equation,
                ),
                SizedBox(width: target),
              ]),
              copy,
            ]);
          }),
          if (_status == _CopyStatus.failed)
            SelectionContainer.disabled(
              child: Semantics(
                liveRegion: true,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 8) / scale,
                  child: Text(
                    strings?.Chat_copy_formula_failed ??
                        'Could not copy this formula.',
                    style:
                        ChatReadingStyle.metadata(context, color: colors.error),
                    textScaler: size == null ? null : TextScaler.noScaling,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
