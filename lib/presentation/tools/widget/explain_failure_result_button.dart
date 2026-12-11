import 'package:domain/chat/entities/chat_calculator_quantity.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../../chat/viewModels/chat_view_model.dart';
import '../../settings/views/settings_page.dart';
import '../model/calc_report.dart';

class ExplainFailureResultButton extends StatelessWidget {
  const ExplainFailureResultButton({super.key, required this.buildReport});

  final CalcReport Function() buildReport;

  @override
  Widget build(BuildContext context) {
    final (isLoggedIn, canDraft) = context.select(
      (ChatViewModel? chat) => (
        chat?.isLoggedIn ?? false,
        chat?.canDraftCalculatorExplanation ?? false,
      ),
    );
    if (!isLoggedIn) return const SizedBox.shrink();
    final strings = S.of(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: OutlinedButton.icon(
        onPressed: canDraft ? () => _openDraft(context) : null,
        icon: const Icon(Icons.chat_bubble_outline_rounded),
        label: Text(strings.Calculator_explain_result),
      ),
    );
  }

  Future<void> _openDraft(BuildContext context) async {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final chat = context.read<ChatViewModel>();
    final strings = S.of(context);
    final files = chat.pendingFiles;
    if (files.isNotEmpty) {
      final session = chat.chatSessionKey;
      final selection = chat.chatSelectionRevision;
      final keepFiles = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(strings.Calculator_explain_pending_files_title),
          content: Text(strings.Calculator_explain_pending_files_message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(strings.Chat_cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(strings.Calculator_explain_keep_files),
            ),
          ],
        ),
      );
      if (keepFiles != true ||
          !context.mounted ||
          ModalRoute.of(context)?.isCurrent != true ||
          chat.chatSessionKey != session ||
          chat.chatSelectionRevision != selection ||
          !listEquals(chat.pendingFiles, files)) {
        return;
      }
    }

    final report = buildReport();
    final results = _calculatorResults(report);
    final reportText = _calculatorReportText(report, results.text);
    final draft = '${report.title}\n\n'
        '${strings.Calculator_explain_result_instruction}\n\n$reportText';
    if (!chat.draftCalculatorExplanation(
          draft,
          calculatorReportText: reportText,
          calculatorQuantities: results.quantities,
        ) ||
        !context.mounted) {
      return;
    }
    final navigator = Navigator.of(context, rootNavigator: true);
    var returningFromSettings = false;
    navigator.popUntil((route) {
      returningFromSettings =
          !route.isFirst && route.settings.name == SettingsPage.routeName;
      return route.isFirst || returningFromSettings;
    });
    if (returningFromSettings) {
      navigator.pop(SettingsPage.openedCalculatorDraft);
    }
  }
}

String _calculatorReportText(CalcReport report, String results) {
  final draft = StringBuffer()
    ..writeln('${report.units.name} (${report.units.summary})');

  for (final section in report.inputs.whereType<ValuesSection>()) {
    draft
      ..writeln()
      ..writeln(section.title);
    for (final entry in section.entries) {
      if (entry.value == null) continue;
      final unit = entry.unit.isEmpty ? '' : ' ${entry.unit}';
      draft.writeln('${entry.label}: ${_briefValue(entry.value)}$unit');
    }
  }
  if (results.isNotEmpty) {
    draft
      ..writeln()
      ..writeln(results);
  }
  if (report.notes.isNotEmpty) {
    draft.writeln();
    for (final note in report.notes) {
      draft.writeln('- $note');
    }
  }
  return draft.toString().trimRight();
}

final _headerWithUnit = RegExp(r'^(.+?)\s+\(([^()]*)\)$');

({String text, List<ChatCalculatorQuantity> quantities}) _calculatorResults(
    CalcReport report) {
  final blocks = <String>[];
  final quantities = <ChatCalculatorQuantity>[];
  for (final section in report.results.whereType<TableSection>()) {
    final lines = [section.title, section.headers.join(' | ')];
    for (final row in section.rows) {
      lines.add(row.map(_briefValue).join(' | '));
      for (var index = 1;
          index < section.headers.length && index < row.length;
          index++) {
        final value = row[index];
        if (value is! num || !value.isFinite) continue;
        final header = section.headers[index];
        final parts = _headerWithUnit.firstMatch(header);
        final label = parts?.group(1) ?? header;
        final rowName = row.first is String ? row.first : section.title;
        quantities.add(ChatCalculatorQuantity(
          label: '${report.title} · $rowName · $label',
          value: value.toString(),
          unit: parts?.group(2) ?? '',
        ));
      }
    }
    blocks.add(lines.join('\n'));
  }
  return (text: blocks.join('\n\n').trimRight(), quantities: quantities);
}

String _briefValue(Object? value) {
  if (value == null) return '—';
  final text = value.toString();
  // An explicitly listed layup can be much larger than its compact notation.
  const retained = 180;
  if (text.length <= retained * 2 + 3) return text;
  return '${text.substring(0, retained)} … ${text.substring(text.length - retained)}';
}
