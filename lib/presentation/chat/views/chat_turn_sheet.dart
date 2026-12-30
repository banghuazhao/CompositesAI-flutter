import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../model/chat_quote.dart';
import '../viewModels/chat_view_model.dart';
import 'chat_follow_up_questions.dart';

/// Keep the picker tied to the exact conversation that opened it, even if
/// another route covers it during a branch or account switch.
Future<T?> showChatTurnSheet<T>(
  BuildContext context, {
  required ChatViewModel model,
  required bool Function() isCurrent,
  required String title,
  required Widget Function(BuildContext, ValueChanged<T>) builder,
}) async {
  final owner = ModalRoute.of(context);
  if (owner == null || !owner.isCurrent || !isCurrent()) return null;
  final navigator = Navigator.of(context);
  late final ModalBottomSheetRoute<T> route;
  var retired = false;

  bool available() =>
      !retired && context.mounted && owner.isActive && isCurrent();

  void check() {
    if (retired || available()) return;
    retired = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (navigator.mounted && route.isActive) navigator.removeRoute(route);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void finish(T? value) {
    if (route.isCurrent && available()) navigator.pop(value);
  }

  // Removing the screen itself need not produce a model notification.
  void watchOwner() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (retired || !route.isActive) return;
      if (!context.mounted || !owner.isActive) {
        check();
      } else {
        watchOwner();
      }
    });
  }

  route = ModalBottomSheetRoute<T>(
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    capturedThemes:
        InheritedTheme.capture(from: context, to: navigator.context),
    builder: (context) {
      if (!available()) return const SizedBox.shrink();
      return SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints:
              BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 20, end: 8),
                child: Row(children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium),
                    ),
                  ),
                  CloseButton(onPressed: () => finish(null)),
                ]),
              ),
              Flexible(child: builder(context, finish)),
            ],
          ),
        ),
      );
    },
  );
  final changes = Listenable.merge([model, model.disposalListenable]);
  changes.addListener(check);
  watchOwner();
  try {
    final result = await navigator.push(route);
    return available() && owner.isCurrent ? result : null;
  } finally {
    retired = true;
    changes.removeListener(check);
  }
}

/// Null dismisses the sheet. An empty suggestion asks for just the quotation.
Future<String?> showChatFollowUpSheet(
  BuildContext context, {
  required ChatViewModel model,
  required bool Function() isCurrent,
  required String messageId,
  required String question,
  required String answer,
  required List<String> previousQuestions,
  required bool hasSources,
}) {
  final strings = S.maybeOf(context) ?? S();
  final prompt = question.substring(chatDraftQuoteLength(question)).trim();
  final preview = answer.characters
      .take(240)
      .toString()
      .replaceAll(RegExp(r'^#+\s+|\*\*|__|`', multiLine: true), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return showChatTurnSheet<String>(
    context,
    model: model,
    isCurrent: isCurrent,
    title: strings.Chat_follow_up_answer,
    builder: (context, select) {
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      return SingleChildScrollView(
        key: const Key('chat-follow-up-sheet'),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (prompt.isNotEmpty) ...[
                      Text(prompt,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall),
                      const SizedBox(height: 8),
                    ],
                    Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.format_quote_rounded,
                              color: colors.primary, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(preview,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                    color: colors.onSurfaceVariant,
                                    height: 1.45)),
                          ),
                        ]),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            ChatFollowUpQuestions(
              inSheet: true,
              messageId: messageId,
              question: question,
              previousQuestions: previousQuestions,
              answer: answer,
              hasSources: hasSources,
              onSelected: select,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('chat-custom-follow-up'),
              icon: const Icon(Icons.edit_outlined, size: 20),
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => select(''),
              label: Text(strings.Chat_write_follow_up),
            ),
            const SizedBox(height: 10),
            Text(strings.Chat_follow_up_draft_hint,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: colors.onSurfaceVariant)),
          ],
        ),
      );
    },
  );
}
