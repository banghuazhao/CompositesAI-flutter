import 'package:composite_calculator/composite_calculator.dart';
import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';

import 'number_field.dart';

class AnalysisTypeRow extends StatelessWidget {
  const AnalysisTypeRow({
    super.key,
    required this.analysisType,
    required this.onChanged,
  });

  final AnalysisType analysisType;
  final ValueChanged<AnalysisType> onChanged;

  @override
  Widget build(BuildContext context) {
    final strings = S.maybeOf(context);
    final theme = Theme.of(context);
    String label(AnalysisType value) => switch (value) {
          AnalysisType.elastic =>
            strings?.Calculator_analysis_elastic ?? value.name,
          AnalysisType.thermalElastic =>
            strings?.Calculator_analysis_thermal ?? value.name,
        };
    return InputCard(
      title: strings?.Calculator_analysis_type ?? 'Analysis type',
      children: [
        InputDecorator(
          decoration: const InputDecoration(
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 12),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<AnalysisType>(
              value: analysisType,
              isExpanded: true,
              itemHeight: null,
              icon: const Icon(Icons.expand_more_rounded, size: 20),
              style: theme.textTheme.bodyMedium,
              borderRadius: BorderRadius.circular(12),
              onChanged: (value) {
                if (value != null) onChanged(value);
              },
              items: [
                for (final value in AnalysisType.values)
                  DropdownMenuItem(
                    value: value,
                    child: Text(label(value)),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
