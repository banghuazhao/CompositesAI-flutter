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
    this.action,
    this.illustrationHeight = 146,
  });

  final String title;
  final String? eyebrow;
  final String? description;
  final bool expanded;
  final Widget? action;
  final double illustrationHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (expanded) ...[
          SizedBox(
            height: illustrationHeight,
            width: double.infinity,
            child: const _LaminateIllustration(annotated: true),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (eyebrow != null) ...[
          Text(
            eyebrow!,
            maxLines: expanded ? null : 1,
            overflow: expanded ? null : TextOverflow.ellipsis,
            style: theme.textTheme.labelLarge?.copyWith(
              color: expanded ? const Color(0xFFC9C7FF) : scheme.primary,
            ),
          ),
          const SizedBox(height: AppSpacing.xxs),
        ],
        Semantics(
          header: true,
          child: Text(
            title,
            style: theme.textTheme.headlineMedium?.copyWith(
              color: expanded ? Colors.white : scheme.onSurface,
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
              color:
                  expanded ? const Color(0xFFE1E2F8) : scheme.onSurfaceVariant,
            ),
          ),
        ],
        if (action != null) ...[
          const SizedBox(height: AppSpacing.md),
          SizedBox(width: double.infinity, child: action),
        ],
      ],
    );

    if (!expanded) {
      return LayoutBuilder(builder: (context, constraints) {
        if (constraints.maxWidth < 300 || textScale > 1.3) return heading;
        return Row(
          children: [
            Expanded(child: heading),
            SizedBox(
              width: math.min(120, constraints.maxWidth * .33),
              height: 88,
              child: const _LaminateIllustration(),
            ),
          ],
        );
      });
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF443C9A), Color(0xFF252658), Color(0xFF141932)],
          stops: [0, .52, 1],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: heading,
      ),
    );
  }
}

class _LaminateIllustration extends StatelessWidget {
  const _LaminateIllustration({this.annotated = false});

  final bool annotated;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: CustomPaint(
          painter: _LaminatePainter(
              annotated, Theme.of(context).textTheme.labelMedium?.fontFamily),
        ),
      );
}

class _LaminatePainter extends CustomPainter {
  const _LaminatePainter(this.annotated, this.fontFamily);

  final String? fontFamily;

  final bool annotated;

  static const _plies = [
    (0, Color(0xFFADA8FF)),
    (45, Color(0xFF7672E5)),
    (-45, Color(0xFF3EBAAE)),
    (90, Color(0xFF5454B1)),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final scale =
        math.min(size.width / (annotated ? 300 : 190), size.height / 150);
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    final grid = Paint()..color = const Color(0x38B8C5FF);
    final extent = annotated ? 14 : 9;
    for (var y = -6; y <= 6; y++) {
      for (var x = -extent; x <= extent; x++) {
        canvas.drawCircle(Offset(x * 10, y * 11), .7, grid);
      }
    }
    for (var i = _plies.length - 1; i >= 0; i--) {
      final (angle, color) = _plies[i];
      canvas.save();
      canvas.translate(0, i * 23 - 36);
      _drawPly(canvas, angle, color);
      if (annotated) _drawLabel(canvas, angle, right: i.isEven);
      canvas.restore();
    }
  }

  void _drawLabel(Canvas canvas, int angle, {required bool right}) {
    final sign = right ? 1.0 : -1.0;
    final line = Paint()
      ..color = const Color(0xBBB7C7FF)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(88 * sign, 0), Offset(105 * sign, 0), line);
    canvas.drawCircle(Offset(88 * sign, 0), 2, line);
    final label = TextPainter(
      text: TextSpan(
        text: '$angle°',
        style: TextStyle(
          fontFamily: fontFamily,
          color: const Color(0xFFE0E4FF),
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(
        canvas, Offset(right ? 111 : -111 - label.width, -label.height / 2));
    label.dispose();
  }

  void _drawPly(Canvas canvas, int angle, Color color) {
    const left = Offset(-88, 0);
    const back = Offset(13, -33);
    const right = Offset(88, 0);
    const front = Offset(-13, 33);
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
        edge, Paint()..color = Color.lerp(color, Colors.black, .46)!);
    final face = Path()..addPolygon([left, back, right, front], true);
    canvas.drawPath(
        face,
        Paint()
          ..shader = LinearGradient(
            colors: [
              Color.lerp(color, Colors.white, .3)!,
              color,
              Color.lerp(color, Colors.black, .25)!,
            ],
            stops: const [0, .38, 1],
          ).createShader(face.getBounds()));

    // Project the parallel fibers onto each ply in the exploded stack.
    final fiber = Paint()
      ..color = const Color(0x83FFFFFF)
      ..strokeWidth = .65;
    canvas.save();
    canvas.clipPath(face);
    final direction = switch (angle) {
      0 => back - left,
      45 => back - front,
      -45 => right - left,
      _ => front - left,
    };
    canvas.rotate(direction.direction);
    for (var i = -23; i <= 23; i++) {
      canvas.drawLine(Offset(-96, i * 4), Offset(96, i * 4), fiber);
    }
    canvas.restore();
    canvas.drawPath(
        face,
        fiber
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1);
  }

  @override
  bool shouldRepaint(_LaminatePainter oldDelegate) =>
      oldDelegate.annotated != annotated ||
      oldDelegate.fontFamily != fontFamily;
}

@Preview(name: 'Chat welcome', group: 'Chat', size: Size(370, 160))
Widget chatHeroPreview() => const ChatHero(
      eyebrow: 'Welcome',
      title: 'What are you working on?',
    );
