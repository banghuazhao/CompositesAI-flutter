import 'package:composite_calculator/composite_calculator.dart';
import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/tools/model/material_model.dart';
import 'package:swiftcomp/presentation/tools/model/volume_fraction_model.dart';
import 'package:swiftcomp/presentation/tools/page/UDFRC_rules_of_mixture_result_page.dart';
import 'package:swiftcomp/presentation/tools/model/DescriptionModels.dart';
import 'package:swiftcomp/presentation/tools/widget/description.dart';
import 'package:swiftcomp/presentation/tools/widget/isotropic_material_row.dart';
import 'package:swiftcomp/presentation/tools/widget/isotropic_thermal_constants_row.dart';
import 'package:swiftcomp/presentation/tools/widget/transversely_isotropic_row.dart';
import 'package:swiftcomp/presentation/tools/widget/volume_fraction_row.dart';

import '../widget/calculator_form.dart';
import '../widget/numeric_input_draft.dart';
import '../../tools/model/thermal_model.dart';
import '../../tools/widget/analysis_type_row.dart';
import '../widget/transversely_thermal_constants_row.dart';
import 'package:provider/provider.dart';

import '../model/calc_report.dart';
import '../model/calculator_examples.dart';
import '../model/calculator_input_snapshot.dart';
import '../model/calculator_result_validation.dart';
import '../model/calculator_setup.dart';
import '../model/material_library.dart';
import '../model/unit_system.dart';

class RulesOfMixturePage extends StatefulWidget {
  const RulesOfMixturePage({super.key, this.initialSetup});

  final CalculatorSetup? initialSetup;

  @override
  _RulesOfMixturePageState createState() => _RulesOfMixturePageState();
}

class _RulesOfMixturePageState extends State<RulesOfMixturePage> {
  AnalysisType analysisType = AnalysisType.elastic;
  TransverselyIsotropicMaterial fiberMaterial = TransverselyIsotropicMaterial();
  IsotropicMaterial matrixMaterial = IsotropicMaterial();
  VolumeFraction fiberVolumeFraction = VolumeFraction();
  final _fractionController = TextEditingController();
  bool validate = false;
  int _fiberRevision = 0;
  int _matrixRevision = 0;

  Units get _units => context.read<UnitSettings>().units;

  @override
  void initState() {
    super.initState();
    final inputs = widget.initialSetup?.inputs;
    if (inputs == null) return;
    analysisType = inputs.inputAnalysisType;
    fiberMaterial.restoreLaminaInputs(inputs);
    transverselyIsotropicCTE.restoreCteInputs(inputs);
    matrixMaterial
      ..e = inputs.inputNumber('matrixE')
      ..nu = inputs.inputNumber('matrixNu');
    isotropicCTE.alpha = inputs.inputNumber('matrixAlpha');
    fiberVolumeFraction.value = restoreNumericInputDraft(
      _fractionController,
      inputs['fraction'],
    );
  }

  @override
  void dispose() {
    _fractionController.dispose();
    super.dispose();
  }

  Map<String, Object?> _captureInputs() => {
        'analysisType': analysisType.toJson(),
        ...fiberMaterial.captureLaminaInputs(),
        ...transverselyIsotropicCTE.captureCteInputs(),
        'matrixE': finiteInput(matrixMaterial.e),
        'matrixNu': finiteInput(matrixMaterial.nu),
        'matrixAlpha': finiteInput(isotropicCTE.alpha),
        'fraction': _fractionController.text,
      };

  void _loadExample() {
    final units = _units;
    setState(() {
      analysisType = AnalysisType.thermalElastic;
      exampleFiber.applyToLamina(fiberMaterial, units);
      exampleFiber.applyCte(transverselyIsotropicCTE, units);
      exampleMatrix.applyToIsotropic(matrixMaterial, units);
      exampleMatrix.applyIsotropicCte(isotropicCTE, units);
      fiberVolumeFraction.value =
          restoreNumericInputDraft(_fractionController, .6);
      validate = false;
      _fiberRevision++;
      _matrixRevision++;
    });
  }

  void _applyFiber(LibraryMaterial material) {
    setState(() {
      material.applyToLamina(fiberMaterial, _units);
      material.applyCte(transverselyIsotropicCTE, _units);
      _fiberRevision++;
    });
  }

  void _applyMatrix(LibraryMaterial material) {
    setState(() {
      material.applyToIsotropic(matrixMaterial, _units);
      material.applyIsotropicCte(isotropicCTE, _units);
      _matrixRevision++;
    });
  }

  bool _moduliPlausible() {
    final limit = _units.maxPlausibleModulus;
    return [
      fiberMaterial.e1,
      fiberMaterial.e2,
      fiberMaterial.g12,
      matrixMaterial.e
    ].every((value) => value == null || value <= limit);
  }

  TransverselyIsotropicCTE transverselyIsotropicCTE =
      TransverselyIsotropicCTE();

  IsotropicCTE isotropicCTE = IsotropicCTE();

  @override
  Widget build(BuildContext context) {
    return CalculatorForm(
      title: S.of(context).UDFRC_Properties,
      calculator: CalculatorKind.rulesOfMixture,
      unitSystem: context
          .select<UnitSettings, UnitSystem>((settings) => settings.system),
      onLoadExample: _loadExample,
      captureInputs: _captureInputs,
      buildSavedEditor: (setup) => RulesOfMixturePage(initialSetup: setup),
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
      TransverselyIsotropicRow(
        material: fiberMaterial,
        validate: validate,
        revision: _fiberRevision,
        showExactValues: widget.initialSetup != null,
        onMaterialSelected: _applyFiber,
        saveCurrent: (name) => LibraryMaterial.fromLaminaInputs(
          name: name,
          units: _units,
          material: fiberMaterial,
          cte: transverselyIsotropicCTE,
          kind: MaterialKind.fiber,
        ),
      ),
      if (analysisType == AnalysisType.thermalElastic)
        TransverselyThermalConstantsRow(
            material: transverselyIsotropicCTE,
            title: "Fiber CTEs",
            shouldConsider12: false,
            validate: validate,
            revision: _fiberRevision,
            showExactValues: widget.initialSetup != null),
      IsotropicMaterialRow(
        title: "Matrix Properties",
        material: matrixMaterial,
        validate: validate,
        revision: _matrixRevision,
        showExactValues: widget.initialSetup != null,
        onMaterialSelected: _applyMatrix,
        saveCurrent: (name) => LibraryMaterial.fromIsotropicInputs(
          name: name,
          units: _units,
          material: matrixMaterial,
          cte: isotropicCTE,
        ),
      ),
      if (analysisType == AnalysisType.thermalElastic)
        IsotropicThermalConstantsRow(
            material: isotropicCTE,
            title: "Matrix CTE",
            validate: validate,
            revision: _matrixRevision,
            showExactValues: widget.initialSetup != null),
      VolumeFractionRow(
        volumeFraction: fiberVolumeFraction,
        controller: _fractionController,
        validate: validate,
      ),
      DescriptionItem(
          content: DescriptionModels.getDescription(
              DescriptionType.UDFRC_rules_of_mixtures, context))
    ];
  }

  void _calculate() {
    if (fiberMaterial.isValid() &&
        matrixMaterial.isValid() &&
        _moduliPlausible() &&
        fiberVolumeFraction.isValid()) {
      if (analysisType == AnalysisType.thermalElastic &&
          (!transverselyIsotropicCTE.isValid(includeShear: false) ||
              !isotropicCTE.isValid())) {
        return;
      }

      UDFRCRulesOfMixtureInput input = UDFRCRulesOfMixtureInput(
        analysisType: analysisType,
        E1_fiber: fiberMaterial.e1 ?? 0,
        E2_fiber: fiberMaterial.e2 ?? 0,
        G12_fiber: fiberMaterial.g12 ?? 0,
        nu12_fiber: fiberMaterial.nu12 ?? 0,
        nu23_fiber: fiberMaterial.nu23 ?? 0,
        alpha11_fiber: transverselyIsotropicCTE.alpha11 ?? 0,
        alpha22_fiber: transverselyIsotropicCTE.alpha22 ?? 0,
        E_matrix: matrixMaterial.e ?? 0,
        nu_matrix: matrixMaterial.nu ?? 0,
        alpha_matrix: isotropicCTE.alpha ?? 0,
        fiberVolumeFraction: fiberVolumeFraction.value ?? 0,
      );

      final UDFRCRulesOfMixtureOutput output;
      try {
        output = UDFRCRulesOfMixtureCalculator.calculate(input);
      } catch (error) {
        _showCalculationError();
        return;
      }
      if (!CalculatorResultValidation.rulesOfMixture(output)) {
        _showCalculationError();
        return;
      }

      final inputs = _reportInputs();
      pushCalculatorResult(
        context,
        (context) => RulesOfMixtureResultPage(output: output, inputs: inputs),
      );
    }
  }

  void _showCalculationError() {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(S.of(context).Calculator_calculation_failed),
    ));
  }

  List<ReportSection> _reportInputs() {
    final units = _units;
    final isThermal = analysisType == AnalysisType.thermalElastic;
    return [
      ValuesSection('Fiber properties', [
        ReportEntry('E1', fiberMaterial.e1, units.modulus),
        ReportEntry('E2', fiberMaterial.e2, units.modulus),
        ReportEntry('G12', fiberMaterial.g12, units.modulus),
        ReportEntry('ν12', fiberMaterial.nu12),
        ReportEntry('ν23', fiberMaterial.nu23),
        if (isThermal) ...[
          ReportEntry('ɑ11', transverselyIsotropicCTE.alpha11, units.cte),
          ReportEntry('ɑ22', transverselyIsotropicCTE.alpha22, units.cte),
        ],
      ]),
      ValuesSection('Matrix properties', [
        ReportEntry('E', matrixMaterial.e, units.modulus),
        ReportEntry('ν', matrixMaterial.nu),
        if (isThermal) ReportEntry('ɑ', isotropicCTE.alpha, units.cte),
      ]),
      ValuesSection('Microstructure', [
        ReportEntry('Fiber volume fraction', fiberVolumeFraction.value),
      ]),
    ];
  }
}
