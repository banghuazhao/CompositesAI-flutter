import 'dart:math' as math;
import 'dart:ui' show FontFeature, SemanticsRole;

import 'package:flutter/material.dart';
import 'package:gpt_markdown/custom_widgets/markdown_config.dart';
import 'package:gpt_markdown/gpt_markdown.dart';

import 'chat_reading_style.dart';

/// Keeps cells in the answer's selection area and reuses its inline Markdown
/// configuration, including custom equation, link and citation builders.
Widget buildChatMarkdownTable(
  BuildContext context,
  List<CustomTableRow> rows,
  TextStyle textStyle,
  GptMarkdownConfig config,
) {
  final columns = rows.fold(0, (n, row) => math.max(n, row.fields.length));
  if (columns == 0) return const SizedBox.shrink();
  // GptMarkdown puts the entire table in a WidgetSpan. Flutter scales the span
  // (and its available width) already, including for large accessibility text.
  final cellConfig = config.copyWith(textScaler: TextScaler.noScaling);
  return MediaQuery.withNoTextScaling(
      child: LayoutBuilder(builder: (context, constraints) {
    final width = constraints.hasBoundedWidth
        ? constraints.maxWidth
        : MediaQuery.sizeOf(context).width;
    if (width <= 0) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final body = ChatReadingStyle.body(context).merge(textStyle).copyWith(
      fontSize: 15,
      height: 1.45,
      fontFeatures: [
        ...?textStyle.fontFeatures,
        const FontFeature.tabularFigures()
      ],
    );
    final header = body.copyWith(fontWeight: FontWeight.w600);
    // Spend less width on padding before requiring a horizontal gesture.
    final inset = (width / columns * .07).clamp(7.0, 12.0);
    final widths = _columnWidths(
      rows,
      columns,
      width,
      inset,
      body,
      header,
      config.textDirection,
    );
    final table = Table(
      key: const Key('chat-markdown-table'),
      textDirection: config.textDirection,
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      columnWidths: {
        for (final entry in widths.indexed)
          entry.$1: FixedColumnWidth(entry.$2),
      },
      border: TableBorder(
        horizontalInside: BorderSide(color: colors.outlineVariant),
        verticalInside:
            BorderSide(color: colors.outlineVariant.withValues(alpha: .6)),
      ),
      children: [
        for (final (index, row) in rows.indexed)
          TableRow(
            decoration: BoxDecoration(
              color: row.isHeader
                  ? ChatReadingStyle.codeHeader(context)
                  : index.isEven
                      ? colors.surfaceContainerLow
                      : colors.surface,
            ),
            children: [
              for (var i = 0; i < columns; i++)
                if (i < row.fields.length)
                  _cell(context, row.fields[i], row.isHeader, cellConfig,
                      row.isHeader ? header : body, inset)
                else
                  const SizedBox.shrink(),
            ],
          ),
      ],
    );
    final extent = widths.reduce((a, b) => a + b) - width;
    final radius = BorderRadius.circular(ChatReadingStyle.codeRadius);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: colors.outlineVariant),
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: extent > .01
              ? Directionality(
                  textDirection: config.textDirection,
                  child: _ScrollableTable(extent: extent, child: table),
                )
              : table,
        ),
      ),
    );
  }));
}

Widget _cell(BuildContext context, CustomTableField field, bool isHeader,
    GptMarkdownConfig config, TextStyle style, double inset) {
  final text = field.data.trim();
  final cell = Padding(
    padding: EdgeInsets.symmetric(horizontal: inset, vertical: 10),
    child: text.isEmpty
        ? const SizedBox.shrink()
        : MdWidget(context, text, false,
            config: config.copyWith(style: style, textAlign: field.alignment)),
  );
  return isHeader
      ? Semantics(role: SemanticsRole.columnHeader, child: cell)
      : cell;
}

/// Measure text rather than asking inline widgets (notably equations) for
/// intrinsic dimensions. Only prose columns give up space to fit a viewport.
List<double> _columnWidths(
  List<CustomTableRow> rows,
  int columns,
  double viewport,
  double inset,
  TextStyle body,
  TextStyle header,
  TextDirection direction,
) {
  if (columns == 1) return [viewport];
  final em = body.fontSize!;
  final cap = math.min(viewport, (viewport * .68).clamp(14 * em, 24 * em));
  final widths = List.filled(columns, math.min(cap, 64.0));
  final painter = TextPainter(
    textDirection: direction,
    maxLines: 1,
  );
  for (final row in rows) {
    for (final (index, field) in row.fields.indexed) {
      if (widths[index] >= cap) continue;
      painter.text = TextSpan(
          text: field.data.trim(), style: row.isHeader ? header : body);
      painter.layout(maxWidth: cap);
      final padded = painter.width.ceilToDouble() + 2 * inset;
      widths[index] = math.max(widths[index], math.min(cap, padded));
    }
  }
  painter.dispose();
  final ideal = widths.reduce((a, b) => a + b);
  if (ideal <= viewport) {
    final extra = (viewport - ideal) / columns;
    return [for (final width in widths) width + extra];
  }
  final minimum = [
    for (final width in widths) math.min(width, 8 * em + 2 * inset),
  ];
  final floor = minimum.reduce((a, b) => a + b);
  if (floor > viewport) return widths;
  final fraction = (viewport - floor) / (ideal - floor);
  return [
    for (var i = 0; i < columns; i++)
      minimum[i] + (widths[i] - minimum[i]) * fraction,
  ];
}

class _ScrollableTable extends StatefulWidget {
  const _ScrollableTable({required this.extent, required this.child});

  final double extent;
  final Widget child;

  @override
  State<_ScrollableTable> createState() => _ScrollableTableState();
}

class _ScrollableTableState extends State<_ScrollableTable> {
  final _controller = ScrollController(keepScrollOffset: false);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shadow = Theme.of(context).colorScheme.shadow.withValues(alpha: .15);
    Widget edge({required bool start}) => PositionedDirectional(
          key: Key(start ? 'chat-table-start-edge' : 'chat-table-end-edge'),
          start: start ? 0 : null,
          end: start ? null : 0,
          top: 0,
          bottom: 0,
          width: 16,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: AlignmentDirectional.centerStart,
                  end: AlignmentDirectional.centerEnd,
                  colors: start
                      ? [shadow, Colors.transparent]
                      : [Colors.transparent, shadow],
                ),
              ),
            ),
          ),
        );
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, child) {
        final offset = _controller.hasClients ? _controller.offset : 0.0;
        return Stack(
          children: [
            child!,
            if (offset > .5) edge(start: true),
            if (offset < widget.extent - .5) edge(start: false),
          ],
        );
      },
      child: Scrollbar(
        controller: _controller,
        thumbVisibility: true,
        thickness: 4,
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: SingleChildScrollView(
            key: const Key('chat-markdown-table-scroll'),
            controller: _controller,
            scrollDirection: Axis.horizontal,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
