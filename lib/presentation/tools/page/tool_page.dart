import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/util/app_theme.dart';

import '../model/tool_model.dart';
import '../widget/tool_list.dart';
import '../widget/unit_system_picker.dart';
import 'laminate_failure_page.dart';
import 'saved_calculator_setups_page.dart';
import 'tool_catalog.dart';

class ToolPage extends StatefulWidget {
  const ToolPage({super.key});

  @override
  State<ToolPage> createState() => _ToolPageState();
}

class _ToolPageState extends State<ToolPage> {
  final _search = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _clearSearch() {
    setState(_search.clear);
    _focus.requestFocus();
  }

  void _focusSearch() {
    _focus.requestFocus();
    _search.selection =
        TextSelection(baseOffset: 0, extentOffset: _search.text.length);
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true):
            _focusSearch,
        const SingleActivator(LogicalKeyboardKey.keyF, meta: true):
            _focusSearch,
      },
      child: FocusScope(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: Text(strings.Chat_composite_calculators,
                maxLines: 1, overflow: TextOverflow.ellipsis),
            actions: const [UnitSystemButton(), SizedBox(width: 8)],
          ),
          body: SafeArea(
            top: false,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: LayoutBuilder(builder: _buildDirectory),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDirectory(BuildContext context, BoxConstraints constraints) {
    final strings = S.of(context);
    final query = _search.text.trim();
    final tools = calculatorTools(strings)
        .where((tool) => query.isEmpty || tool.matches(query, strings))
        .toList();
    final sections = <ToolGroup, List<Tool>>{};
    for (final tool in tools) {
      (sections[tool.group] ??= []).add(tool);
    }
    final wide = constraints.maxWidth >= 760 &&
        MediaQuery.textScalerOf(context).scale(16) <= 22;
    final gutter = wide ? AppSpacing.lg : AppSpacing.md;
    final search = TextField(
      key: const Key('tool-search'),
      controller: _search,
      focusNode: _focus,
      textInputAction: TextInputAction.search,
      onChanged: (_) => setState(() {}),
      onSubmitted: (_) {
        if (tools.length == 1) openCalculator(context, tools.single);
      },
      decoration: InputDecoration(
        hintText: strings.Calculator_search_tools,
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                tooltip: strings.Chat_clear_search,
                icon: const Icon(Icons.close_rounded),
                onPressed: _clearSearch,
              ),
      ),
    );
    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(gutter, gutter, gutter, AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (wide)
            Row(children: [
              Expanded(child: search),
              const SizedBox(width: AppSpacing.md),
              const _SavedActions(),
            ])
          else ...[
            search,
            if (query.isEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              const _SavedActions(),
            ],
          ],
          const SizedBox(height: AppSpacing.md),
          if (tools.isEmpty)
            _emptyResults(context)
          else if (wide && sections.length > 1)
            _columns(sections)
          else
            _ToolSections(groups: sections.entries),
        ],
      ),
    );
  }

  Widget _columns(Map<ToolGroup, List<Tool>> sections) {
    // The full laminate group is as tall as the other two put together.
    // With filtered results, keep each of the two remaining groups visible.
    final right = sections.containsKey(ToolGroup.laminate)
        ? ToolGroup.laminate
        : sections.keys.last;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
            child: _ToolSections(
          groups: sections.entries.where((entry) => entry.key != right),
        )),
        const SizedBox(width: AppSpacing.lg),
        Expanded(
            child: _ToolSections(
          groups: sections.entries.where((entry) => entry.key == right),
        )),
      ],
    );
  }

  Widget _emptyResults(BuildContext context) {
    final strings = S.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
      child: Column(
        children: [
          Icon(Icons.search_off_rounded,
              size: 36, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: AppSpacing.sm),
          Semantics(
            liveRegion: true,
            child: Text(strings.Calculator_no_tool_matches,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium),
          ),
          TextButton(
              onPressed: _clearSearch, child: Text(strings.Chat_clear_search)),
        ],
      ),
    );
  }
}

class _SavedActions extends StatelessWidget {
  const _SavedActions();

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final style = TextButton.styleFrom(
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: 10),
    );
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: AppSpacing.xs,
      children: [
        Tooltip(
          message: strings.Calculator_saved_setups,
          excludeFromSemantics: true,
          child: TextButton.icon(
            onPressed: () {
              FocusManager.instance.primaryFocus?.unfocus();
              Navigator.of(context).push<void>(MaterialPageRoute(
                builder: (_) => const SavedCalculatorSetupsPage(
                  buildEditor: buildSavedCalculatorEditor,
                ),
              ));
            },
            icon: const Icon(Icons.bookmarks_outlined, size: 19),
            label: Text(strings.Calculator_saved_setups),
            style: style,
          ),
        ),
        TextButton.icon(
          onPressed: () {
            FocusManager.instance.primaryFocus?.unfocus();
            openSavedFailureRuns(context);
          },
          icon: const Icon(Icons.history_rounded, size: 21),
          label: Text(strings.Calculator_failure_history),
          style: style,
        ),
      ],
    );
  }
}

class _ToolSections extends StatelessWidget {
  const _ToolSections({required this.groups});

  final Iterable<MapEntry<ToolGroup, List<Tool>>> groups;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, group) in groups.indexed) ...[
          if (index > 0) const SizedBox(height: AppSpacing.lg),
          Semantics(
            header: true,
            child: Text(group.key.title(S.of(context)),
                style: Theme.of(context).textTheme.titleMedium),
          ),
          const SizedBox(height: AppSpacing.xs),
          ToolList(tools: group.value),
        ],
      ],
    );
  }
}
