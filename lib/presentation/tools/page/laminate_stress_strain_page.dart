import 'package:composite_calculator/composite_calculator.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/presentation/tools/model/calc_report.dart';
import 'package:swiftcomp/presentation/tools/model/unit_system.dart';
import 'package:swiftcomp/presentation/tools/widget/lamina_inputs_mixin.dart';
import 'package:linalg/linalg.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/tools/model/layer_thickness.dart';
import 'package:swiftcomp/presentation/tools/model/layup_sequence_model.dart';
import 'package:swiftcomp/presentation/tools/model/material_model.dart';
import 'package:swiftcomp/presentation/tools/model/mechanical_tensor_model.dart';
import 'package:swiftcomp/presentation/tools/model/DescriptionModels.dart';
import 'package:swiftcomp/presentation/tools/widget/description.dart';
import 'package:swiftcomp/presentation/tools/widget/lamina_constants_row.dart';
import 'package:swiftcomp/presentation/tools/widget/laminate_stress_strain_row.dart';
import 'package:swiftcomp/presentation/tools/widget/layer_thickness_row.dart';
import 'package:swiftcomp/presentation/tools/widget/layup_sequence_row.dart';

import 'laminate_stress_strain_result_page.dart';
import '../widget/calculator_form.dart';
import '../widget/numeric_input_draft.dart';
import '../model/calculator_examples.dart';
import '../model/calculator_input_snapshot.dart';
import '../model/calculator_result_validation.dart';
import '../model/calculator_setup.dart';

class LaminateStressStrainPage extends StatefulWidget {
  const LaminateStressStrainPage({super.key, this.initialSetup});

  final CalculatorSetup? initialSetup;

  @override
  _LaminateStressStrainPageState createState() =>
      _LaminateStressStrainPageState();
}

class _LaminateStressStrainPageState extends State<LaminateStressStrainPage>
    with LaminaInputsMixin {
  TransverselyIsotropicMaterial transverselyIsotropicMaterial =
      TransverselyIsotropicMaterial();
  LayupSequence layupSequence = LayupSequence();
  LayerThickness layerThickness = LayerThickness();
  LaminateStress _stressDraft = LaminateStress();
  LaminateStrain _strainDraft = LaminateStrain();
  final List<TextEditingController> _stressControllers =
      List.generate(6, (_) => TextEditingController());
  final List<TextEditingController> _strainControllers =
      List.generate(6, (_) => TextEditingController());
  bool _stressMode = true;
  MechanicalTensor get mechanicalTensor =>
      _stressMode ? _stressDraft : _strainDraft;
  bool validate = false;

  @override
  TransverselyIsotropicMaterial get laminaMaterial =>
      transverselyIsotropicMaterial;

  @override
  void initState() {
    super.initState();
    final inputs = widget.initialSetup?.inputs;
    if (inputs == null) return;
    _stressMode = inputs['stressMode'] != false;
    laminaMaterial.restoreLaminaInputs(inputs);
    final layup = inputs['layup'];
    if (layup is String) layupSequence.value = layup;
    layerThickness.value = inputs.inputNumber('thickness');
    _restoreLoadDrafts(inputs['stress'], inputs['strain']);
  }

  Map<String, Object?> _captureInputs() => {
        'stressMode': _stressMode,
        ...laminaMaterial.captureLaminaInputs(),
        'layup': layupSequence.stringValue,
        'thickness': finiteInput(layerThickness.value),
        'stress': [
          for (final controller in _stressControllers) controller.text
        ],
        'strain': [
          for (final controller in _strainControllers) controller.text
        ],
      };

  void _restoreLoadDrafts(Object? stress, Object? strain) {
    final stressValues = restoreNumericInputDrafts(_stressControllers, stress);
    _stressDraft = LaminateStress.from(
      stressValues[0],
      stressValues[1],
      stressValues[2],
      stressValues[3],
      stressValues[4],
      stressValues[5],
    );
    final strainValues = restoreNumericInputDrafts(_strainControllers, strain);
    _strainDraft = LaminateStrain.from(
      strainValues[0],
      strainValues[1],
      strainValues[2],
      strainValues[3],
      strainValues[4],
      strainValues[5],
    );
  }

  void _loadExample() {
    final units = this.units;
    setState(() {
      _stressMode = true;
      transverselyIsotropicMaterial = TransverselyIsotropicMaterial();
      exampleLamina.applyToLamina(laminaMaterial, units);
      layupSequence = LayupSequence()..value = exampleLaminateLayup;
      layerThickness.value = units.lengthFromMm(examplePlyThicknessMm);
      _restoreLoadDrafts(
        [
          units.forceResultantFromNPerMm(80),
          units.forceResultantFromNPerMm(15),
          units.forceResultantFromNPerMm(5),
          units.momentResultantFromN(2),
          0,
          0,
        ],
        [.001, -.0002, .0001, units.curvatureFromPerMm(.0005), 0, 0],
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
    layerThickness.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CalculatorForm(
      title: S.of(context).Laminar_stressstrain,
      calculator: CalculatorKind.laminateStressStrain,
      unitSystem: context
          .select<UnitSettings, UnitSystem>((settings) => settings.system),
      onLoadExample: _loadExample,
      captureInputs: _captureInputs,
      buildSavedEditor: (setup) =>
          LaminateStressStrainPage(initialSetup: setup),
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
      LaminaConstantsRow(
        material: transverselyIsotropicMaterial,
        validate: validate,
        isPlaneStress: true,
        revision: inputRevision,
        showExactValues: widget.initialSetup != null,
        onMaterialSelected: applyLibraryMaterial,
        saveCurrent: saveCurrentMaterial,
      ),
      LayupSequenceRow(
          layupSequence: layupSequence,
          validate: validate,
          layerThickness: layerThickness),
      LayerThicknessPage(layerThickness: layerThickness, validate: validate),
      LaminateStressStrainRow(
        mechanicalTensor: mechanicalTensor,
        controllers: _stressMode ? _stressControllers : _strainControllers,
        validate: validate,
        callback: (value) {
          if (value != 'Stress Resultants' &&
              value != 'Plate Strains/Curvatures') {
            return;
          }
          final stressMode = value == 'Stress Resultants';
          if (stressMode == _stressMode) return;
          setState(() => _stressMode = stressMode);
        },
      ),
      DescriptionItem(
          content: DescriptionModels.getDescription(
              DescriptionType.laminate_stress_strain, context))
    ];
  }

  void _calculate() {
    if (!transverselyIsotropicMaterial.isValidInPlane() ||
        !laminaModuliPlausible() ||
        !layupSequence.isValid() ||
        !layerThickness.isValid() ||
        !mechanicalTensor.isValid()) {
      return;
    }
    final units = this.units;
    // Moduli are entered in GPa/Msi; loads use MPa-mm or ksi-in.
    const toStress = Units.modulusToStress;
    LaminarStressStrainInput input = LaminarStressStrainInput(
      E1: (transverselyIsotropicMaterial.e1 ?? 0) * toStress,
      E2: (transverselyIsotropicMaterial.e2 ?? 0) * toStress,
      G12: (transverselyIsotropicMaterial.g12 ?? 0) * toStress,
      nu12: transverselyIsotropicMaterial.nu12 ?? 0,
      layupSequence: layupSequence.stringValue,
      layerThickness: layerThickness.value ?? 0,
    );

    if (mechanicalTensor is LaminateStress) {
      input.tensorType = TensorType.stress;
      input.N11 = (mechanicalTensor as LaminateStress).N11 ?? 0;
      input.N22 = (mechanicalTensor as LaminateStress).N22 ?? 0;
      input.N12 = (mechanicalTensor as LaminateStress).N12 ?? 0;
      input.M11 = (mechanicalTensor as LaminateStress).M11 ?? 0;
      input.M22 = (mechanicalTensor as LaminateStress).M22 ?? 0;
      input.M12 = (mechanicalTensor as LaminateStress).M12 ?? 0;
    } else {
      input.tensorType = TensorType.strain;
      input.epsilon11 = (mechanicalTensor as LaminateStrain).epsilon11 ?? 0;
      input.epsilon22 = (mechanicalTensor as LaminateStrain).epsilon22 ?? 0;
      input.epsilon12 = (mechanicalTensor as LaminateStrain).epsilon12 ?? 0;
      input.kappa11 = (mechanicalTensor as LaminateStrain).kappa11 ?? 0;
      input.kappa22 = (mechanicalTensor as LaminateStrain).kappa22 ?? 0;
      input.kappa12 = (mechanicalTensor as LaminateStrain).kappa12 ?? 0;
    }

    final List<Matrix> QMatrices;
    final LaminarStressStrainOutput output;
    try {
      QMatrices = LaminarStressStrainCalculator.getQMatrices(input);
      output = LaminarStressStrainCalculator.calculate(input);
    } catch (error) {
      _showCalculationError();
      return;
    }
    if (!CalculatorResultValidation.stressStrain(input, output, QMatrices)) {
      _showCalculationError();
      return;
    }

    pushCalculatorResult(
        context,
        (context) => LaminateStressStrainResultPage(
              inputTensor: mechanicalTensor,
              output: output,
              thickness: input.layerThickness,
              Q: QMatrices,
              inputs: [
                ReportInputs.lamina(transverselyIsotropicMaterial, units),
                ReportInputs.layup(
                    layupSequence.stringValue, layerThickness.value, units),
                input.tensorType == TensorType.stress
                    ? ValuesSection('Applied stress resultants', [
                        ReportEntry('N11', input.N11, units.forceResultant),
                        ReportEntry('N22', input.N22, units.forceResultant),
                        ReportEntry('N12', input.N12, units.forceResultant),
                        ReportEntry('M11', input.M11, units.momentResultant),
                        ReportEntry('M22', input.M22, units.momentResultant),
                        ReportEntry('M12', input.M12, units.momentResultant),
                      ])
                    : ValuesSection('Applied midplane strains', [
                        ReportEntry('ε11', input.epsilon11),
                        ReportEntry('ε22', input.epsilon22),
                        ReportEntry('ε12', input.epsilon12),
                        ReportEntry('κ11', input.kappa11, units.curvature),
                        ReportEntry('κ22', input.kappa22, units.curvature),
                        ReportEntry('κ12', input.kappa12, units.curvature),
                      ]),
              ],
            ));
  }

  void _showCalculationError() {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(S.maybeOf(context)?.Calculator_calculation_failed ??
          'Could not calculate these results. Check the material constants, loads and thickness.'),
    ));
  }
}
