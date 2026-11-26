import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/tools/model/layer_thickness.dart';
import 'package:swiftcomp/presentation/tools/model/layup_sequence_model.dart';
import 'package:swiftcomp/presentation/tools/model/explain.dart';

import 'layup_preview.dart';
import 'number_field.dart';

class LayupSequenceRow extends StatefulWidget {
  final LayupSequence layupSequence;
  final bool validate;
  final LayerThickness? layerThickness;

  const LayupSequenceRow(
      {Key? key,
      required this.layupSequence,
      required this.validate,
      this.layerThickness})
      : super(key: key);

  @override
  _LayupSequenceRowState createState() => _LayupSequenceRowState();
}

class _LayupSequenceRowState extends State<LayupSequenceRow> {
  late final TextEditingController _textEditingController;

  @override
  void initState() {
    super.initState();
    widget.layupSequence.value = widget.layupSequence.stringValue;
    _textEditingController =
        TextEditingController(text: widget.layupSequence.stringValue)
          ..addListener(_updateLayup);
  }

  @override
  void didUpdateWidget(covariant LayupSequenceRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.layupSequence != widget.layupSequence) {
      widget.layupSequence.value = widget.layupSequence.stringValue;
      _textEditingController.value = TextEditingValue(
        text: widget.layupSequence.stringValue,
        selection: TextSelection.collapsed(
            offset: widget.layupSequence.stringValue.length),
      );
    }
  }

  void _updateLayup() {
    final text = _textEditingController.text;
    if (text == widget.layupSequence.stringValue) return;
    setState(() => widget.layupSequence.value = text);
  }

  void _appendSymbol(String symbol) {
    final text = _textEditingController.text + symbol;
    _textEditingController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  String? get _validationError {
    final strings = S.maybeOf(context);
    if (widget.layupSequence.exceedsLayerLimit) {
      return strings?.Calculator_too_many_layers ?? 'Too many layers';
    }
    return widget.layupSequence.isValid()
        ? null
        : strings?.Calculator_wrong_layup ?? 'Wrong layup sequence';
  }

  @override
  void dispose() {
    _textEditingController
      ..removeListener(_updateLayup)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.maybeOf(context);
    final colorScheme = Theme.of(context).colorScheme;
    return InputCard(
      title: strings?.Layup_Sequence ?? 'Layup Sequence',
      help: Explain.getExplain(ExplainType.layup_sequence, context),
      children: [
        TextField(
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          controller: _textEditingController,
          decoration: InputDecoration(
            isDense: true,
            labelText: '[xx/xx/xx/xx]msn',
            errorText: widget.validate ? _validationError : null,
            suffixIcon: _textEditingController.text.isNotEmpty
                ? IconButton(
                    tooltip: strings?.Calculator_clear_layup ??
                        'Clear layup sequence',
                    onPressed: _textEditingController.clear,
                    icon: const Icon(Icons.cancel, size: 18),
                  )
                : null,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          children: [
            for (final symbol in ['[', '/', ']'])
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: colorScheme.surfaceContainerHigh,
                  foregroundColor: colorScheme.onSurface,
                  minimumSize: const Size(44, 44),
                  padding: EdgeInsets.zero,
                  elevation: 0,
                ),
                onPressed: () => _appendSymbol(symbol),
                child: Text(symbol),
              ),
          ],
        ),
        LayupPreview(
          layups: widget.layupSequence.layups,
          layerThickness: widget.layerThickness,
        ),
      ],
    );
  }
}
