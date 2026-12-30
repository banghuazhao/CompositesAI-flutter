import 'package:flutter/material.dart';

import '../viewModels/chat_view_model.dart';

/// Retire only the history route on logout or invalidation. A nested dialog
/// or a different page may already cover it when the account changes.
Future<T?> showHistorySheet<T extends Object>({
  required BuildContext context,
  required ChatViewModel model,
  required WidgetBuilder builder,
  bool trackSelection = false,
  bool showDragHandle = false,
}) async {
  if (model.isDisposed ||
      !model.isLoggedIn ||
      ModalRoute.of(context)?.isCurrent != true) {
    return null;
  }
  final session = model.chatSessionKey;
  final revision = model.chatSelectionRevision;
  var invalidated = false;
  bool current() =>
      !invalidated &&
      context.mounted &&
      !model.isDisposed &&
      model.chatSessionKey == session &&
      (!trackSelection || model.chatSelectionRevision == revision);
  final navigator = Navigator.of(context);
  final route = ModalBottomSheetRoute<T>(
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: showDragHandle,
    constraints: const BoxConstraints(maxWidth: 560),
    capturedThemes:
        InheritedTheme.capture(from: context, to: navigator.context),
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    builder: (_) {
      if (!current()) return const SizedBox.shrink();
      return ListenableBuilder(
        listenable: model,
        builder: (context, _) =>
            current() ? builder(context) : const SizedBox.shrink(),
      );
    },
  );

  void checkSession() {
    if (invalidated || current()) return;
    invalidated = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (route.isActive && navigator.mounted) navigator.removeRoute(route);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  final changes = Listenable.merge([model, model.disposalListenable]);
  changes.addListener(checkSession);
  try {
    final choice = await navigator.push(route);
    return current() ? choice : null;
  } finally {
    changes.removeListener(checkSession);
  }
}
