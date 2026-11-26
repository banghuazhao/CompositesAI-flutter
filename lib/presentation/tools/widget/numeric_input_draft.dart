import 'package:flutter/widgets.dart';

/// Restores exactly what was entered, including partial numeric text.
double? restoreNumericInputDraft(
  TextEditingController controller,
  Object? input,
) {
  final text = switch (input) {
    String value => value,
    num value => value.toString().replaceFirst(RegExp(r'\.0$'), ''),
    _ => '',
  };
  controller.value = TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
  );
  return double.tryParse(text.trim());
}

List<double?> restoreNumericInputDrafts(
  List<TextEditingController> controllers,
  Object? inputs,
) {
  final values = inputs is List ? inputs : const [];
  return [
    for (var index = 0; index < controllers.length; index++)
      restoreNumericInputDraft(
        controllers[index],
        index < values.length ? values[index] : null,
      ),
  ];
}
