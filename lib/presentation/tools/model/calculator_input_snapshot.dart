import 'package:composite_calculator/composite_calculator.dart';

import 'material_model.dart';
import 'thermal_model.dart';

double? finiteInput(double? value) => value?.isFinite == true ? value : null;

extension CalculatorInputValues on Map<String, Object?> {
  double? inputNumber(String key) {
    final value = this[key];
    return value is num && value.isFinite ? value.toDouble() : null;
  }

  String inputText(String key) => switch (this[key]) {
        final String value => value,
        _ => '',
      };

  AnalysisType get inputAnalysisType =>
      this['analysisType'] == AnalysisType.thermalElastic.toJson()
          ? AnalysisType.thermalElastic
          : AnalysisType.elastic;
}

extension LaminaInputSnapshot on TransverselyIsotropicMaterial {
  Map<String, Object?> captureLaminaInputs() => {
        'e1': finiteInput(e1),
        'e2': finiteInput(e2),
        'g12': finiteInput(g12),
        'nu12': finiteInput(nu12),
        'nu23': finiteInput(nu23),
      };

  void restoreLaminaInputs(Map<String, Object?> inputs) {
    e1 = inputs.inputNumber('e1');
    e2 = inputs.inputNumber('e2');
    g12 = inputs.inputNumber('g12');
    nu12 = inputs.inputNumber('nu12');
    nu23 = inputs.inputNumber('nu23');
  }
}

extension CteInputSnapshot on TransverselyIsotropicCTE {
  Map<String, Object?> captureCteInputs() => {
        'alpha11': finiteInput(alpha11),
        'alpha22': finiteInput(alpha22),
        'alpha12': finiteInput(alpha12),
      };

  void restoreCteInputs(Map<String, Object?> inputs) {
    alpha11 = inputs.inputNumber('alpha11');
    alpha22 = inputs.inputNumber('alpha22');
    alpha12 = inputs.inputNumber('alpha12');
  }
}
