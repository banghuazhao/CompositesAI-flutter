import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/util/NumberPrecisionHelper.dart';

class LaminateResultMetric {
  const LaminateResultMetric({
    required this.symbol,
    required this.value,
    required this.unit,
    this.label,
  });

  final String symbol;
  final double value;
  final String unit;
  final String? label;
}

/// Presents a few representative values ahead of the detailed solver output.
class LaminateResultSummary extends StatelessWidget {
  const LaminateResultSummary({
    super.key,
    required this.title,
    required this.unitSummary,
    required this.lengthUnit,
    required this.metrics,
    this.totalThickness,
    this.metricGroup,
  });

  final String title;
  final String unitSummary;
  final String lengthUnit;
  final List<LaminateResultMetric> metrics;
  final double? totalThickness;
  final String? metricGroup;

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final precision =
        context.select((NumberPrecisionHelper settings) => settings.precision);
    final decimal = NumberFormat.decimalPattern(
      Localizations.localeOf(context).toLanguageTag(),
    )..maximumSignificantDigits = precision + 1;
    String format(double value) {
      final magnitude = value.abs();
      return magnitude == 0 || (magnitude >= 1e-4 && magnitude < 1e6)
          ? decimal.format(value)
          : value.toStringAsExponential(precision);
    }

    final thickness = totalThickness;
    final group = metricGroup;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(title, style: theme.textTheme.headlineSmall),
              ),
              const SizedBox(height: 4),
              Text(
                unitSummary,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (metrics.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 14,
                      runSpacing: 4,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            strings.Calculator_result_summary,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        if (thickness != null &&
                            thickness.isFinite &&
                            thickness > 0)
                          Text(
                            strings.Calculator_total_thickness(
                              format(thickness),
                              lengthUnit,
                            ),
                            style: theme.textTheme.bodyMedium,
                          ),
                      ],
                    ),
                  ),
                  if (group != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      group,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                  const SizedBox(height: 8),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      const gap = 8.0;
                      final minimum =
                          MediaQuery.textScalerOf(context).scale(102);
                      final columns =
                          ((constraints.maxWidth + gap) / (minimum + gap))
                              .floor()
                              .clamp(1, metrics.length);
                      final itemWidth =
                          (constraints.maxWidth - (columns - 1) * gap) /
                              columns;
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final metric in metrics)
                            SizedBox(
                              width: itemWidth,
                              child: _MetricTile(
                                metric: metric,
                                value: format(metric.value),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 16, 2, 0),
          child: Semantics(
            header: true,
            child: Text(
              strings.Calculator_result_details,
              style: theme.textTheme.titleMedium,
            ),
          ),
        ),
      ],
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.metric, required this.value});

  final LaminateResultMetric metric;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final label = metric.label;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              metric.symbol,
              style:
                  theme.textTheme.labelLarge?.copyWith(color: scheme.primary),
            ),
            if (label != null)
              Text(
                label,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            const SizedBox(height: 5),
            Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            Text(
              metric.unit,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
