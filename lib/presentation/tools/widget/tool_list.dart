import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/util/app_interactions.dart';
import 'package:swiftcomp/util/app_theme.dart';

import '../model/tool_model.dart';

void openCalculator(BuildContext context, Tool tool) {
  FocusManager.instance.primaryFocus?.unfocus();
  AppHaptics.light();
  Navigator.of(context).push<void>(MaterialPageRoute(builder: tool.page));
}

/// Both entry points use the same title, purpose and destination for a tool.
class ToolList extends StatelessWidget {
  const ToolList({super.key, required this.tools, this.showInfo = true});

  final List<Tool> tools;
  final bool showInfo;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final (index, tool) in tools.indexed) ...[
            if (index > 0) const Divider(indent: 16, endIndent: 16),
            _ToolTile(tool: tool, showInfo: showInfo),
          ],
        ],
      ),
    );
  }
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({required this.tool, required this.showInfo});

  final Tool tool;
  final bool showInfo;

  Future<void> _showDetails(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final open = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tool.title),
        scrollable: true,
        content: tool.description(context),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(MaterialLocalizations.of(context).closeButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(S.of(context).Calculator_open_tool),
          ),
        ],
      ),
    );
    if (open == true && context.mounted) openCalculator(context, tool);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final accent = switch (tool.group) {
      ToolGroup.lamina => scheme.primary,
      ToolGroup.laminate =>
        dark ? const Color(0xFF77DCD0) : const Color(0xFF00766F),
      ToolGroup.micromechanics =>
        dark ? const Color(0xFFFFC688) : const Color(0xFF99530D),
    };
    return Row(
      children: [
        Expanded(
          child: Semantics(
            button: true,
            child: InkWell(
              onTap: () => openCalculator(context, tool),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(14, 14, 0, 14),
                child: Row(
                  children: [
                    if (MediaQuery.textScalerOf(context).scale(16) <= 24) ...[
                      Ink(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: dark ? .16 : .09),
                          borderRadius: BorderRadius.circular(AppRadii.md),
                        ),
                        child: Icon(tool.icon, size: 23, color: accent),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tool.title,
                              style: theme.textTheme.titleMedium
                                  ?.copyWith(height: 1.25)),
                          const SizedBox(height: AppSpacing.xxs),
                          Text(tool.summary,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 13,
                                color: scheme.onSurfaceVariant,
                              )),
                        ],
                      ),
                    ),
                    if (!showInfo)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm),
                        child: Icon(Icons.chevron_right_rounded,
                            color: scheme.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (showInfo)
          IconButton(
            tooltip: '${S.of(context).Description} · ${tool.title}',
            icon: const Icon(Icons.info_outline_rounded, size: 21),
            style: IconButton.styleFrom(minimumSize: const Size.square(48)),
            color: scheme.onSurfaceVariant,
            onPressed: () => _showDetails(context),
          ),
      ],
    );
  }
}
