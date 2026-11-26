import 'package:composite_calculator/composite_calculator.dart';
import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/tools/model/material_model.dart';
import 'package:swiftcomp/presentation/tools/widget/orthotropic_properties_widget.dart';
import 'package:swiftcomp/presentation/tools/widget/result_6by6_matrix.dart';
import 'package:swiftcomp/presentation/settings/views/result_precision_page.dart';
import 'package:provider/provider.dart';

import '../model/calc_report.dart';
import '../model/unit_system.dart';
import '../widget/calculator_form.dart';
import '../widget/laminate_result_summary.dart';
import '../widget/report_export_button.dart';

class Laminate3DPropertiesResultPage extends StatefulWidget {
  final Laminate3DPropertiesOutput output;
  final List<ReportSection> inputs;

  /// Full stack thickness in the length unit used for the calculation.
  final double? totalThickness;

  const Laminate3DPropertiesResultPage({
    super.key,
    required this.output,
    this.inputs = const [],
    this.totalThickness,
  });

  @override
  _Laminate3DPropertiesResultPageState createState() =>
      _Laminate3DPropertiesResultPageState();
}

class _Laminate3DPropertiesResultPageState
    extends State<Laminate3DPropertiesResultPage> {
  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final units = context.watch<UnitSettings>().units;
    final constants = widget.output.engineeringConstants;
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
              MaterialPageRoute(builder: (_) => const ResultPrecisionPage()),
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
            title: strings.Laminate_3D_properties,
            unitSummary: units.summary,
            totalThickness: widget.totalThickness,
            lengthUnit: units.length,
            metricGroup: strings.Engineering_Constants,
            metrics: [
              for (final name in ['E1', 'E2', 'E3'])
                if (constants[name] case final value?)
                  LaminateResultMetric(
                    symbol: name,
                    value: value,
                    unit: units.modulus,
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
    return CalcReport(
      title: S.of(context).Laminate_3D_properties,
      units: units,
      inputs: widget.inputs,
      results: ReportResults.threeDimensional(
        stiffness: widget.output.stiffness,
        compliance: widget.output.compliance,
        constants: widget.output.engineeringConstants,
        units: units,
      ),
    );
  }

  List<Widget> get resultList {
    final units = context.watch<UnitSettings>().units;
    return [
      Result6By6Matrix(
        matrix: widget.output.stiffness,
        title: "Effective 3D Stiffness Matrix",
        unit: units.modulus,
      ),
      Result6By6Matrix(
        matrix: widget.output.compliance,
        title: "Effective 3D Compliance Matrix",
        unit: units.compliance,
      ),
      OrthotropicPropertiesWidget(
        title: S.of(context).Engineering_Constants,
        orthotropicMaterial: OrthotropicMaterial(
          e1: widget.output.engineeringConstants["E1"],
          e2: widget.output.engineeringConstants["E2"],
          e3: widget.output.engineeringConstants["E3"],
          g12: widget.output.engineeringConstants["G12"],
          g13: widget.output.engineeringConstants["G13"],
          g23: widget.output.engineeringConstants["G23"],
          nu12: widget.output.engineeringConstants["nu12"],
          nu13: widget.output.engineeringConstants["nu13"],
          nu23: widget.output.engineeringConstants["nu23"],
          alpha11: widget.output.engineeringConstants["alpha11"],
          alpha22: widget.output.engineeringConstants["alpha22"],
          alpha12: widget.output.engineeringConstants["alpha33"],
        ),
      ),
    ];
  }
}
