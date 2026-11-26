import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/util/NumberPrecisionHelper.dart';
import 'package:swiftcomp/util/result_precision.dart';

import 'settings_components.dart';

class ResultPrecisionPage extends StatelessWidget {
  const ResultPrecisionPage({super.key});

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(strings.Result_Precision)),
      body: Consumer<NumberPrecisionHelper>(
        builder: (context, precision, _) => SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: SettingsGroup(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: colors.primaryContainer,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                  horizontal: 12,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    123456789.toStringAsExponential(
                                        precision.precision),
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      color: colors.onPrimaryContainer,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures()
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                IconButton.outlined(
                                  icon: const Icon(Icons.remove),
                                  tooltip: '${strings.Result_Precision} −',
                                  onPressed: precision.precision >
                                          ResultPrecision.minimum
                                      ? () =>
                                          precision.set(precision.precision - 1)
                                      : null,
                                ),
                                Flexible(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 24),
                                    child: Text(
                                      precision.precision.toString(),
                                      style: theme.textTheme.titleMedium,
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                ),
                                IconButton.outlined(
                                  icon: const Icon(Icons.add),
                                  tooltip: '${strings.Result_Precision} +',
                                  onPressed: precision.precision <
                                          ResultPrecision.maximum
                                      ? () =>
                                          precision.set(precision.precision + 1)
                                      : null,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
