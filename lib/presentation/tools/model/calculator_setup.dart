import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'unit_system.dart';

/// Stable identifiers written to the local setup store.
enum CalculatorKind {
  laminaStressStrain,
  laminaEngineeringConstants,
  laminateStressStrain,
  laminatePlateProperties,
  laminate3DProperties,
  rulesOfMixture,
}

/// A named snapshot of a calculator's input state, including its units.
class CalculatorSetup {
  CalculatorSetup._({
    required this.id,
    required this.name,
    required this.calculator,
    required this.unitSystem,
    required this.savedAt,
    required Map<String, Object?> inputs,
  }) : inputs = Map.unmodifiable(inputs.map(
          (key, value) => MapEntry(key, _immutableValue(value)),
        ));

  factory CalculatorSetup.capture({
    required String name,
    required CalculatorKind calculator,
    required UnitSystem unitSystem,
    required Map<String, Object?> inputs,
  }) =>
      CalculatorSetup._(
        id: const Uuid().v4(),
        name: name.trim(),
        calculator: calculator,
        unitSystem: unitSystem,
        savedAt: DateTime.now().toUtc(),
        inputs: inputs,
      );

  factory CalculatorSetup.fromJson(Map<String, Object?> json) {
    final id = json['id'];
    final name = json['name'];
    final calculator = json['calculator'];
    final unitSystem = json['unitSystem'];
    final timestamp = json['savedAt'];
    final inputs = json['inputs'];
    if (json['version'] != _version ||
        id is! String ||
        id.trim().isEmpty ||
        name is! String ||
        name.trim().isEmpty ||
        calculator is! String ||
        unitSystem is! String ||
        timestamp is! String ||
        inputs is! Map<String, Object?>) {
      throw const FormatException('Invalid calculator setup');
    }
    return CalculatorSetup._(
      id: id,
      name: name,
      calculator: CalculatorKind.values.byName(calculator),
      unitSystem: UnitSystem.values.byName(unitSystem),
      savedAt: DateTime.parse(timestamp),
      inputs: inputs,
    );
  }

  static const _version = 1;

  final String id;
  final String name;
  final CalculatorKind calculator;
  final UnitSystem unitSystem;
  final DateTime savedAt;
  final Map<String, Object?> inputs;

  Map<String, Object?> toJson() => {
        'version': _version,
        'id': id,
        'name': name,
        'calculator': calculator.name,
        'unitSystem': unitSystem.name,
        'savedAt': savedAt.toUtc().toIso8601String(),
        'inputs': inputs,
      };

  static Object? _immutableValue(Object? value) {
    if (value is List<Object?>) {
      return List<Object?>.unmodifiable(value.map(_immutableValue));
    }
    if (value is Map<String, Object?>) {
      return Map<String, Object?>.unmodifiable(value.map(
        (key, value) => MapEntry(key, _immutableValue(value)),
      ));
    }
    return value;
  }
}

/// Stores local setups independently of the existing Failure Analysis runs.
class CalculatorSetupStore {
  const CalculatorSetupStore._();

  static const _key = 'Calculator_Saved_Setups';
  static Future<void>? _pendingWrite;

  static Future<({List<CalculatorSetup> setups, int unreadable})> read({
    CalculatorKind? calculator,
  }) async {
    final pending = _pendingWrite;
    if (pending != null) await pending;
    final preferences = await SharedPreferences.getInstance();
    final records = preferences.getStringList(_key) ?? const [];
    final setups = <CalculatorSetup>[];
    var unreadable = 0;
    for (final record in records) {
      try {
        final setup = CalculatorSetup.fromJson(
          jsonDecode(record) as Map<String, Object?>,
        );
        if (calculator == null || setup.calculator == calculator) {
          setups.add(setup);
        }
      } on FormatException {
        unreadable++;
      } on TypeError {
        unreadable++;
      } on ArgumentError {
        unreadable++;
      }
    }
    return (setups: setups, unreadable: unreadable);
  }

  static Future<void> save(CalculatorSetup setup) async {
    final previous = _pendingWrite;
    final completion = Completer<void>();
    final pending = completion.future;
    _pendingWrite = pending;
    try {
      if (previous != null) await previous;
      final payload = setup.toJson();
      CalculatorSetup.fromJson(payload);
      final record = jsonEncode(payload);
      final preferences = await SharedPreferences.getInstance();
      final records = preferences.getStringList(_key) ?? const [];
      try {
        if (!await preferences.setStringList(_key, [record, ...records])) {
          throw StateError('Could not save calculator setup');
        }
      } catch (_) {
        // SharedPreferences changes the in-memory value before writing to disk.
        await preferences.reload();
        rethrow;
      }
    } finally {
      // Later writes must proceed even when this save fails.
      if (identical(_pendingWrite, pending)) _pendingWrite = null;
      completion.complete();
    }
  }
}
