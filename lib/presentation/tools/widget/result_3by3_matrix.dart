import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/util/NumberPrecisionHelper.dart';

import '../model/unit_system.dart';

class Result3By3Matrix extends StatelessWidget {
  const Result3By3Matrix({
    super.key,
    required this.matrixList,
    required this.title,
    this.unit = '',
  });

  final String title;

  /// Unit shown after the title, e.g. "A Matrix (N/mm)".
  final String unit;
  final List<List<double>> matrixList;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final precision =
        context.select((NumberPrecisionHelper settings) => settings.precision);
    final valueStyle = theme.textTheme.bodySmall?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Padding(
                padding: const EdgeInsets.only(left: 2, bottom: 10),
                child: Text(
                  withUnit(title, unit),
                  style: theme.textTheme.titleMedium,
                ),
              ),
            ),
            LayoutBuilder(
              builder: (context, constraints) {
                final minWidth = MediaQuery.textScalerOf(context).scale(88) * 3;
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: math.max(constraints.maxWidth, minWidth),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Table(
                        border: TableBorder(
                          horizontalInside:
                              BorderSide(color: scheme.outlineVariant),
                          verticalInside:
                              BorderSide(color: scheme.outlineVariant),
                        ),
                        children: [
                          for (final row in matrixList)
                            TableRow(
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerLow,
                              ),
                              children: [
                                for (final value in row)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 10,
                                    ),
                                    child: Text(
                                      value == 0
                                          ? '0'
                                          : value.toStringAsExponential(
                                              precision,
                                            ),
                                      style: valueStyle,
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
