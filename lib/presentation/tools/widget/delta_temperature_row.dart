import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../model/unit_system.dart';
import 'package:swiftcomp/presentation/tools/model/delta_t.dart';
import 'calculator_validation_localization.dart';

class DeltaTemperatureRow extends StatefulWidget {
  final DeltaTemperature deltaTemperature;
  final bool validate;
  final TextEditingController? controller;

  const DeltaTemperatureRow(
      {super.key,
      required this.deltaTemperature,
      required this.validate,
      this.controller});

  @override
  _DeltaTemperatureRowState createState() => _DeltaTemperatureRowState();
}

class _DeltaTemperatureRowState extends State<DeltaTemperatureRow> {
  String? _validationError(double? value) {
    if (value == null || !value.isFinite) {
      return localizeCalculatorValidation(context, 'Enter a finite number');
    } else {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final units = context.watch<UnitSettings>().units;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12.0),
      ),
      child: Column(
        children: [
          ListTile(
            title: Text(
              "ΔT",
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
                  labelText: withUnit("ΔT", units.temperature),
                  errorText: widget.validate
                      ? _validationError(widget.deltaTemperature.value)
                      : null),
              onChanged: (value) {
                setState(() {
                  widget.deltaTemperature.value = double.tryParse(value);
                });
              },
            ),
          )
        ],
      ),
    );
  }
}
