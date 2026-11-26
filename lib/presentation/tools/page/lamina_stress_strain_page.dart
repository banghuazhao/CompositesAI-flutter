import 'package:composite_calculator/composite_calculator.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/tools/model/angle_model.dart';
import 'package:swiftcomp/presentation/tools/model/delta_t.dart';
import 'package:swiftcomp/presentation/tools/model/material_model.dart';
import 'package:swiftcomp/presentation/tools/model/mechanical_tensor_model.dart';
import 'package:swiftcomp/presentation/tools/model/thermal_model.dart';
import 'package:swiftcomp/presentation/tools/page/lamina_stress_strain_result_page.dart';
import 'package:swiftcomp/presentation/tools/model/DescriptionModels.dart';
import 'package:swiftcomp/presentation/tools/widget/analysis_type_row.dart';
import 'package:swiftcomp/presentation/tools/widget/description.dart';
import 'package:swiftcomp/presentation/tools/widget/lamina_constants_row.dart';
import 'package:swiftcomp/presentation/tools/widget/layup_angle_row.dart';
import 'package:swiftcomp/presentation/tools/widget/plane_stress_strain_row.dart';

import '../widget/calculator_form.dart';
import '../../tools/widget/delta_temperature_row.dart';
import '../model/calc_report.dart';
import '../model/calculator_examples.dart';
import '../model/calculator_input_snapshot.dart';
import '../model/calculator_result_validation.dart';
import '../model/calculator_setup.dart';
import '../model/unit_system.dart';
import '../widget/lamina_inputs_mixin.dart';
import '../widget/numeric_input_draft.dart';
import '../widget/transversely_thermal_constants_row.dart';

class LaminaStressStrainPage extends StatefulWidget {
  const LaminaStressStrainPage({super.key, this.initialSetup});

  final CalculatorSetup? initialSetup;

  @override
  _LaminaStressStrainPageState createState() => _LaminaStressStrainPageState();
}

class _LaminaStressStrainPageState extends State<LaminaStressStrainPage>
    with LaminaInputsMixin {
  AnalysisType analysisType = AnalysisType.elastic;
  TransverselyIsotropicMaterial transverselyIsotropicMaterial =
      TransverselyIsotropicMaterial();
  TransverselyIsotropicCTE transverselyIsotropicCTE =
      TransverselyIsotropicCTE();
  LayupAngle layupAngle = LayupAngle();
  DeltaTemperature deltaTemperature = DeltaTemperature();
  PlaneStress _stressDraft = PlaneStress();
  PlaneStrain _strainDraft = PlaneStrain();
  final List<TextEditingController> _stressControllers =
      List.generate(3, (_) => TextEditingController());
  final List<TextEditingController> _strainControllers =
      List.generate(3, (_) => TextEditingController());
  final _angleController = TextEditingController();
  final _temperatureController = TextEditingController();
  bool _stressMode = true;
  MechanicalTensor get mechanicalTensor =>
      _stressMode ? _stressDraft : _strainDraft;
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
    _stressMode = inputs['stressMode'] != false;
    laminaMaterial.restoreLaminaInputs(inputs);
    transverselyIsotropicCTE.restoreCteInputs(inputs);
    layupAngle.value =
        restoreNumericInputDraft(_angleController, inputs['angle']);
    deltaTemperature.value =
        restoreNumericInputDraft(_temperatureController, inputs['deltaT']);
    _restoreLoadDrafts(inputs['stress'], inputs['strain']);
  }

  Map<String, Object?> _captureInputs() => {
        'analysisType': analysisType.toJson(),
        'stressMode': _stressMode,
        ...laminaMaterial.captureLaminaInputs(),
        ...transverselyIsotropicCTE.captureCteInputs(),
        'angle': _angleController.text,
        'deltaT': _temperatureController.text,
        'stress': [
          for (final controller in _stressControllers) controller.text
        ],
        'strain': [
          for (final controller in _strainControllers) controller.text
        ],
      };

  void _restoreLoadDrafts(Object? stress, Object? strain) {
    final stressValues = restoreNumericInputDrafts(_stressControllers, stress);
    _stressDraft = PlaneStress.from(
      stressValues[0],
      stressValues[1],
      stressValues[2],
    );
    final strainValues = restoreNumericInputDrafts(_strainControllers, strain);
    _strainDraft = PlaneStrain.from(
      strainValues[0],
      strainValues[1],
      strainValues[2],
    );
  }

  void _loadExample() {
    final units = this.units;
    setState(() {
      analysisType = AnalysisType.thermalElastic;
      _stressMode = true;
      transverselyIsotropicMaterial = TransverselyIsotropicMaterial();
      transverselyIsotropicCTE = TransverselyIsotropicCTE();
      exampleLamina.applyToLamina(laminaMaterial, units);
      exampleLamina.applyCte(transverselyIsotropicCTE, units);
      layupAngle.value = restoreNumericInputDraft(_angleController, 30);
      deltaTemperature.value = restoreNumericInputDraft(
        _temperatureController,
        units.temperatureDifferenceFromC(-55),
      );
      _restoreLoadDrafts(
        [
          units.stressFromMPa(100),
          units.stressFromMPa(15),
          units.stressFromMPa(8)
        ],
        [.001, -.0002, .0004],
      );
      validate = false;
      inputRevision++;
    });
  }

  @override
  void dispose() {
    for (final controller in [..._stressControllers, ..._strainControllers]) {
      controller.dispose();
    }
    _angleController.dispose();
    _temperatureController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CalculatorForm(
      title: S.of(context).Lamina_stressstrain,
      calculator: CalculatorKind.laminaStressStrain,
      unitSystem: context
          .select<UnitSettings, UnitSystem>((settings) => settings.system),
      onLoadExample: _loadExample,
      captureInputs: _captureInputs,
      buildSavedEditor: (setup) => LaminaStressStrainPage(initialSetup: setup),
      confirmLoadExample: widget.initialSetup != null,
      sections: itemList,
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
      if (analysisType == AnalysisType.thermalElastic)
        DeltaTemperatureRow(
          deltaTemperature: deltaTemperature,
          validate: validate,
          controller: _temperatureController,
        ),
      LayupAngleRow(
        layupAngle: layupAngle,
        validate: validate,
        controller: _angleController,
      ),
      PlaneStressStrainRow(
        mechanicalTensor: mechanicalTensor,
        controllers: _stressMode ? _stressControllers : _strainControllers,
        validate: validate,
        callback: (value) {
          if (value != 'Stress' && value != 'Strain') return;
          final stressMode = value == 'Stress';
          if (stressMode == _stressMode) return;
          setState(() => _stressMode = stressMode);
        },
      ),
      DescriptionItem(
          content: DescriptionModels.getDescription(
              DescriptionType.lamina_stress_strain, context))
    ];
  }

  void _calculate() {
    if (transverselyIsotropicMaterial.isValidInPlane() &&
        laminaModuliPlausible() &&
        layupAngle.isValid() &&
        mechanicalTensor.isValid()) {
      if (analysisType == AnalysisType.thermalElastic &&
          (!transverselyIsotropicCTE.isValid() ||
              !deltaTemperature.isValid())) {
        return;
      }

      final units = this.units;
      // Moduli are entered in GPa/Msi; stresses in MPa/ksi.
      const toStress = Units.modulusToStress;
      LaminaStressStrainInput input = LaminaStressStrainInput(
        analysisType: analysisType,
        E1: (transverselyIsotropicMaterial.e1 ?? 0) * toStress,
        E2: (transverselyIsotropicMaterial.e2 ?? 0) * toStress,
        G12: (transverselyIsotropicMaterial.g12 ?? 0) * toStress,
        nu12: transverselyIsotropicMaterial.nu12 ?? 0,
        layupAngle: layupAngle.value ?? 0,
        alpha11: transverselyIsotropicCTE.alpha11 ?? 0,
        alpha22: transverselyIsotropicCTE.alpha22 ?? 0,
        alpha12: transverselyIsotropicCTE.alpha12 ?? 0,
        deltaT: deltaTemperature.value ?? 0,
      );

      if (mechanicalTensor is PlaneStrain) {
        double epsilon11 = (mechanicalTensor as PlaneStrain).epsilon11!;
        double epsilon22 = (mechanicalTensor as PlaneStrain).epsilon22!;
        double gamma12 = (mechanicalTensor as PlaneStrain).gamma12!;
        input.tensorType = TensorType.strain;
        input.epsilon11 = epsilon11;
        input.epsilon22 = epsilon22;
        input.gamma12 = gamma12;
      } else {
        double sigma11 = (mechanicalTensor as PlaneStress).sigma11!;
        double sigma22 = (mechanicalTensor as PlaneStress).sigma22!;
        double sigma12 = (mechanicalTensor as PlaneStress).sigma12!;
        input.tensorType = TensorType.stress;
        input.sigma11 = sigma11;
        input.sigma22 = sigma22;
        input.sigma12 = sigma12;
      }

      final LaminaStressStrainOutput output;
      try {
        output = LaminaStressStrainCalculator.calculate(input);
      } catch (error) {
        _showCalculationError();
        return;
      }
      if (!CalculatorResultValidation.laminaStressStrain(output)) {
        _showCalculationError();
        return;
      }

      final isThermal = analysisType == AnalysisType.thermalElastic;
      final applied = input.tensorType == TensorType.stress
          ? ValuesSection('Applied stress', [
              ReportEntry('σ11', input.sigma11, units.stress),
              ReportEntry('σ22', input.sigma22, units.stress),
              ReportEntry('σ12', input.sigma12, units.stress),
            ])
          : ValuesSection('Applied strain', [
              ReportEntry('ε11', input.epsilon11),
              ReportEntry('ε22', input.epsilon22),
              ReportEntry('γ12', input.gamma12),
            ]);
      final inputs = <ReportSection>[
        ReportInputs.lamina(transverselyIsotropicMaterial, units),
        if (isThermal) ReportInputs.cte(transverselyIsotropicCTE, units),
        ValuesSection('Loading', [
          ReportEntry('Layup angle', input.layupAngle, '°'),
          if (isThermal) ReportEntry('ΔT', input.deltaT, units.temperature),
        ]),
        applied,
      ];

      pushCalculatorResult(
          context,
          (context) =>
              LaminaStressStrainResult(output: output, inputs: inputs));
    }
  }

  void _showCalculationError() {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(S.of(context).Calculator_calculation_failed),
    ));
  }
}
