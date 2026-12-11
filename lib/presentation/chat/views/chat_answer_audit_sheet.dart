import 'dart:async';

import 'package:domain/chat/entities/chat_calculator_quantity.dart';
import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../model/chat_answer_audit.dart';
import '../model/chat_citation.dart';
import 'chat_citation_widgets.dart';

Future<void> showChatAnswerAuditSheet(
  BuildContext context, {
  required String markdown,
  required List<ChatCitation> citations,
  List<ChatCalculatorQuantity> solverQuantities = const [],
  bool Function()? isCurrent,
  Listenable? changes,
  VoidCallback? onDraftApplied,
}) async {
  bool available() => context.mounted && isCurrent?.call() != false;
  if (!available()) return;
  final calculatorResults = List<ChatCalculatorQuantity>.unmodifiable(
    solverQuantities,
  );
  final audit = ChatAnswerAudit.analyze(
    markdown: markdown,
    citations: citations,
    solverQuantities: calculatorResults,
  );
  final navigator = Navigator.of(context);
  late final ModalBottomSheetRoute<void> route;
  var closing = false;
  var draftApplied = false;
  bool citationCurrent() => !closing && route.isActive && available();

  void close() {
    if (closing) return;
    closing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (navigator.mounted && route.isActive) navigator.removeRoute(route);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void onChange() {
    if (!available()) close();
  }

  route = ModalBottomSheetRoute<void>(
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    capturedThemes:
        InheritedTheme.capture(from: context, to: navigator.context),
    builder: (sheetContext) {
      if (!available()) return const SizedBox.shrink();
      return _ChatAnswerAuditSheet(
        audit: audit,
        solverQuantities: calculatorResults,
        onViewCitation: (citation, preferredExcerptIndices) {
          if (!citationCurrent() || !route.isCurrent) return;
          unawaited(ChatCitationSheets.showCitation(
            sheetContext,
            citation,
            isCurrent: citationCurrent,
            changes: changes,
            preferredExcerptIndices: preferredExcerptIndices,
            onDraftApplied: () {
              if (!citationCurrent()) return;
              draftApplied = true;
              close();
            },
          ));
        },
      );
    },
  );
  changes?.addListener(onChange);
  try {
    await navigator.push(route);
  } finally {
    closing = true;
    changes?.removeListener(onChange);
  }
  if (draftApplied && available()) onDraftApplied?.call();
}

class _ChatAnswerAuditSheet extends StatelessWidget {
  const _ChatAnswerAuditSheet({
    required this.audit,
    required this.solverQuantities,
    required this.onViewCitation,
  });

  final ChatAnswerAudit audit;
  final List<ChatCalculatorQuantity> solverQuantities;
  final void Function(ChatCitation, List<int>) onViewCitation;

  @override
  Widget build(BuildContext context) {
    final strings = S.maybeOf(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 12),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.81,
          maxWidth: 720,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          children: [
            Text(
              strings?.Chat_audit_title ?? 'Audit answer',
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              strings?.Chat_audit_intro ??
                  'Review the quantities and assumptions behind this answer.',
            ),
            const SizedBox(height: 8),
            Text(
              strings?.Chat_audit_review_note ??
                  'Check the source context before using a matched value.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            if (audit.isEmpty) ...[
              const SizedBox(height: 24),
              Text(
                strings?.Chat_audit_empty ??
                    'No engineering quantities or explicit assumptions were found.',
              ),
            ],
            if (audit.quantities.isNotEmpty) ...[
              _section(context, strings?.Chat_audit_quantities ?? 'Quantities'),
              for (final quantity in audit.quantities)
                _quantityTile(context, quantity),
            ],
            if (audit.assertions.isNotEmpty) ...[
              _section(
                context,
                strings?.Chat_audit_assertions ?? 'Engineering assertions',
              ),
              for (final statement in audit.assertions)
                _statementTile(context, statement),
            ],
            if (audit.assumptions.isNotEmpty) ...[
              _section(
                context,
                strings?.Chat_audit_assumptions ?? 'Assumptions to confirm',
              ),
              for (final statement in audit.assumptions)
                _statementTile(context, statement),
            ],
            if (solverQuantities.isNotEmpty) ...[
              const SizedBox(height: 12),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                leading: const Icon(Icons.calculate_outlined),
                title: Text(
                  strings?.Chat_audit_calculator_results ??
                      'Calculator results',
                ),
                childrenPadding: const EdgeInsets.only(bottom: 8),
                children: [
                  for (final item in solverQuantities)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(item.label),
                      subtitle:
                          SelectableText(_formatValue(item.value, item.unit)),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _section(BuildContext context, String label) {
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 8),
      child: Semantics(
        header: true,
        child: Text(label, style: Theme.of(context).textTheme.titleMedium),
      ),
    );
  }

  Widget _quantityTile(BuildContext context, ChatAuditQuantity quantity) {
    final strings = S.maybeOf(context);
    final hasUnit = quantity.unit.isNotEmpty;
    final statusText = switch (quantity.sourceMatch) {
      ChatAuditSourceMatch.foundInExcerpt => hasUnit
          ? strings?.Chat_audit_quote_match ??
              'Value and unit found in source excerpt'
          : strings?.Chat_audit_value_match ?? 'Value found in source excerpt',
      ChatAuditSourceMatch.absentFromExcerpts => hasUnit
          ? strings?.Chat_audit_quote_unmatched ??
              'Value and unit not found in cited excerpts'
          : strings?.Chat_audit_value_unmatched ??
              'Value not found in cited excerpts',
      ChatAuditSourceMatch.noLinkedSource =>
        strings?.Chat_audit_no_source ?? 'No source linked',
    };
    final matchingSourceTitles = quantity.matchingSources
        .map((source) => source.displayTitle)
        .join(', ');
    final calculator = quantity.calculatorQuantity;
    final text = Theme.of(context).textTheme;
    return _entry(
      context,
      children: [
        Text(_formatValue(quantity.value, quantity.unit),
            style: text.titleMedium),
        Text(quantity.statement.text),
        Text(statusText, style: text.labelLarge),
        if (matchingSourceTitles.isNotEmpty)
          Text(matchingSourceTitles, style: text.bodySmall),
        if (calculator != null) ...[
          Text(
            hasUnit
                ? strings?.Chat_audit_solver_match ??
                    'Value and unit match the calculator result'
                : strings?.Chat_audit_solver_value_match ??
                    'Value matches the calculator result',
            style: text.labelLarge,
          ),
          Text(calculator.label, style: text.bodySmall),
        ],
        _citationButtons(
          context,
          quantity.statement.sources,
          matchingExcerptIndices: quantity.matchingExcerptIndices,
        ),
      ],
    );
  }

  Widget _statementTile(BuildContext context, ChatAuditStatement statement) {
    final strings = S.maybeOf(context);
    return _entry(
      context,
      children: [
        Text(statement.text),
        Text(
          statement.sources.isEmpty
              ? strings?.Chat_audit_no_source ?? 'No source linked'
              : strings?.Chat_audit_check_cited_assertion ??
                  'Review the cited source',
          style: Theme.of(context).textTheme.labelLarge,
        ),
        _citationButtons(context, statement.sources),
      ],
    );
  }

  Widget _entry(BuildContext context, {required List<Widget> children}) {
    final colors = Theme.of(context).colorScheme;
    return Card.outlined(
      margin: const EdgeInsets.only(bottom: 8),
      color: colors.surface,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: children,
        ),
      ),
    );
  }

  Widget _citationButtons(
    BuildContext context,
    List<ChatCitation> citations, {
    Map<int, List<int>> matchingExcerptIndices = const {},
  }) {
    if (citations.isEmpty) return const SizedBox.shrink();
    final strings = S.maybeOf(context);
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final citation in citations)
          TextButton.icon(
            onPressed: () => onViewCitation(
                citation, matchingExcerptIndices[citation.number] ?? const []),
            icon: const Icon(Icons.article_outlined, size: 18),
            label: Text(
              strings?.Chat_audit_view_citation(citation.number.toString()) ??
                  'View source ${citation.number}',
            ),
          ),
      ],
    );
  }

  String _formatValue(String value, String unit) =>
      unit.isEmpty ? value : '$value $unit';
}
