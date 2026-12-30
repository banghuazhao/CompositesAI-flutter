import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/util/app_theme.dart';
import 'package:swiftcomp/util/export/chat_export_destination.dart';

String exportOutcomeMessage(S s, ChatExportOutcome outcome,
        {String? success}) =>
    switch (outcome) {
      ChatExportOutcome.success => success ?? s.Chat_history_export_shared,
      ChatExportOutcome.cancelled => s.Chat_history_export_cancelled,
      ChatExportOutcome.unavailable => s.Chat_history_export_unconfirmed,
    };

/// Scroll the entire panel on small screens, including when editing a file name.
class HistoryExportFrame extends StatelessWidget {
  const HistoryExportFrame({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.onBack,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = MaterialLocalizations.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .84),
          child: SingleChildScrollView(
            primary: false,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    if (onBack != null)
                      IconButton(
                        key: const Key('chat-history-export-back'),
                        tooltip: strings.backButtonTooltip,
                        onPressed: onBack,
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                    Expanded(
                        child: Semantics(
                      header: true,
                      child: Text(title,
                          style: theme.textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700)),
                    )),
                    IconButton(
                      key: const Key('chat-history-export-close'),
                      tooltip: strings.closeButtonTooltip,
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ]),
                  if (subtitle case final text?)
                    Text(text,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 18),
                  ...children,
                ]),
          ),
        ),
      ),
    );
  }
}

class HistoryExportNote extends StatelessWidget {
  const HistoryExportNote(this.text,
      {super.key, this.error = false, this.icon = Icons.info_outline_rounded});

  final String text;
  final bool error;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final color = error ? colors.onErrorContainer : colors.onSurfaceVariant;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: error ? colors.errorContainer : colors.surfaceContainer,
          borderRadius: BorderRadius.circular(AppRadii.md),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(error ? Icons.error_outline_rounded : icon,
              size: 19, color: error ? color : colors.primary),
          const SizedBox(width: 10),
          Expanded(
              child: Text(text,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: color, height: 1.45))),
        ]),
      ),
    );
  }
}
