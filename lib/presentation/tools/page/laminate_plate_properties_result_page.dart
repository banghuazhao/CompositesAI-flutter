import 'package:composite_calculator/composite_calculator.dart';
import 'package:composite_calculator/models/in-plane-properties.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/tools/widget/result_3by3_matrix.dart';
import 'package:swiftcomp/presentation/settings/views/result_precision_page.dart';
import 'package:swiftcomp/util/NumberPrecisionHelper.dart';

import '../widget/calculator_form.dart';
import '../model/calc_report.dart';
import '../model/unit_system.dart';
import '../widget/laminate_result_summary.dart';
import '../widget/number_field.dart';
import '../widget/report_export_button.dart';

class LaminatePlatePropertiesResultPage extends StatefulWidget {
  final LaminatePlatePropertiesOutput output;
  final List<ReportSection> inputs;

  /// Full stack thickness in the length unit used for the calculation.
  final double? totalThickness;

  /// Whether the actual solved stacking sequence is symmetric about its midplane.
  final bool? isSymmetric;

  const LaminatePlatePropertiesResultPage({
    super.key,
    required this.output,
    this.inputs = const [],
    this.totalThickness,
    this.isSymmetric,
  });

  @override
  _LaminatePlatePropertiesResultPageState createState() =>
      _LaminatePlatePropertiesResultPageState();
}

class _LaminatePlatePropertiesResultPageState
    extends State<LaminatePlatePropertiesResultPage> {
  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final units = context.watch<UnitSettings>().units;
    final symmetric = widget.isSymmetric == true;
    final inPlane = widget.output.inPlaneProperties;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          icon: const Icon(Icons.arrow_back_ios_outlined, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          ReportExportButton(buildReport: _buildReport),
          IconButton(
            tooltip: strings.Result_Precision,
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) => const ResultPrecisionPage(),
              ),
            ),
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
        title: Text(strings.Results),
      ),
      body: SafeArea(
        top: false,
        child: CalculatorSections(
          header: LaminateResultSummary(
            title: strings.Laminate_plate_properties,
            unitSummary: units.summary,
            totalThickness: widget.totalThickness,
            lengthUnit: units.length,
            metricGroup:
                symmetric ? strings.Calculator_effective_in_plane_moduli : null,
            metrics: symmetric
                ? [
                    for (final (symbol, value) in [
                      ('E1', inPlane.E1),
                      ('E2', inPlane.E2),
                      ('G12', inPlane.G12),
                    ])
                      LaminateResultMetric(
                        symbol: symbol,
                        value: value,
                        unit: units.modulus,
                      ),
                  ]
                : [
                    if (widget.output.A.firstOrNull?.firstOrNull
                        case final a11?)
                      LaminateResultMetric(
                        symbol: 'A11',
                        label: strings.Calculator_plate_extension_stiffness,
                        value: a11,
                        unit: units.aMatrix,
                      ),
                    if (widget.output.D.firstOrNull?.firstOrNull
                        case final d11?)
                      LaminateResultMetric(
                        symbol: 'D11',
                        label: strings.Calculator_plate_bending_stiffness,
                        value: d11,
                        unit: units.dMatrix,
                      ),
                  ],
          ),
          sections: resultList,
        ),
      ),
    );
  }

  CalcReport _buildReport() {
    final units = context.read<UnitSettings>().units;
    ValuesSection properties(String title, InPlaneProperties p) {
      return ValuesSection(title, [
        ReportEntry('E1', p.E1, units.modulus),
        ReportEntry('E2', p.E2, units.modulus),
        ReportEntry('G12', p.G12, units.modulus),
        ReportEntry('ν12', p.nu12),
        ReportEntry('η12,1', p.eta121),
        ReportEntry('η12,2', p.eta122),
        if (p.analysisType == AnalysisType.thermalElastic) ...[
          ReportEntry('ɑ11', p.alpha11, units.cte),
          ReportEntry('ɑ22', p.alpha22, units.cte),
          ReportEntry('ɑ12', p.alpha12, units.cte),
        ],
      ]);
    }

    return CalcReport(
      title: S.of(context).Laminate_plate_properties,
      units: units,
      inputs: widget.inputs,
      results: [
        MatrixSection('A Matrix', widget.output.A, unit: units.aMatrix),
        MatrixSection('B Matrix', widget.output.B, unit: units.bMatrix),
        MatrixSection('D Matrix', widget.output.D, unit: units.dMatrix),
        properties('In-plane properties', widget.output.inPlaneProperties),
        properties('Flexural properties', widget.output.flexuralProperties),
      ],
      notes: const [
        'In-plane and flexural properties are valid for symmetric laminates only.',
      ],
    );
  }

  List<Widget> get resultList {
    final units = context.watch<UnitSettings>().units;
    return [
      Result3By3Matrix(
        title: "A Matrix",
        matrixList: widget.output.A,
        unit: units.aMatrix,
      ),
      Result3By3Matrix(
        title: "B Matrix",
        matrixList: widget.output.B,
        unit: units.bMatrix,
      ),
      Result3By3Matrix(
        title: "D Matrix",
        matrixList: widget.output.D,
        unit: units.dMatrix,
      ),
      InPlanePropertiesWidget(
        title: "In-Plane Properties",
        explain: "In-plane properties are valid for symmetric laminates.",
        inPlaneProperties: widget.output.inPlaneProperties,
      ),
      InPlanePropertiesWidget(
        title: "Flexural Properties",
        explain: "Flexural properties are valid for symmetric laminates.",
        inPlaneProperties: widget.output.flexuralProperties,
      )
    ];
  }
}

class InPlanePropertiesWidget extends StatelessWidget {
  final String title;
  final String? explain;
  final InPlaneProperties inPlaneProperties;

  const InPlanePropertiesWidget({
    super.key,
    required this.title,
    required this.explain,
    required this.inPlaneProperties,
  });

  @override
  Widget build(BuildContext context) {
    final units = context.watch<UnitSettings>().units;
    final precision =
        context.select((NumberPrecisionHelper settings) => settings.precision);
    final theme = Theme.of(context);
    final values = [
      (withUnit('E1', units.modulus), inPlaneProperties.E1),
      (withUnit('E2', units.modulus), inPlaneProperties.E2),
      (withUnit('G12', units.modulus), inPlaneProperties.G12),
      ('ν12', inPlaneProperties.nu12),
      ('η12,1', inPlaneProperties.eta121),
      ('η12,2', inPlaneProperties.eta122),
      if (inPlaneProperties.analysisType == AnalysisType.thermalElastic) ...[
        (withUnit('ɑ11', units.cte), inPlaneProperties.alpha11),
        (withUnit('ɑ22', units.cte), inPlaneProperties.alpha22),
        (withUnit('ɑ12', units.cte), inPlaneProperties.alpha12),
      ],
    ];
    final explanation = explain;
    final valueStyle = theme.textTheme.bodyMedium?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return InputCard(
      title: title,
      help: explanation == null ? null : Text(explanation),
      children: [
        for (final (index, (label, value)) in values.indexed) ...[
          if (index > 0) const Divider(),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    value == 0 ? '0' : value.toStringAsExponential(precision),
                    style: valueStyle,
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
