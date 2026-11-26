import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../model/unit_system.dart';
import 'calculator_validation_localization.dart';

/// Numeric input used by the calculator cards.
///
/// The field shows its unit next to the label and re-reads [value] whenever
/// [revision] changes, which is how values picked from the material library
/// appear in fields the user may already have edited.
class NumberField extends StatelessWidget {
  const NumberField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.unit = '',
    this.errorText,
    this.revision = 0,
    this.signed = false,
    this.showExactValue = false,
  });

  final String label;
  final String unit;
  final double? value;
  final ValueChanged<double?> onChanged;
  final String? errorText;
  final int revision;
  final bool signed;
  final bool showExactValue;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      key: ValueKey('$label#$revision'),
      initialValue: showExactValue
          ? value?.toString().replaceFirst(RegExp(r'\.0$'), '')
          : formatInputNumber(value),
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      keyboardType: TextInputType.numberWithOptions(
        decimal: true,
        signed: signed,
      ),
      decoration: InputDecoration(
        isDense: true,
        contentPadding: const EdgeInsets.all(12),
        labelText: withUnit(label, unit),
        errorText: localizeCalculatorValidation(context, errorText),
        errorMaxLines: 2,
      ),
      onChanged: (text) => onChanged(double.tryParse(text.trim())),
    );
  }
}

/// Formats a value for an input field without float noise: 181, 0.28, 2.25e-5.
String formatInputNumber(double? value) {
  if (value == null) return '';
  if (value == 0) return '0';
  final magnitude = value.abs();
  if (magnitude < 1e-3 || magnitude >= 1e7) {
    return _trimExponential(value.toStringAsExponential(4));
  }
  // Six significant digits keep unit conversions readable (26.2517).
  final text = double.parse(value.toStringAsPrecision(6)).toString();
  return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
}

String _trimExponential(String text) {
  final parts = text.split('e');
  var mantissa = parts.first;
  if (mantissa.contains('.')) {
    mantissa = mantissa
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }
  return '${mantissa}e${parts.last.replaceFirst('+', '')}';
}

/// Card with a title row, optional help dialog and optional trailing action,
/// shared by the calculator input sections.
class InputCard extends StatelessWidget {
  const InputCard({
    super.key,
    required this.title,
    required this.children,
    this.help,
    this.action,
  });

  final String title;
  final Widget? help;
  final Widget? action;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = S.maybeOf(context);
    final information = help == null
        ? null
        : IconButton(
            tooltip: '${strings?.Description ?? 'Description'} · $title',
            onPressed: () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: Text(title),
                scrollable: true,
                content: help,
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(
                      MaterialLocalizations.of(context).closeButtonLabel,
                    ),
                  ),
                ],
              ),
            ),
            icon: const Icon(Icons.info_outline_rounded, size: 18),
            color: theme.colorScheme.onSurfaceVariant,
          );
    final action = this.action;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final stackAction = action != null &&
                    constraints.maxWidth <
                        MediaQuery.textScalerOf(context).scale(240);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                title,
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                          ),
                          if (information != null) information,
                          if (action != null && !stackAction) action,
                        ],
                      ),
                    ),
                    if (stackAction) action,
                  ],
                );
              },
            ),
            const SizedBox(height: 4),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Pairs input fields when there is room for their labels and values.
class FieldGrid extends StatelessWidget {
  const FieldGrid({super.key, required this.fields});

  final List<Widget> fields;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      const gap = 10.0;
      final pair =
          constraints.maxWidth >= MediaQuery.textScalerOf(context).scale(238);
      final fieldWidth =
          pair ? (constraints.maxWidth - gap) / 2 : constraints.maxWidth;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final field in fields) SizedBox(width: fieldWidth, child: field),
        ],
      );
    });
  }
}
