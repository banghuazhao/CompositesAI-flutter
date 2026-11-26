import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';

import '../../../util/app_theme.dart';

class ChatHero extends StatelessWidget {
  const ChatHero({
    super.key,
    required this.title,
    this.eyebrow,
    this.description,
    this.expanded = false,
  });

  final String title;
  final String? eyebrow;
  final String? description;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final ink = Color.lerp(scheme.onPrimaryContainer, const Color(0xFF171835),
        theme.brightness == Brightness.dark ? 1 : 0.55)!;

    return LayoutBuilder(builder: (context, constraints) {
      final showInlineArt =
          !expanded && constraints.maxWidth >= 290 && textScale <= 1.3;
      final artWidth = math.min(164.0, constraints.maxWidth * 0.36);
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: AlignmentDirectional.topStart,
            end: AlignmentDirectional.bottomEnd,
            colors: [ink, Color.lerp(ink, const Color(0xFF5149B1), 0.43)!],
          ),
          borderRadius: BorderRadius.circular(AppRadii.lg),
        ),
        child: Stack(
          children: [
            if (showInlineArt)
              PositionedDirectional(
                top: 0,
                bottom: 0,
                end: 4,
                width: artWidth,
                child: const _LaminateIllustration(),
              ),
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                AppSpacing.lg,
                expanded ? AppSpacing.lg : AppSpacing.md + 4,
                showInlineArt ? artWidth + AppSpacing.xs : AppSpacing.lg,
                expanded ? AppSpacing.lg : AppSpacing.md + 4,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (expanded)
                    const SizedBox(
                      height: 146,
                      width: double.infinity,
                      child: _LaminateIllustration(),
                    ),
                  if (eyebrow != null) ...[
                    Text(
                      eyebrow!,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: const Color(0xFFC9C7FF),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                  ],
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: (expanded
                              ? theme.textTheme.headlineMedium
                              : theme.textTheme.headlineSmall)
                          ?.copyWith(
                        color: Colors.white,
                        height: 1.13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                  if (description != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      description!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: const Color(0xFFE1E2F8),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    });
  }
}

class _LaminateIllustration extends StatelessWidget {
  const _LaminateIllustration();

  @override
  Widget build(BuildContext context) => const ExcludeSemantics(
        child: CustomPaint(painter: _LaminatePainter()),
      );
}

class _LaminatePainter extends CustomPainter {
  const _LaminatePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 152, size.height / 124);
    canvas.translate(
        (size.width - 152 * scale) / 2, (size.height - 124 * scale) / 2);
    canvas.scale(scale);

    final grid = Paint()..color = const Color(0x30C9C7FF);
    for (var row = 12.0; row <= 112; row += 10) {
      for (var column = 11.0; column <= 141; column += 10) {
        canvas.drawCircle(Offset(column, row), 0.65, grid);
      }
    }

    final outline = Paint()
      ..color = const Color(0xFFA7B1F7).withValues(alpha: 0.47)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.75;
    canvas.drawLine(const Offset(14, 62), const Offset(14, 98), outline);
    canvas.drawLine(const Offset(138, 35), const Offset(138, 71), outline);
    for (final point in [const Offset(14, 98), const Offset(138, 35)]) {
      canvas.drawCircle(point, 2, outline);
    }

    _drawPly(canvas, 40, const Color(0xFF42478A), alongLength: true);
    _drawPly(canvas, 22, const Color(0xFF5E5BB4), alongLength: false);
    _drawPly(canvas, 4, const Color(0xFF8783DF), alongLength: true);
  }

  void _drawPly(Canvas canvas, double y, Color color,
      {required bool alongLength}) {
    final left = Offset(23, 46 + y);
    final back = Offset(83, 21 + y);
    final right = Offset(132, 39 + y);
    final front = Offset(73, 64 + y);
    const thickness = Offset(0, 4);
    final edge = Path()
      ..addPolygon([
        left,
        front,
        right,
        right + thickness,
        front + thickness,
        left + thickness
      ], true);
    canvas.drawPath(
        edge, Paint()..color = Color.lerp(color, Colors.black, 0.3)!);

    final face = Path()..addPolygon([left, back, right, front], true);
    canvas.drawPath(face, Paint()..color = color);
    final line = Paint()
      ..color = const Color(0xFFDFE0FF).withValues(alpha: 0.55)
      ..strokeWidth = 0.65;
    for (var i = 1; i < 10; i++) {
      final t = i / 10;
      canvas.drawLine(
        Offset.lerp(left, alongLength ? front : back, t)!,
        Offset.lerp(alongLength ? back : front, right, t)!,
        line,
      );
    }
    line.style = PaintingStyle.stroke;
    canvas.drawPath(face, line);
  }

  @override
  bool shouldRepaint(covariant _LaminatePainter oldDelegate) => false;
}

@Preview(name: 'Chat welcome', group: 'Chat', size: Size(370, 160))
Widget chatHeroPreview() => const ChatHero(
      eyebrow: 'Welcome',
      title: 'What are you working on?',
    );
