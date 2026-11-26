import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/tools/widget/legacy_staggered_grid.dart';

import '../model/calc_report.dart';
import '../model/calculator_result_validation.dart';
import '../model/failure_criteria.dart';
import '../model/laminate_failure_run.dart';
import '../model/layer_thickness.dart';
import '../model/layup_sequence_model.dart';
import '../model/material_model.dart';
import '../model/mechanical_tensor_model.dart';
import '../model/unit_system.dart';
import '../widget/description.dart';
import '../widget/failure_inputs.dart';
import '../widget/lamina_constants_row.dart';
import '../widget/lamina_inputs_mixin.dart';
import '../widget/layer_thickness_row.dart';
import '../widget/layup_sequence_row.dart';
import 'laminate_failure_result_page.dart';
import 'saved_laminate_failure_runs_page.dart';

const String laminateFailureTitle = 'Laminate Failure Analysis';

/// Describes the failure analysis on the tools list and the input page.
Widget laminateFailureDescription(BuildContext context) {
  return Text(
    'Ply-by-ply failure analysis of a laminate under force and moment '
    'resultants using classical lamination theory.\n\n'
    'Stresses are evaluated at the top and bottom of every ply in material '
    'axes and checked with the maximum stress, Tsai-Hill, Tsai-Wu and Hashin '
    'criteria. The strength ratio R is the factor on the applied loads that '
    'causes first-ply failure (R < 1 means the ply has already failed).\n\n'
    'Assumptions: linear elastic plies, mechanical loads only (no thermal '
    'residual stresses), Tsai-Wu interaction F12 = -½√(F11·F22), and Hashin '
    'transverse shear strength Yc/2.',
    style: Theme.of(context).textTheme.bodyMedium,
  );
}

class LaminateFailurePage extends StatefulWidget {
  const LaminateFailurePage({super.key})
      : _initialRun = null,
        _duplicate = false;

  const LaminateFailurePage._savedRun(this._initialRun, this._duplicate);

  final LaminateFailureRun? _initialRun;
  final bool _duplicate;

  @override
  State<LaminateFailurePage> createState() => _LaminateFailurePageState();
}

class _LaminateFailurePageState extends State<LaminateFailurePage>
    with LaminaInputsMixin {
  final TransverselyIsotropicMaterial material =
      TransverselyIsotropicMaterial();
  final LaminaStrengths strengths = LaminaStrengths();
  final LayupSequence layupSequence = LayupSequence();
  final LayerThickness layerThickness = LayerThickness();
  final LaminateStress loads = LaminateStress();
  bool validate = false;

  @override
  TransverselyIsotropicMaterial get laminaMaterial => material;

  @override
  LaminaStrengths? get laminaStrengths => strengths;

  @override
  void initState() {
    super.initState();
    final inputs = widget._initialRun?.inputs;
    if (inputs == null) return;
    material
      ..e1 = inputs.e1
      ..e2 = inputs.e2
      ..g12 = inputs.g12
      ..nu12 = inputs.nu12;
    strengths
      ..xt = inputs.xt
      ..xc = inputs.xc
      ..yt = inputs.yt
      ..yc = inputs.yc
      ..s12 = inputs.s12;
    layupSequence.stringValue = inputs.layup;
    layerThickness.value = inputs.plyThickness;
    final (n11, n22, n12) = inputs.forces;
    final (m11, m22, m12) = inputs.moments;
    loads
      ..N11 = n11
      ..N22 = n22
      ..N12 = n12
      ..M11 = m11
      ..M22 = m22
      ..M12 = m12;
  }

  @override
  void dispose() {
    layerThickness.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final run = widget._initialRun;
    final items = [
      if (run != null && run.solverVersion != LaminateFailureAnalysis.version)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(strings.Calculator_failure_solver_changed),
          ),
        ),
      LaminaConstantsRow(
        material: material,
        validate: validate,
        isPlaneStress: true,
        revision: inputRevision,
        showExactValues: run != null,
        onMaterialSelected: applyLibraryMaterial,
        saveCurrent: saveCurrentMaterial,
      ),
      LaminaStrengthsRow(
        strengths: strengths,
        validate: validate,
        revision: inputRevision,
        showExactValues: run != null,
      ),
      LayupSequenceRow(
          layupSequence: layupSequence,
          validate: validate,
          layerThickness: layerThickness),
      LayerThicknessPage(layerThickness: layerThickness, validate: validate),
      LaminateLoadsRow(loads: loads, showExactValues: run != null),
      DescriptionItem(content: laminateFailureDescription(context)),
    ];

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_outlined),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          run == null
              ? laminateFailureTitle
              : widget._duplicate
                  ? strings.Calculator_failure_run_copy_name(run.name)
                  : run.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (run == null)
            IconButton(
              tooltip: strings.Calculator_saved_failure_runs,
              icon: const Icon(Icons.bookmarks_outlined),
              onPressed: _openSavedRuns,
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          setState(() => validate = true);
          _calculate();
        },
        label: Text(strings.Calculate),
      ),
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanDown: (_) => FocusScope.of(context).requestFocus(FocusNode()),
        child: SafeArea(
          child: StaggeredGridView.countBuilder(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
            crossAxisCount: 8,
            itemCount: items.length,
            staggeredTileBuilder: (int index) => StaggeredTile.fit(
                MediaQuery.of(context).size.width > 600 ? 4 : 8),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            itemBuilder: (BuildContext context, int index) => items[index],
          ),
        ),
      ),
    );
  }

  void _openSavedRuns() {
    Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => SavedLaminateFailureRunsPage(
        buildEditor: (run, duplicate) => ChangeNotifierProvider<UnitSettings>(
          create: (_) => _SavedRunUnits(run.inputs.system),
          child: LaminateFailurePage._savedRun(run, duplicate),
        ),
      ),
    ));
  }

  void _calculate() {
    final layups = layupSequence.layups;
    if (!material.isValidInPlane() ||
        !laminaModuliPlausible() ||
        !strengths.isValid() ||
        !layupSequence.isValid() ||
        layups == null ||
        layups.isEmpty ||
        !layerThickness.isValid() ||
        layerThickness.value! <= 0) {
      return;
    }

    final units = this.units;
    const toStress = Units.modulusToStress;
    final forces = [loads.N11 ?? 0, loads.N22 ?? 0, loads.N12 ?? 0];
    final moments = [loads.M11 ?? 0, loads.M22 ?? 0, loads.M12 ?? 0];
    if ([...forces, ...moments].every((value) => value == 0)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Enter at least one non-zero load.'),
      ));
      return;
    }
    final runInputs = LaminateFailureInputs(
      system: units.system,
      layup: layupSequence.stringValue,
      plyThickness: layerThickness.value!,
      e1: material.e1!,
      e2: material.e2!,
      g12: material.g12!,
      nu12: material.nu12!,
      xt: strengths.xt!,
      xc: strengths.xc!,
      yt: strengths.yt!,
      yc: strengths.yc!,
      s12: strengths.s12!,
      forces: (forces[0], forces[1], forces[2]),
      moments: (moments[0], moments[1], moments[2]),
    );

    final LaminateFailureResult result;
    try {
      result = LaminateFailureAnalysis.analyze(
        e1: material.e1! * toStress,
        e2: material.e2! * toStress,
        g12: material.g12! * toStress,
        nu12: material.nu12!,
        layup: layups,
        plyThickness: layerThickness.value!,
        forces: forces,
        moments: moments,
        strengths: strengths,
      );
    } catch (error) {
      _showCalculationError();
      return;
    }
    if (!CalculatorResultValidation.failure(result)) {
      _showCalculationError();
      return;
    }

    final inputs = <ReportSection>[
      ReportInputs.lamina(material, units),
      ValuesSection('Lamina strengths', [
        ReportEntry('Xt', strengths.xt, units.stress),
        ReportEntry('Xc', strengths.xc, units.stress),
        ReportEntry('Yt', strengths.yt, units.stress),
        ReportEntry('Yc', strengths.yc, units.stress),
        ReportEntry('S12', strengths.s12, units.stress),
      ]),
      ReportInputs.layup(
          layupSequence.stringValue, layerThickness.value, units),
      ValuesSection('Applied loads', [
        ReportEntry('N11', forces[0], units.forceResultant),
        ReportEntry('N22', forces[1], units.forceResultant),
        ReportEntry('N12', forces[2], units.forceResultant),
        ReportEntry('M11', moments[0], units.momentResultant),
        ReportEntry('M22', moments[1], units.momentResultant),
        ReportEntry('M12', moments[2], units.momentResultant),
      ]),
    ];

    final originalRun = widget._initialRun;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => LaminateFailureResultPage(
          result: result,
          inputs: inputs,
          runInputs: runInputs,
          suggestedRunName: originalRun == null
              ? ''
              : widget._duplicate
                  ? S.of(context).Calculator_failure_run_copy_name(
                        originalRun.name,
                      )
                  : originalRun.name,
        ),
      ),
    );
  }

  void _showCalculationError() {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(S.maybeOf(context)?.Calculator_calculation_failed ??
          'Could not calculate these results. Check the material constants, loads and thickness.'),
    ));
  }
}

/// Reopening a saved run uses its units without changing the app preference.
class _SavedRunUnits extends UnitSettings {
  _SavedRunUnits(this.system);

  @override
  final UnitSystem system;
}
