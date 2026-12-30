import 'package:flutter/widgets.dart';

/// One recognition attempt owns only the selected range. Every partial result
/// replaces that same range in the original text, never a newer manual edit.
class ChatDictation {
  ChatDictation(this._controller, this._onEdited)
      : _initial = _controller.value {
    _controller.addListener(_watch);
  }

  final TextEditingController _controller;
  final VoidCallback _onEdited;
  final TextEditingValue _initial;
  late String _expected = _initial.text;
  bool _retired = false;

  void _watch() {
    if (_retired) return;
    final value = _controller.value;
    if (value.text != _expected ||
        (value.composing.isValid && !value.composing.isCollapsed)) {
      dispose();
      _onEdited();
    }
  }

  void accept(String words) {
    if (_retired || words.isEmpty) return;
    final selection = _initial.selection;
    final start = selection.isValid ? selection.start : _initial.text.length;
    final end = selection.isValid ? selection.end : start;
    _expected = _initial.text.replaceRange(start, end, words);
    _controller.value = TextEditingValue(
      text: _expected,
      selection: TextSelection.collapsed(offset: start + words.length),
    );
  }

  void dispose() {
    if (_retired) return;
    _retired = true;
    _controller.removeListener(_watch);
  }
}
