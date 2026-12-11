import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../../tools/widget/layup_preview.dart';
import '../model/chat_layup.dart';

/// Shows layup diagrams found in a finished answer, with no extra AI request.
class ChatLayupPreviews extends StatelessWidget {
  const ChatLayupPreviews({super.key, required this.content});

  final String content;

  @override
  Widget build(BuildContext context) {
    final layups = findChatLayups(content);
    if (layups.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < layups.length; index++)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: _LayupCard(
              key: ValueKey('chat-layup-preview-$index'),
              layup: layups[index],
            ),
          ),
      ],
    );
  }
}

class _LayupCard extends StatelessWidget {
  const _LayupCard({super.key, required this.layup});

  final ChatLayup layup;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final strings = S.maybeOf(context);
    final thickness = layup.thickness;
    final visible = layup.angles.take(LayupPreview.maxVisibleAngles).toList();

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          border: Border.all(color: colors.outlineVariant),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(strings?.Chat_layup_preview ?? 'Layup preview',
                  style: theme.textTheme.titleSmall),
              Text(layup.notation, style: theme.textTheme.bodySmall),
              const SizedBox(height: 10),
              SizedBox(
                height: visible.length * _PlyDiagram.plyHeight,
                child: CustomPaint(
                  painter: _PlyDiagram(
                    angles: visible,
                    background: colors.surfaceContainerHighest,
                    lines: colors.onSurfaceVariant,
                    outline: colors.outlineVariant,
                  ),
                ),
              ),
              LayupPreview(layups: layup.angles),
              if (thickness != null)
                Text(
                  strings?.Chat_layup_ply_thickness(
                          thickness.value, thickness.unit) ??
                      'Ply thickness: ${thickness.value} ${thickness.unit}',
                  style: theme.textTheme.bodySmall,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Draws one strip per ply, starting at the top. Positive angles are measured
/// counterclockwise from the horizontal axis despite the canvas's downward y.
class _PlyDiagram extends CustomPainter {
  const _PlyDiagram({
    required this.angles,
    required this.background,
    required this.lines,
    required this.outline,
  });

  static const double plyHeight = 12;
  static const _lineSpacing = 7.0;

  final List<double> angles;
  final Color background;
  final Color lines;
  final Color outline;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 1) return;
    final fill = Paint()..color = background;
    final stroke = Paint()
      ..color = outline
      ..strokeWidth = 0.75
      ..style = PaintingStyle.stroke;
    final fibers = Paint()
      ..color = lines.withValues(alpha: 0.62)
      ..strokeWidth = 0.8;
    final extent = size.width / 2 + plyHeight;

    for (var ply = 0; ply < angles.length; ply++) {
      final strip = RRect.fromRectAndRadius(
        Rect.fromLTWH(
            0.5, ply * plyHeight + 0.5, size.width - 1, plyHeight - 2),
        const Radius.circular(2),
      );
      canvas.drawRRect(strip, fill);
      final radians = angles[ply] * math.pi / 180;
      final direction = Offset(math.cos(radians), -math.sin(radians));
      final perpendicular = Offset(-direction.dy, direction.dx);
      canvas.save();
      canvas.clipRRect(strip);
      for (var offset = -extent; offset <= extent; offset += _lineSpacing) {
        final middle = strip.center + perpendicular * offset;
        canvas.drawLine(
          middle - direction * extent,
          middle + direction * extent,
          fibers,
        );
      }
      canvas.restore();
      canvas.drawRRect(strip, stroke);
    }
  }

  @override
  bool shouldRepaint(_PlyDiagram oldDelegate) =>
      !listEquals(oldDelegate.angles, angles) ||
      oldDelegate.background != background ||
      oldDelegate.lines != lines ||
      oldDelegate.outline != outline;
}
