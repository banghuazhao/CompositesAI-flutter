import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../model/chat_input_check.dart';

/// Confirms only the draft that opened this dialog.
Future<bool> showChatInputCheck(
  BuildContext context, {
  required ChatInputIssue issue,
  required Listenable changes,
  required bool Function() isCurrent,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  var invalidated = false;
  var observing = true;
  var answered = false;
  late final DialogRoute<bool> route;

  void closeIfStale() {
    if (!observing || invalidated || isCurrent()) return;
    invalidated = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (navigator.mounted && route.isActive) navigator.removeRoute(route);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void observeOwner() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      closeIfStale();
      if (observing && !invalidated) observeOwner();
    });
  }

  void choose(bool send) {
    if (answered ||
        invalidated ||
        !navigator.mounted ||
        !route.isCurrent ||
        !isCurrent()) {
      return;
    }
    answered = true;
    navigator.pop(send);
  }

  route = DialogRoute<bool>(
    context: context,
    builder: (dialogContext) {
      final strings = S.maybeOf(dialogContext);
      final question = switch (issue) {
        ChatInputIssue.thicknessBasis =>
          strings?.Chat_input_check_thickness_basis ??
              'Is this thickness for each ply or for the whole laminate?',
        ChatInputIssue.thicknessUnit =>
          strings?.Chat_input_check_thickness_unit ??
              'What unit is the thickness in?',
        ChatInputIssue.loadDirection =>
          strings?.Chat_input_check_load_direction ??
              'What direction or load component does this load act along?',
      };
      return AlertDialog(
        scrollable: true,
        title: Text(
            strings?.Chat_input_check_title ?? 'Check an input before sending'),
        content: Text(question),
        actions: [
          TextButton(
            onPressed: () => choose(true),
            child: Text(strings?.Chat_input_check_send_anyway ?? 'Send anyway'),
          ),
          FilledButton(
            autofocus: true,
            onPressed: () => choose(false),
            child: Text(strings?.Chat_input_check_edit ?? 'Edit message'),
          ),
        ],
      );
    },
  );
  changes.addListener(closeIfStale);
  observeOwner();
  try {
    final send = await navigator.push(route);
    await route.completed;
    return send == true && !invalidated && isCurrent();
  } finally {
    observing = false;
    changes.removeListener(closeIfStale);
  }
}
