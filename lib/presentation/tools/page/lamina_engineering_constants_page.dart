import 'package:composite_calculator/composite_calculator.dart';
import 'package:flutter/material.dart';
import 'package:swiftcomp/presentation/tools/widget/lamina_inputs_mixin.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/tools/model/material_model.dart';
import 'package:swiftcomp/presentation/tools/page/lamina_engineering_constants_result_page.dart';
import 'package:swiftcomp/presentation/tools/model/DescriptionModels.dart';
import 'package:swiftcomp/presentation/tools/widget/analysis_type_row.dart';
import 'package:swiftcomp/presentation/tools/widget/description.dart';
import 'package:swiftcomp/presentation/tools/widget/lamina_constants_row.dart';

import '../widget/calculator_form.dart';
import '../../tools/model/thermal_model.dart';
import '../model/calculator_examples.dart';
import '../model/calculator_input_snapshot.dart';
import '../model/calculator_setup.dart';
import '../model/lamina_engineering_sweep.dart';
import '../widget/transversely_thermal_constants_row.dart';

class LaminaEngineeringConstantsPage extends StatefulWidget {
  const LaminaEngineeringConstantsPage({super.key, this.initialSetup});

  final CalculatorSetup? initialSetup;

  @override
  _LaminaEngineeringConstantsPageState createState() =>
      _LaminaEngineeringConstantsPageState();
}

class _LaminaEngineeringConstantsPageState
    extends State<LaminaEngineeringConstantsPage> with LaminaInputsMixin {
  TransverselyIsotropicMaterial transverselyIsotropicMaterial =
      TransverselyIsotropicMaterial();
  TransverselyIsotropicCTE transverselyIsotropicCTE =
      TransverselyIsotropicCTE();
  AnalysisType analysisType = AnalysisType.elastic;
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
  }

  Map<String, Object?> _captureInputs() => {
        'analysisType': analysisType.toJson(),
        ...transverselyIsotropicMaterial.captureLaminaInputs(),
        ...transverselyIsotropicCTE.captureCteInputs(),
      };

  void _loadExample() {
    setState(() {
      applyMaterialValues(exampleLamina);
      validate = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return CalculatorForm(
      title: S.of(context).Lamina_engineering_constants,
      sections: itemList,
      calculator: CalculatorKind.laminaEngineeringConstants,
      unitSystem: units.system,
      onLoadExample: _loadExample,
      confirmLoadExample: widget.initialSetup != null,
      captureInputs: _captureInputs,
      buildSavedEditor: (setup) =>
          LaminaEngineeringConstantsPage(initialSetup: setup),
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
          saveCurrent: saveCurrentMaterial),
      if (analysisType == AnalysisType.thermalElastic)
        TransverselyThermalConstantsRow(
          material: transverselyIsotropicCTE,
          validate: validate,
          revision: inputRevision,
          showExactValues: widget.initialSetup != null,
        ),
      DescriptionItem(
          content: DescriptionModels.getDescription(
              DescriptionType.lamina_engineering_constants, context))
    ];
  }

  void _calculate() {
    if (transverselyIsotropicMaterial.isValidInPlane() &&
        laminaModuliPlausible()) {
      if (analysisType == AnalysisType.thermalElastic &&
          !transverselyIsotropicCTE.isValid()) {
        return;
      }

      final LaminaEngineeringSweep sweep;
      try {
        sweep = LaminaEngineeringSweep.calculate(
          analysisType: analysisType,
          material: transverselyIsotropicMaterial,
          cte: transverselyIsotropicCTE,
        );
      } catch (error) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(S.of(context).Calculator_calculation_failed),
        ));
        return;
      }
      var resultPage = LaminaEngineeringConstantsResultPage(
        analysisType: analysisType,
        transverselyIsotropicMaterial: transverselyIsotropicMaterial,
        transverselyIsotropicCTE: transverselyIsotropicCTE,
        sweep: sweep,
      );

      pushCalculatorResult(context, (_) => resultPage);
    }
  }
}
