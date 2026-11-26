import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/util/app_interactions.dart';

import '../model/DescriptionModels.dart';
import '../model/calculator_setup.dart';
import '../model/tool_model.dart';
import '../widget/unit_system_picker.dart';
import 'UDFRC_rules_of_mixture_page.dart';
import 'lamina_engineering_constants_page.dart';
import 'lamina_stress_strain_page.dart';
import 'laminate_3d_properties_page.dart';
import 'laminate_failure_page.dart';
import 'laminate_plate_properties_page.dart';
import 'laminate_stress_strain_page.dart';
import 'saved_calculator_setups_page.dart';

class ToolPage extends StatelessWidget {
  const ToolPage({super.key});

  @override
  Widget build(BuildContext context) {
    final strings = S.of(context);
    final lamina = _ToolSection(
      title: strings.Calculator_group_lamina,
      tools: [
        Tool(
          icon: Icons.timeline_rounded,
          title: strings.Lamina_stressstrain,
          description: (context) => DescriptionModels.getDescription(
              DescriptionType.lamina_stress_strain, context),
          page: (_) => LaminaStressStrainPage(),
        ),
        Tool(
          icon: Icons.rotate_90_degrees_ccw_outlined,
          title: strings.Lamina_engineering_constants,
          description: (context) => DescriptionModels.getDescription(
              DescriptionType.lamina_engineering_constants, context),
          page: (_) => const LaminaEngineeringConstantsPage(),
        ),
      ],
    );
    final laminate = _ToolSection(
      title: strings.Calculator_group_laminate,
      tools: [
        Tool(
          icon: Icons.multiline_chart_rounded,
          title: strings.Laminar_stressstrain,
          description: (context) => DescriptionModels.getDescription(
              DescriptionType.laminate_stress_strain, context),
          page: (_) => const LaminateStressStrainPage(),
        ),
        Tool(
          icon: Icons.layers_outlined,
          title: strings.Laminate_plate_properties,
          description: (context) => DescriptionModels.getDescription(
              DescriptionType.Laminate_plate_properties, context),
          page: (_) => const LaminatePlatePropertiesPage(),
        ),
        Tool(
          icon: Icons.view_in_ar_outlined,
          title: strings.Laminate_3D_properties,
          description: (context) => DescriptionModels.getDescription(
              DescriptionType.laminate_3d_properties, context),
          page: (_) => const Laminate3DPropertiesPage(),
        ),
        Tool(
          icon: Icons.fact_check_outlined,
          title: strings.Calculator_laminate_failure,
          description: laminateFailureDescription,
          page: (_) => const LaminateFailurePage(),
        ),
      ],
    );
    final micromechanics = _ToolSection(
      title: strings.Calculator_group_micromechanics,
      tools: [
        Tool(
          icon: Icons.grain_rounded,
          title: strings.UDFRC_Properties,
          description: (context) => DescriptionModels.getDescription(
              DescriptionType.UDFRC_rules_of_mixtures, context),
          page: (_) => const RulesOfMixturePage(),
        ),
      ],
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(strings.Chat_composite_calculators,
            maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: strings.Calculator_saved_setups,
            icon: const Icon(Icons.bookmarks_outlined),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => const SavedCalculatorSetupsPage(
                  buildEditor: _buildSavedEditor,
                ),
              ),
            ),
          ),
          const UnitSystemButton(),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1040),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 760;
                return ListView(
                  padding: EdgeInsets.fromLTRB(
                    wide ? 24 : 16,
                    20,
                    wide ? 24 : 16,
                    24,
                  ),
                  children: wide
                      ? [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    lamina,
                                    const SizedBox(height: 20),
                                    micromechanics,
                                  ],
                                ),
                              ),
                              const SizedBox(width: 20),
                              Expanded(child: laminate),
                            ],
                          ),
                        ]
                      : [
                          lamina,
                          const SizedBox(height: 20),
                          laminate,
                          const SizedBox(height: 20),
                          micromechanics,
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

Widget _buildSavedEditor(CalculatorSetup setup) => switch (setup.calculator) {
      CalculatorKind.laminaStressStrain =>
        LaminaStressStrainPage(initialSetup: setup),
      CalculatorKind.laminaEngineeringConstants =>
        LaminaEngineeringConstantsPage(initialSetup: setup),
      CalculatorKind.laminateStressStrain =>
        LaminateStressStrainPage(initialSetup: setup),
      CalculatorKind.laminatePlateProperties =>
        LaminatePlatePropertiesPage(initialSetup: setup),
      CalculatorKind.laminate3DProperties =>
        Laminate3DPropertiesPage(initialSetup: setup),
      CalculatorKind.rulesOfMixture => RulesOfMixturePage(initialSetup: setup),
    };

class _ToolSection extends StatelessWidget {
  const _ToolSection({required this.title, required this.tools});

  final String title;
  final List<Tool> tools;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 8),
          child: Semantics(
            header: true,
            child: Text(title, style: theme.textTheme.titleMedium),
          ),
        ),
        SizedBox(
          width: double.infinity,
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (index, tool) in tools.indexed) ...[
                  if (index > 0) const Divider(indent: 60),
                  _ToolTile(tool: tool),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({required this.tool});

  final Tool tool;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: () {
              AppHaptics.light();
              Navigator.of(context).push<void>(
                MaterialPageRoute(builder: tool.page),
              );
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 9, 0, 9),
              child: Row(
                children: [
                  Ink(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(tool.icon, size: 20, color: scheme.primary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      tool.title,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: '${S.of(context).Description} · ${tool.title}',
          icon: const Icon(Icons.info_outline_rounded, size: 18),
          color: scheme.onSurfaceVariant,
          onPressed: () => showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              title: Text(tool.title),
              scrollable: true,
              content: tool.description(context),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child:
                      Text(MaterialLocalizations.of(context).closeButtonLabel),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 2),
      ],
    );
  }
}
