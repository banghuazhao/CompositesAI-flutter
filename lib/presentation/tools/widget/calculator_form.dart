import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../model/calculator_setup.dart';
import '../model/unit_system.dart';
import '../page/saved_calculator_setups_page.dart';
import 'legacy_staggered_grid.dart';

class CalculatorForm extends StatefulWidget {
  const CalculatorForm({
    super.key,
    required this.title,
    required this.sections,
    required this.onCalculate,
    this.actions,
    this.onLoadExample,
    this.hasEditedInputs,
    this.confirmLoadExample = false,
    this.calculator,
    this.unitSystem,
    this.captureInputs,
    this.buildSavedEditor,
  });

  final String title;
  final List<Widget> sections;
  final VoidCallback onCalculate;
  final List<Widget>? actions;
  final VoidCallback? onLoadExample;
  final bool Function()? hasEditedInputs;
  final bool confirmLoadExample;
  final CalculatorKind? calculator;
  final UnitSystem? unitSystem;
  final Map<String, Object?> Function()? captureInputs;
  final Widget Function(CalculatorSetup setup)? buildSavedEditor;

  @override
  State<CalculatorForm> createState() => _CalculatorFormState();
}

class _CalculatorFormState extends State<CalculatorForm> {
  String? _baselineInputs;
  late bool _confirmInitialExample;
  bool _saving = false;
  ({String message, bool isError})? _saveFeedback;

  bool get _managesSetups =>
      widget.calculator != null &&
      widget.unitSystem != null &&
      widget.captureInputs != null &&
      widget.buildSavedEditor != null;

  @override
  void initState() {
    super.initState();
    _baselineInputs = _inputFingerprint();
    _confirmInitialExample = widget.confirmLoadExample;
  }

  String? _inputFingerprint() {
    try {
      final inputs = widget.captureInputs?.call();
      return inputs == null ? null : jsonEncode(inputs);
    } catch (_) {
      // If a malformed draft cannot be compared, keep it until confirmed.
      return null;
    }
  }

  Future<void> _loadExample() async {
    final strings = S.of(context);
    final inputs = _inputFingerprint();
    final edited = widget.hasEditedInputs?.call() ??
        (inputs == null || inputs != _baselineInputs);
    FocusManager.instance.primaryFocus?.unfocus();
    if (_confirmInitialExample || edited) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(strings.Calculator_replace_inputs_title),
          content: Text(strings.Calculator_replace_inputs_message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(MaterialLocalizations.of(context).okButtonLabel),
            ),
          ],
        ),
      );
      if (!mounted || replace != true) return;
    }
    widget.onLoadExample?.call();
    _baselineInputs = _inputFingerprint();
    _confirmInitialExample = false;
  }

  Future<void> _saveSetup() async {
    if (_saving) return;
    final strings = S.of(context);
    final calculator = widget.calculator!;
    final unitSystem =
        context.read<UnitSettings?>()?.system ?? widget.unitSystem!;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _saving = true;
      _saveFeedback = null;
    });
    ({String message, bool isError})? feedback;
    try {
      final inputs = widget.captureInputs!();
      final name = await _requestSetupName(context);
      if (!mounted || name == null) return;
      await CalculatorSetupStore.save(CalculatorSetup.capture(
        name: name,
        calculator: calculator,
        unitSystem: unitSystem,
        inputs: inputs,
      ));
      feedback = (message: strings.Calculator_setup_saved, isError: false);
    } catch (_) {
      feedback = (message: strings.Calculator_setup_save_failed, isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveFeedback = feedback;
        });
      }
    }
  }

  void _openSavedSetups() {
    FocusManager.instance.primaryFocus?.unfocus();
    final calculator = widget.calculator;
    final buildEditor = widget.buildSavedEditor!;
    Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => SavedCalculatorSetupsPage(
        calculator: calculator,
        buildEditor: buildEditor,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final strings = S.of(context);
    final hasExample = widget.onLoadExample != null;
    final managesSetups = _managesSetups;
    final saveFeedback = _saveFeedback;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          icon: const Icon(Icons.arrow_back_ios_outlined, size: 20),
          onPressed: () => Navigator.maybePop(context),
        ),
        actions: widget.actions,
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: CalculatorSections(
                sections: widget.sections,
                header: hasExample || managesSetups
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            children: [
                              if (hasExample)
                                OutlinedButton.icon(
                                  onPressed: _loadExample,
                                  icon: const Icon(Icons.playlist_add_rounded,
                                      size: 18),
                                  label: Text(strings.Calculator_load_example),
                                ),
                              if (managesSetups) ...[
                                TextButton(
                                  onPressed: _saving ? null : _saveSetup,
                                  child: Text(strings.Calculator_save_setup),
                                ),
                                TextButton(
                                  onPressed: _openSavedSetups,
                                  child: Text(strings.Calculator_saved_setups),
                                ),
                              ],
                            ],
                          ),
                          if (saveFeedback != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Semantics(
                                liveRegion: true,
                                child: Text(
                                  saveFeedback.message,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: saveFeedback.isError
                                        ? scheme.error
                                        : scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      )
                    : null,
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surface,
                border: Border(top: BorderSide(color: scheme.outlineVariant)),
              ),
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 400),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () {
                          FocusManager.instance.primaryFocus?.unfocus();
                          widget.onCalculate();
                        },
                        icon: const Icon(Icons.calculate_outlined, size: 18),
                        label: Text(strings.Calculate),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<String?> _requestSetupName(BuildContext context) {
  final formKey = GlobalKey<FormState>();
  final strings = S.of(context);
  var name = '';
  return showDialog<String>(
    context: context,
    builder: (dialogContext) {
      void submit() {
        if (ModalRoute.of(dialogContext)?.isCurrent == true &&
            formKey.currentState?.validate() == true) {
          Navigator.pop(dialogContext, name.trim());
        }
      }

      return AlertDialog(
        title: Text(strings.Calculator_save_setup),
        scrollable: true,
        content: Form(
          key: formKey,
          child: TextFormField(
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            decoration:
                InputDecoration(labelText: strings.Calculator_setup_name),
            onChanged: (value) => name = value,
            onFieldSubmitted: (_) => submit(),
            validator: (value) => value == null || value.trim().isEmpty
                ? strings.Calculator_setup_name_required
                : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child:
                Text(MaterialLocalizations.of(dialogContext).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: submit,
            child: Text(strings.Chat_save),
          ),
        ],
      );
    },
  );
}

/// Forwards the editor's unit scope across the Navigator route boundary.
Future<T?> pushCalculatorResult<T>(
    BuildContext context, WidgetBuilder builder) {
  final settings = context.read<UnitSettings?>();
  return Navigator.of(context).push<T>(MaterialPageRoute(
    builder: (context) {
      if (settings == null) return builder(context);
      return ChangeNotifierProvider<UnitSettings>.value(
        value: settings,
        child: Builder(builder: builder),
      );
    },
  ));
}

/// Responsive, width-constrained scrolling surface for calculator cards.
class CalculatorSections extends StatelessWidget {
  const CalculatorSections({
    super.key,
    required this.sections,
    this.header,
  });

  final List<Widget> sections;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1080),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 740;
            final inset = wide ? 24.0 : 16.0;
            final header = this.header;
            return StaggeredGridView.countBuilder(
              padding: EdgeInsets.fromLTRB(inset, 16, inset, 24),
              crossAxisCount: wide ? 2 : 1,
              itemCount: sections.length + (header == null ? 0 : 1),
              staggeredTileBuilder: (index) => StaggeredTile.fit(
                  wide && index == 0 && header != null ? 2 : 1),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              itemBuilder: (context, index) {
                if (header == null) return sections[index];
                return index == 0 ? header : sections[index - 1];
              },
            );
          },
        ),
      ),
    );
  }
}
