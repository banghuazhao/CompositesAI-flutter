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

enum _SetupAction { rename, delete }

class _SavedCalculatorSetupsPageState extends State<SavedCalculatorSetupsPage> {
  late var _setups = CalculatorSetupStore.read(calculator: widget.calculator);
  final _search = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() {
      _setups = CalculatorSetupStore.read(calculator: widget.calculator);
    });
  }

  Future<void> _open(CalculatorSetup setup) async {
    FocusScope.of(context).unfocus();
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => ChangeNotifierProvider<UnitSettings>(
        create: (_) => _SavedSetupUnits(setup.unitSystem),
        child: widget.buildEditor(setup),
      ),
    ));
    if (mounted) _reload();
  }

  Future<void> _manage(CalculatorSetup setup, _SetupAction action) async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    final strings = S.of(context);
    final delete = action == _SetupAction.delete;
    final Future<void> Function() apply;
    if (delete) {
      final scheme = Theme.of(context).colorScheme;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(strings.Calculator_delete_setup_title),
          content: Text(strings.Calculator_delete_setup_message(setup.name)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(strings.Chat_cancel),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: scheme.error,
                foregroundColor: scheme.onError,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: Text(strings.Chat_delete),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
      apply = () => CalculatorSetupStore.delete(setup.id);
    } else {
      final name = await requestSetupName(context, initialName: setup.name);
      if (!mounted || name == null || name == setup.name) return;
      apply = () => CalculatorSetupStore.rename(setup.id, name);
    }
    setState(() => _saving = true);
    try {
      await apply();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(delete
            ? strings.Calculator_delete_setup_failed
            : strings.Calculator_setup_save_failed),
      ));
    } finally {
      _saving = false;
      if (mounted) _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    return Scaffold(
      appBar: AppBar(
          title: Text(strings.Calculator_saved_setups,
              maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: FutureBuilder(
              future: _setups,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return SingleChildScrollView(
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
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      strings.Calculator_no_saved_setups,
                      textAlign: TextAlign.center,
                    ),
                  );
                }
                return _buildList(data.setups, data.unreadable > 0);
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildList(List<CalculatorSetup> setups, bool hasUnreadable) {
    final strings = S.of(context);
    final query = _search.text.trim().toLowerCase();
    final terms = query.split(RegExp(r'\s+'));
    final visible = query.isEmpty
        ? setups
        : setups.where((setup) {
            final units = Units.of(setup.unitSystem);
            final description = [
              setup.name,
              _calculatorName(setup.calculator, strings),
              _unitsName(setup, strings),
            ].join(' ').toLowerCase();
            // A unit code should not match the middle of a word like "design".
            return terms.every((term) => switch (term) {
                  'us' || 'si' => term == setup.unitSystem.name,
                  _ => description.contains(term) ||
                      term == units.modulus.toLowerCase() ||
                      term == units.stress.toLowerCase() ||
                      term == units.length,
                });
          }).toList();
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (setups.isNotEmpty)
                  TextField(
                    controller: _search,
                    textInputAction: TextInputAction.search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search_rounded),
                      hintText: strings.Calculator_search_setups,
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: strings.Chat_clear_search,
                              onPressed: () => setState(_search.clear),
                              icon: const Icon(Icons.clear_rounded),
                            ),
                    ),
                  ),
                if (hasUnreadable)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(strings.Calculator_some_setups_unreadable),
                  ),
                if (visible.isEmpty && setups.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(strings.Calculator_no_setup_matches,
                          textAlign: TextAlign.center),
                    ),
                  ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          sliver: SliverList.separated(
            itemCount: visible.length,
            separatorBuilder: (context, index) => const SizedBox(height: 8),
            itemBuilder: (context, index) => _setupTile(visible[index]),
          ),
        ),
      ],
    );
  }

  Widget _setupTile(CalculatorSetup setup) {
    final theme = Theme.of(context);
    final strings = S.of(context);
    final date = MaterialLocalizations.of(context)
        .formatShortDate(setup.savedAt.toLocal());
    final units = _unitsName(setup, strings);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: _saving ? null : () => _open(setup),
        leading: Icon(
          Icons.bookmark_outline_rounded,
          color: theme.colorScheme.primary,
        ),
        title: Text(setup.name, style: theme.textTheme.titleMedium),
        subtitle: Text(
          widget.calculator == null
              ? '${_calculatorName(setup.calculator, strings)}\n$units · $date'
              : '$units · $date',
        ),
        isThreeLine: widget.calculator == null,
        trailing: PopupMenuButton<_SetupAction>(
          enabled: !_saving,
          tooltip: '${strings.Chat_more_actions} · ${setup.name}',
          icon: const Icon(Icons.more_horiz_rounded),
          onSelected: (action) => _manage(setup, action),
          itemBuilder: (context) => [
            PopupMenuItem(
              value: _SetupAction.rename,
              child: Text(strings.Chat_rename),
            ),
            PopupMenuItem(
              value: _SetupAction.delete,
              child: Text(strings.Chat_delete,
                  style: TextStyle(color: theme.colorScheme.error)),
            ),
          ],
        ),
      ),
    );
  }
}

String _unitsName(CalculatorSetup setup, S strings) =>
    setup.unitSystem == UnitSystem.si
        ? strings.Calculator_si_name
        : strings.Calculator_us_name;

Future<String?> requestSetupName(BuildContext context, {String? initialName}) {
  final formKey = GlobalKey<FormState>();
  final strings = S.of(context);
  var name = initialName ?? '';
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
        title: Text(initialName == null
            ? strings.Calculator_save_setup
            : strings.Calculator_rename_setup),
        scrollable: true,
        content: Form(
          key: formKey,
          child: TextFormField(
            autofocus: true,
            initialValue: initialName,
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
