import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/util/NumberPrecisionHelper.dart';

import '../model/calc_report.dart';
import '../model/failure_criteria.dart';
import '../model/laminate_failure_run.dart';

class SavedLaminateFailureRunsPage extends StatefulWidget {
  const SavedLaminateFailureRunsPage({super.key, required this.buildEditor});

  final Widget Function(LaminateFailureRun run, bool duplicate) buildEditor;

  @override
  State<SavedLaminateFailureRunsPage> createState() =>
      _SavedLaminateFailureRunsPageState();
}

class _SavedLaminateFailureRunsPageState
    extends State<SavedLaminateFailureRunsPage> {
  late var _savedRuns = LaminateFailureRunStore.read();
  final Map<String, LaminateFailureRun> _selected = {};

  void _reload() {
    final savedRuns = LaminateFailureRunStore.read();
    setState(() {
      _savedRuns = savedRuns;
    });
  }

  Future<void> _open(LaminateFailureRun run, {required bool duplicate}) async {
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => widget.buildEditor(run, duplicate),
    ));
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(strings.Calculator_saved_failure_runs)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: FutureBuilder(
              future: _savedRuns,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(strings.Calculator_failure_runs_load_failed),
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
                if (data == null) {
                  return const CircularProgressIndicator();
                }
                if (data.runs.isEmpty && data.unreadable == 0) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      strings.Calculator_no_saved_failure_runs,
                      textAlign: TextAlign.center,
                    ),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (data.unreadable > 0)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          strings.Calculator_some_failure_runs_unreadable,
                        ),
                      ),
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: data.runs.length,
                        itemBuilder: (context, index) {
                          final run = data.runs[index];
                          final selected = _selected.containsKey(run.id);
                          final date = MaterialLocalizations.of(context)
                              .formatShortDate(run.savedAt.toLocal());
                          return ListTile(
                            onTap: () => _open(run, duplicate: false),
                            leading: Semantics(
                              label: strings.Calculator_select_failure_run(
                                run.name,
                              ),
                              child: Checkbox(
                                value: selected,
                                onChanged: selected || _selected.length < 2
                                    ? (checked) => setState(() {
                                          if (checked == true) {
                                            _selected[run.id] = run;
                                          } else {
                                            _selected.remove(run.id);
                                          }
                                        })
                                    : null,
                              ),
                            ),
                            title: Text(run.name),
                            subtitle: Text('${run.inputs.units.name} · $date'),
                            trailing: IconButton(
                              tooltip: strings.Calculator_duplicate_failure_run,
                              onPressed: () => _open(run, duplicate: true),
                              icon: const Icon(Icons.copy_outlined),
                            ),
                          );
                        },
                      ),
                    ),
                    if (data.runs.length >= 2)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        child: FilledButton.icon(
                          icon: const Icon(Icons.compare_arrows_rounded),
                          label: Text(_selected.length == 2
                              ? strings.Calculator_compare_failure_runs
                              : strings.Calculator_select_two_failure_runs),
                          onPressed: _selected.length == 2
                              ? () {
                                  final runs = _selected.values.toList();
                                  Navigator.of(context).push<void>(
                                    MaterialPageRoute(
                                      builder: (_) => _CompareFailureRunsPage(
                                        first: runs[0],
                                        second: runs[1],
                                      ),
                                    ),
                                  );
                                }
                              : null,
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _CompareFailureRunsPage extends StatelessWidget {
  const _CompareFailureRunsPage({required this.first, required this.second});

  final LaminateFailureRun first;
  final LaminateFailureRun second;

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final theme = Theme.of(context);
    final precision = context.watch<NumberPrecisionHelper>().precision;

    Widget pair(Widget left, Widget right) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: left),
            const SizedBox(width: 16),
            Expanded(child: right),
          ],
        );

    Widget header(LaminateFailureRun run) {
      final layup = run.inputs.layup;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(run.name, style: theme.textTheme.titleMedium),
          Text(layup.length > 160 ? '${layup.substring(0, 160)}…' : layup),
          Text(
            '${run.inputs.units.name} · '
            '${strings.Calculator_failure_solver_version(run.solverVersion)}',
            style: theme.textTheme.bodySmall,
          ),
        ],
      );
    }

    Widget outcome(LaminateFailureRun run, FailureCriterion criterion) {
      final outcome = run.outcomes[criterion];
      if (outcome == null) return const Text('—');
      final ratio = CalcReport.formatNumber(
        outcome.strengthRatio,
        precision: precision,
      );
      final surface = outcome.isTop
          ? strings.Calculator_surface_top
          : strings.Calculator_surface_bottom;
      return Semantics(
        label: run.name,
        container: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('R = $ratio', style: theme.textTheme.titleSmall),
            Text(strings.Calculator_chart_ply_surface(outcome.ply, surface)),
            Text('${outcome.angle.toString()}°'),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(strings.Calculator_compare_failure_runs)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: pair(header(first), header(second)),
                  ),
                ),
                if (!first.inputs.hasSameLoads(second.inputs))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Text(
                      strings.Calculator_failure_runs_different_loads,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                for (final criterion in FailureCriterion.values)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            criterion.label,
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          pair(
                            outcome(first, criterion),
                            outcome(second, criterion),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
