import 'package:composite_calculator/composite_calculator.dart';
import 'package:flutter/material.dart';
import 'package:swiftcomp/presentation/tools/model/calc_report.dart';
import 'package:swiftcomp/presentation/tools/model/unit_system.dart';
import 'package:swiftcomp/presentation/tools/widget/lamina_inputs_mixin.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/tools/model/layer_thickness.dart';
import 'package:swiftcomp/presentation/tools/model/layup_sequence_model.dart';
import 'package:swiftcomp/presentation/tools/model/material_model.dart';
import 'package:swiftcomp/presentation/tools/page/laminate_plate_properties_result_page.dart';
import 'package:swiftcomp/presentation/tools/model/DescriptionModels.dart';
import 'package:swiftcomp/presentation/tools/widget/analysis_type_row.dart';
import 'package:swiftcomp/presentation/tools/widget/description.dart';
import 'package:swiftcomp/presentation/tools/widget/lamina_constants_row.dart';
import 'package:swiftcomp/presentation/tools/widget/layer_thickness_row.dart';
import 'package:swiftcomp/presentation/tools/widget/layup_sequence_row.dart';

import '../widget/calculator_form.dart';
import '../../tools/model/thermal_model.dart';
import '../model/calculator_examples.dart';
import '../model/calculator_input_snapshot.dart';
import '../model/calculator_result_validation.dart';
import '../model/calculator_setup.dart';
import '../widget/transversely_thermal_constants_row.dart';

class LaminatePlatePropertiesPage extends StatefulWidget {
  const LaminatePlatePropertiesPage({super.key, this.initialSetup});

  final CalculatorSetup? initialSetup;

  @override
  _LaminatePlatePropertiesPageState createState() =>
      _LaminatePlatePropertiesPageState();
}

class _LaminatePlatePropertiesPageState
    extends State<LaminatePlatePropertiesPage> with LaminaInputsMixin {
  AnalysisType analysisType = AnalysisType.elastic;
  TransverselyIsotropicMaterial transverselyIsotropicMaterial =
      TransverselyIsotropicMaterial();
  LayupSequence layupSequence = LayupSequence();
  LayerThickness layerThickness = LayerThickness();
  TransverselyIsotropicCTE transverselyIsotropicCTE =
      TransverselyIsotropicCTE();
  bool validate = false;

  @override
  TransverselyIsotropicMaterial get laminaMaterial =>
      transverselyIsotropicMaterial;

  @override
  TransverselyIsotropicCTE? get laminaCte => transverselyIsotropicCTE;

  @override
  void initState() {
    super.initState();
    final inputs = widget.initialSetup?.inputs;
    if (inputs == null) return;
    analysisType = inputs.inputAnalysisType;
    transverselyIsotropicMaterial.restoreLaminaInputs(inputs);
    transverselyIsotropicCTE.restoreCteInputs(inputs);
    layupSequence.value = inputs.inputText('layup');
    layerThickness.value = inputs.inputNumber('plyThickness');
  }

  Map<String, Object?> _captureInputs() => {
        'analysisType': analysisType.toJson(),
        ...transverselyIsotropicMaterial.captureLaminaInputs(),
        ...transverselyIsotropicCTE.captureCteInputs(),
        'layup': layupSequence.stringValue,
        'plyThickness': finiteInput(layerThickness.value),
      };

  void _loadExample() {
    setState(() {
      applyMaterialValues(exampleLamina);
      layupSequence = LayupSequence()..value = exampleLaminateLayup;
      layerThickness.value = units.lengthFromMm(examplePlyThicknessMm);
      validate = false;
    });
  }

  @override
  void dispose() {
    layerThickness.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CalculatorForm(
      title: S.of(context).Laminate_plate_properties,
      sections: itemList,
      calculator: CalculatorKind.laminatePlateProperties,
      unitSystem: units.system,
      onLoadExample: _loadExample,
      confirmLoadExample: widget.initialSetup != null,
      captureInputs: _captureInputs,
      buildSavedEditor: (setup) =>
          LaminatePlatePropertiesPage(initialSetup: setup),
      onCalculate: () {
        setState(() => validate = true);
        _calculate();
      },
    );
  }

  List<Widget> get itemList {
    return [
      AnalysisTypeRow(
        analysisType: analysisType,
        onChanged: (newValue) {
          setState(() {
            analysisType = newValue;
          });
        },
      ),
      LaminaConstantsRow(
        material: transverselyIsotropicMaterial,
        validate: validate,
        isPlaneStress: true,
        revision: inputRevision,
        showExactValues: widget.initialSetup != null,
        onMaterialSelected: applyLibraryMaterial,
        saveCurrent: saveCurrentMaterial,
      ),
      if (analysisType == AnalysisType.thermalElastic)
        TransverselyThermalConstantsRow(
          material: transverselyIsotropicCTE,
          validate: validate,
          revision: inputRevision,
          showExactValues: widget.initialSetup != null,
        ),
      LayupSequenceRow(
          layupSequence: layupSequence,
          validate: validate,
          layerThickness: layerThickness),
      LayerThicknessPage(layerThickness: layerThickness, validate: validate),
      DescriptionItem(
          content: DescriptionModels.getDescription(
              DescriptionType.Laminate_plate_properties, context))
    ];
  }

  void _calculate() {
    if (!transverselyIsotropicMaterial.isValidInPlane() ||
        !laminaModuliPlausible() ||
        !layupSequence.isValid() ||
        !layerThickness.isValid()) {
      return;
    }
    if (analysisType == AnalysisType.thermalElastic &&
        !transverselyIsotropicCTE.isValid()) {
      return;
    }

    final units = this.units;
    // Scale moduli into the stress unit so A, B and D come out in N/mm, N and
    // N·mm (kip/in, kip, kip·in); effective moduli are scaled back below.
    const toStress = Units.modulusToStress;
    LaminatePlatePropertiesInput input = LaminatePlatePropertiesInput(
      analysisType: analysisType,
      E1: (transverselyIsotropicMaterial.e1 ?? 0) * toStress,
      E2: (transverselyIsotropicMaterial.e2 ?? 0) * toStress,
      G12: (transverselyIsotropicMaterial.g12 ?? 0) * toStress,
      nu12: transverselyIsotropicMaterial.nu12 ?? 0,
      layupSequence: layupSequence.stringValue,
      layerThickness: layerThickness.value ?? 0,
      alpha11: transverselyIsotropicCTE.alpha11 ?? 0,
      alpha22: transverselyIsotropicCTE.alpha22 ?? 0,
      alpha12: transverselyIsotropicCTE.alpha12 ?? 0,
    );

    final LaminatePlatePropertiesOutput output;
    try {
      output = LaminatePlatePropertiesCalculator.calculate(input);
    } catch (error) {
      _showCalculationError();
      return;
    }
    if (!CalculatorResultValidation.plate(output)) {
      _showCalculationError();
      return;
    }
    for (final properties in [
      output.inPlaneProperties,
      output.flexuralProperties,
    ]) {
      properties
        ..E1 /= toStress
        ..E2 /= toStress
        ..G12 /= toStress;
    }

    final resultPage = LaminatePlatePropertiesResultPage(
      output: output,
      totalThickness: layupSequence.layups!.length * layerThickness.value!,
      isSymmetric: layupSequence.isSymmetric,
      inputs: [
        ReportInputs.lamina(transverselyIsotropicMaterial, units),
        if (analysisType == AnalysisType.thermalElastic)
          ReportInputs.cte(transverselyIsotropicCTE, units),
        ReportInputs.layup(
            layupSequence.stringValue, layerThickness.value, units),
      ],
    );
    pushCalculatorResult(context, (_) => resultPage);
  }

  void _showCalculationError() {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(S.maybeOf(context)?.Calculator_calculation_failed ??
          'Could not calculate these results. Check the material constants, loads and thickness.'),
    ));
  }
}
