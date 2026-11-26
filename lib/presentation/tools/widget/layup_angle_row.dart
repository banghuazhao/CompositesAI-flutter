import 'package:flutter/material.dart';
import 'package:swiftcomp/presentation/tools/model/angle_model.dart';
import 'calculator_validation_localization.dart';

class LayupAngleRow extends StatefulWidget {
  final LayupAngle layupAngle;
  final bool validate;
  final TextEditingController? controller;

  const LayupAngleRow(
      {super.key,
      required this.layupAngle,
      required this.validate,
      this.controller});

  @override
  _LayupAngleRowState createState() => _LayupAngleRowState();
}

class _LayupAngleRowState extends State<LayupAngleRow> {
  String? _validationError(double? value) {
    if (value == null || !value.isFinite) {
      return localizeCalculatorValidation(context, 'Enter a finite number');
    } else {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12.0),
      ),
      child: Column(
        children: [
          ListTile(
            title: Text(
              "Layup Angle",
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: TextField(
              controller: widget.controller,
              keyboardType:
                  TextInputType.numberWithOptions(decimal: true, signed: true),
              decoration: InputDecoration(
                  isDense: true,
                  contentPadding: EdgeInsets.all(12),
                  border: OutlineInputBorder(),
                  labelText: "(-90 <= Angle <= 90)",
                  errorText: widget.validate
                      ? _validationError(widget.layupAngle.value)
                      : null),
              onChanged: (value) {
                setState(() {
                  widget.layupAngle.value = double.tryParse(value);
                });
              },
            ),
          )
        ],
      ),
    );
  }
}
