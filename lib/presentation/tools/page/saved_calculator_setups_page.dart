import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../model/calculator_setup.dart';
import '../model/unit_system.dart';

class SavedCalculatorSetupsPage extends StatefulWidget {
  const SavedCalculatorSetupsPage({
    super.key,
    required this.buildEditor,
    this.calculator,
  });

  final Widget Function(CalculatorSetup setup) buildEditor;
  final CalculatorKind? calculator;

  @override
  State<SavedCalculatorSetupsPage> createState() =>
      _SavedCalculatorSetupsPageState();
}

class _SavedCalculatorSetupsPageState extends State<SavedCalculatorSetupsPage> {
  late var _setups = CalculatorSetupStore.read(calculator: widget.calculator);

  void _reload() {
    setState(() {
      _setups = CalculatorSetupStore.read(calculator: widget.calculator);
    });
  }

  Future<void> _open(CalculatorSetup setup) async {
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => ChangeNotifierProvider<UnitSettings>(
        create: (_) => _SavedSetupUnits(setup.unitSystem),
        child: widget.buildEditor(setup),
      ),
    ));
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(strings.Calculator_saved_setups)),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: FutureBuilder(
              future: _setups,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          strings.Calculator_setups_load_failed,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _reload,
                          child: Text(strings.Calculator_retry_failure_runs),
                        ),
                      ],
                    ),
                  );
                }
                final data = snapshot.data;
                if (data == null) return const CircularProgressIndicator();
                if (data.setups.isEmpty && data.unreadable == 0) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      strings.Calculator_no_saved_setups,
                      textAlign: TextAlign.center,
                    ),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: data.setups.length + (data.unreadable > 0 ? 1 : 0),
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    if (data.unreadable > 0) {
                      if (index == 0) {
                        return Padding(
                          padding: const EdgeInsets.all(8),
                          child:
                              Text(strings.Calculator_some_setups_unreadable),
                        );
                      }
                      index--;
                    }
                    final setup = data.setups[index];
                    final date = MaterialLocalizations.of(context)
                        .formatShortDate(setup.savedAt.toLocal());
                    final units = setup.unitSystem == UnitSystem.si
                        ? strings.Calculator_si_name
                        : strings.Calculator_us_name;
                    return Card(
                      child: ListTile(
                        onTap: () => _open(setup),
                        leading: Icon(
                          Icons.bookmark_outline_rounded,
                          color: theme.colorScheme.primary,
                        ),
                        title: Text(setup.name),
                        subtitle: Text(
                          widget.calculator == null
                              ? '${_calculatorName(setup.calculator, strings)}\n$units · $date'
                              : '$units · $date',
                        ),
                        isThreeLine: widget.calculator == null,
                        trailing: const Icon(Icons.chevron_right_rounded),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

String _calculatorName(CalculatorKind kind, S strings) => switch (kind) {
      CalculatorKind.laminaStressStrain => strings.Lamina_stressstrain,
      CalculatorKind.laminaEngineeringConstants =>
        strings.Lamina_engineering_constants,
      CalculatorKind.laminateStressStrain => strings.Laminar_stressstrain,
      CalculatorKind.laminatePlateProperties =>
        strings.Laminate_plate_properties,
      CalculatorKind.laminate3DProperties => strings.Laminate_3D_properties,
      CalculatorKind.rulesOfMixture => strings.UDFRC_Properties,
    };

/// Reopened setups use their original units without changing app preferences.
class _SavedSetupUnits extends UnitSettings {
  _SavedSetupUnits(this._system);

  UnitSystem _system;

  @override
  UnitSystem get system => _system;

  @override
  Future<void> setSystem(UnitSystem system) async {
    if (system == _system) return;
    _system = system;
    notifyListeners();
  }
}
