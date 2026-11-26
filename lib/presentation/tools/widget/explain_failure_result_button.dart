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

    final draft = _explanationDraft(
      buildReport(),
      strings.Calculator_explain_result_instruction,
    );
    if (!chat.draftCalculatorExplanation(draft) || !context.mounted) return;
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

String _explanationDraft(CalcReport report, String instruction) {
  final draft = StringBuffer()
    ..writeln(report.title)
    ..writeln()
    ..writeln(instruction)
    ..writeln()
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
  for (final section in report.results.whereType<TableSection>()) {
    draft
      ..writeln()
      ..writeln(section.title)
      ..writeln(section.headers.join(' | '));
    for (final row in section.rows) {
      draft.writeln(row.map(_briefValue).join(' | '));
    }
  }
  if (report.notes.isNotEmpty) {
    draft.writeln();
    for (final note in report.notes) {
      draft.writeln('- $note');
    }
  }
  return draft.toString().trimRight();
}

String _briefValue(Object? value) {
  if (value == null) return '—';
  final text = value.toString();
  // An explicitly listed layup can be much larger than its compact notation.
  const retained = 180;
  if (text.length <= retained * 2 + 3) return text;
  return '${text.substring(0, retained)} … ${text.substring(text.length - retained)}';
}
