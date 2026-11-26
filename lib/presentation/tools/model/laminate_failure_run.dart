import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'failure_criteria.dart';
import 'unit_system.dart';

typedef _LoadVector = (double, double, double);

/// An exact snapshot of the numerical inputs in the units used for the solve.
class LaminateFailureInputs {
  const LaminateFailureInputs({
    required this.system,
    required this.layup,
    required this.plyThickness,
    required this.e1,
    required this.e2,
    required this.g12,
    required this.nu12,
    required this.xt,
    required this.xc,
    required this.yt,
    required this.yc,
    required this.s12,
    required this.forces,
    required this.moments,
  });

  final UnitSystem system;
  final String layup;
  final double plyThickness;
  final double e1;
  final double e2;
  final double g12;
  final double nu12;
  final double xt;
  final double xc;
  final double yt;
  final double yc;
  final double s12;
  final _LoadVector forces;
  final _LoadVector moments;

  Units get units => Units.of(system);

  bool hasSameLoads(LaminateFailureInputs other) {
    bool same(double a, double b) =>
        a == b || (a - b).abs() <= math.max(a.abs(), b.abs()) * 1e-9;

    // A resultant is stress × length for forces and stress × length²
    // for moments. Compare either pair after conversion to SI.
    final thisForceFactor = units.stressToMPa(1) / units.lengthFromMm(1);
    final otherForceFactor =
        other.units.stressToMPa(1) / other.units.lengthFromMm(1);
    final thisMomentFactor = thisForceFactor / units.lengthFromMm(1);
    final otherMomentFactor = otherForceFactor / other.units.lengthFromMm(1);
    final (n11, n22, n12) = forces;
    final (m11, m22, m12) = moments;
    final (otherN11, otherN22, otherN12) = other.forces;
    final (otherM11, otherM22, otherM12) = other.moments;
    return same(n11 * thisForceFactor, otherN11 * otherForceFactor) &&
        same(n22 * thisForceFactor, otherN22 * otherForceFactor) &&
        same(n12 * thisForceFactor, otherN12 * otherForceFactor) &&
        same(m11 * thisMomentFactor, otherM11 * otherMomentFactor) &&
        same(m22 * thisMomentFactor, otherM22 * otherMomentFactor) &&
        same(m12 * thisMomentFactor, otherM12 * otherMomentFactor);
  }

  Map<String, Object?> toJson() => {
        'units': system.name,
        'layup': layup,
        'plyThickness': plyThickness,
        'e1': e1,
        'e2': e2,
        'g12': g12,
        'nu12': nu12,
        'xt': xt,
        'xc': xc,
        'yt': yt,
        'yc': yc,
        's12': s12,
        'forces': [forces.$1, forces.$2, forces.$3],
        'moments': [moments.$1, moments.$2, moments.$3],
      };

  factory LaminateFailureInputs.fromJson(Map<String, dynamic> json) {
    _LoadVector vector(String key) {
      final components = json[key] as List;
      if (components.length != 3) throw FormatException('Invalid $key');
      return (
        _finiteDouble(components[0]),
        _finiteDouble(components[1]),
        _finiteDouble(components[2]),
      );
    }

    final layup = json['layup'] as String;
    if (layup.trim().isEmpty) throw const FormatException('Empty layup');
    return LaminateFailureInputs(
      system: UnitSystem.values.byName(json['units'] as String),
      layup: layup,
      plyThickness: _positiveDouble(json['plyThickness']),
      e1: _positiveDouble(json['e1']),
      e2: _positiveDouble(json['e2']),
      g12: _positiveDouble(json['g12']),
      nu12: _finiteDouble(json['nu12']),
      xt: _positiveDouble(json['xt']),
      xc: _positiveDouble(json['xc']),
      yt: _positiveDouble(json['yt']),
      yc: _positiveDouble(json['yc']),
      s12: _positiveDouble(json['s12']),
      forces: vector('forces'),
      moments: vector('moments'),
    );
  }
}

class SavedFailureOutcome {
  const SavedFailureOutcome({
    required this.ply,
    required this.angle,
    required this.isTop,
    required this.strengthRatio,
  });

  final int ply;
  final double angle;
  final bool isTop;
  final double strengthRatio;

  Map<String, Object> toJson() => {
        'ply': ply,
        'angle': angle,
        'isTop': isTop,
        'strengthRatio': strengthRatio.isInfinite ? 'infinity' : strengthRatio,
      };

  factory SavedFailureOutcome.fromJson(Map<String, dynamic> json) {
    final ply = json['ply'] as int;
    if (ply < 1) throw const FormatException('Invalid ply number');
    final rawRatio = json['strengthRatio'];
    return SavedFailureOutcome(
      ply: ply,
      angle: _finiteDouble(json['angle']),
      isTop: json['isTop'] as bool,
      strengthRatio:
          rawRatio == 'infinity' ? double.infinity : _positiveDouble(rawRatio),
    );
  }
}

class LaminateFailureRun {
  LaminateFailureRun({
    required this.id,
    required this.name,
    required this.savedAt,
    required this.solverVersion,
    required this.inputs,
    required Map<FailureCriterion, SavedFailureOutcome> outcomes,
  }) : outcomes = Map.unmodifiable(outcomes);

  factory LaminateFailureRun.fromResult({
    required String name,
    required LaminateFailureInputs inputs,
    required LaminateFailureResult result,
  }) {
    final outcomes = <FailureCriterion, SavedFailureOutcome>{};
    for (final criterion in FailureCriterion.values) {
      final index = result.criticalIndex(criterion);
      if (index == null) continue;
      final point = result.points[index];
      outcomes[criterion] = SavedFailureOutcome(
        ply: point.ply,
        angle: point.angle,
        isTop: point.isTop,
        strengthRatio: point.results[criterion]!.strengthRatio,
      );
    }
    return LaminateFailureRun(
      id: const Uuid().v4(),
      name: name.trim(),
      savedAt: DateTime.now().toUtc(),
      solverVersion: LaminateFailureAnalysis.version,
      inputs: inputs,
      outcomes: outcomes,
    );
  }

  static const int _schemaVersion = 1;

  final String id;
  final String name;
  final DateTime savedAt;
  final int solverVersion;
  final LaminateFailureInputs inputs;
  final Map<FailureCriterion, SavedFailureOutcome> outcomes;

  Map<String, Object> toJson() => {
        'version': _schemaVersion,
        'id': id,
        'name': name,
        'savedAt': savedAt.toIso8601String(),
        'solverVersion': solverVersion,
        'inputs': inputs.toJson(),
        'outcomes': {
          for (final entry in outcomes.entries)
            entry.key.name: entry.value.toJson(),
        },
      };

  factory LaminateFailureRun.fromJson(Map<String, dynamic> json) {
    if (json['version'] != _schemaVersion) {
      throw const FormatException('Unsupported saved run format');
    }
    final id = json['id'] as String;
    final name = json['name'] as String;
    final solverVersion = json['solverVersion'] as int;
    if (id.trim().isEmpty || name.trim().isEmpty || solverVersion < 1) {
      throw const FormatException('Invalid saved run');
    }
    final outcomes = json['outcomes'] as Map<String, dynamic>;
    return LaminateFailureRun(
      id: id,
      name: name,
      savedAt: DateTime.parse(json['savedAt'] as String),
      solverVersion: solverVersion,
      inputs: LaminateFailureInputs.fromJson(
        json['inputs'] as Map<String, dynamic>,
      ),
      outcomes: {
        for (final criterion in FailureCriterion.values)
          if (outcomes[criterion.name] case final Map<String, dynamic> data)
            criterion: SavedFailureOutcome.fromJson(data),
      },
    );
  }
}

class LaminateFailureRunStore {
  const LaminateFailureRunStore._();

  static const _key = 'Calculator_Laminate_Failure_Runs';
  static Future<void> _pendingWrite = Future.value();

  static Future<({List<LaminateFailureRun> runs, int unreadable})>
      read() async {
    await _pendingWrite;
    final preferences = await SharedPreferences.getInstance();
    final records = preferences.getStringList(_key) ?? const [];
    final runs = <LaminateFailureRun>[];
    var unreadable = 0;
    for (final record in records) {
      try {
        runs.add(LaminateFailureRun.fromJson(
          jsonDecode(record) as Map<String, dynamic>,
        ));
      } on FormatException {
        unreadable++;
      } on TypeError {
        unreadable++;
      } on ArgumentError {
        unreadable++;
      }
    }
    return (runs: runs, unreadable: unreadable);
  }

  static Future<void> save(LaminateFailureRun run) {
    final write = _pendingWrite.then((_) async {
      // Encode before modifying preferences and keep unreadable records intact.
      final payload = run.toJson();
      LaminateFailureRun.fromJson(payload);
      final encoded = jsonEncode(payload);
      final preferences = await SharedPreferences.getInstance();
      final records = preferences.getStringList(_key) ?? const [];
      try {
        if (!await preferences.setStringList(_key, [encoded, ...records])) {
          throw StateError('Could not save the laminate failure run');
        }
      } catch (_) {
        // The legacy preferences cache updates before the disk write.
        await preferences.reload();
        rethrow;
      }
    });
    // Keep future reads and writes available after a failed save.
    _pendingWrite = write.then<void>((_) {}, onError: (Object _) {});
    return write;
  }
}

double _finiteDouble(Object? raw) {
  if (raw is! num || !raw.isFinite) {
    throw const FormatException('Expected a finite number');
  }
  return raw.toDouble();
}

double _positiveDouble(Object? raw) {
  final value = _finiteDouble(raw);
  if (value <= 0) throw const FormatException('Expected a positive number');
  return value;
}
