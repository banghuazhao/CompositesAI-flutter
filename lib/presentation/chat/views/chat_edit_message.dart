import 'package:domain/chat/entities/message.dart';
import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../model/chat_input_check.dart';
import '../viewModels/chat_view_model.dart';
import 'chat_input_check_dialog.dart';
import 'chat_quota_notice.dart';
import 'chat_reading_style.dart';

/// Owns a separate text buffer. The inline composer's draft and pending files
/// belong to a different message, even when editing the latest question.
Future<void> showChatMessageEditor(
  BuildContext context, {
  required ChatViewModel model,
  required Message message,
  required bool Function() isCurrent,
}) async {
  final owner = ModalRoute.of(context);
  if (owner?.isCurrent != true || !isCurrent()) return;
  final navigator = Navigator.of(context, rootNavigator: true);
  final changes = Listenable.merge([model, model.disposalListenable]);
  late final DialogRoute<void> route;
  var closed = false;

  bool available() =>
      !closed && context.mounted && owner!.isActive && isCurrent();

  void checkOwner() {
    if (closed || available()) return;
    closed = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (navigator.mounted && route.isActive) navigator.removeRoute(route);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void observeOwner() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      checkOwner();
      if (!closed) observeOwner();
    });
  }

  route = DialogRoute<void>(
    context: context,
    builder: (_) => _MessageEditor(
      model: model,
      message: message,
      changes: changes,
      available: available,
      close: () {
        if (closed || !route.isCurrent) return;
        closed = true;
        navigator.pop();
      },
    ),
  );
  changes.addListener(checkOwner);
  observeOwner();
  try {
    await navigator.push(route);
  } finally {
    closed = true;
    changes.removeListener(checkOwner);
  }
}

class _MessageEditor extends StatefulWidget {
  const _MessageEditor({
    required this.model,
    required this.message,
    required this.changes,
    required this.available,
    required this.close,
  });

  final ChatViewModel model;
  final Message message;
  final Listenable changes;
  final bool Function() available;
  final VoidCallback close;

  @override
  State<_MessageEditor> createState() => _MessageEditorState();
}

class _MessageEditorState extends State<_MessageEditor> {
  late final _controller = TextEditingController(text: widget.message.content);
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _changed =>
      _controller.text.trim().isNotEmpty &&
      _controller.text.trim() != widget.message.content.trim();

  Future<void> _send() async {
    if (!mounted || _submitting || !_changed || !widget.available()) return;
    final route = ModalRoute.of(context);
    if (route == null || !route.isCurrent) return;
    final model = widget.model;
    final message = widget.message;
    final text = _controller.text;
    bool available() =>
        mounted && widget.available() && _controller.text == text;
    bool current() => available() && route.isCurrent;
    // An edit only sees the original prefix. Later messages and pending
    // composer attachments cannot clarify an ambiguous input.
    final issue = checkChatInputs(
      text,
      hasOtherContext: message.files.isNotEmpty || message.parentId != null,
    );
    if (issue != null) {
      final confirmed = await showChatInputCheck(
        context,
        issue: issue,
        changes: widget.changes,
        isCurrent: available,
      );
      if (!confirmed || !current() || _submitting) return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await model.editMessage(
        message,
        text,
        isCurrent: current,
        onMessageAccepted: widget.close,
      );
      // On admission failure the editor is still open. Keep the user's text
      // and show the error here because the chat snackbar is behind the dialog.
      if (!mounted || !current()) return;
      final error = model.activeError;
      final quota = error?.failure.quota;
      _error =
          quota == null ? error?.message : chatQuotaMessage(context, quota);
    } finally {
      if (mounted && widget.available()) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.maybeOf(context) ?? S();
    final theme = Theme.of(context);
    final files = widget.message.files;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Text(strings.Chat_edit_message,
                  style: theme.textTheme.titleLarge),
              Text(strings.Chat_edit_explanation,
                  style: theme.textTheme.bodyMedium),
              TextField(
                key: const Key('chat-edit-field'),
                controller: _controller,
                autofocus: true,
                selectAllOnFocus: false,
                readOnly: _submitting,
                minLines: 3,
                maxLines: 8,
                keyboardType: TextInputType.multiline,
                textInputAction: TextInputAction.newline,
                style: ChatReadingStyle.body(context),
                decoration: const InputDecoration(border: OutlineInputBorder()),
                onChanged: (_) => setState(() => _error = null),
              ),
              if (files.isNotEmpty) ...[
                Text(strings.Chat_edit_attachments,
                    style: theme.textTheme.labelLarge),
                for (final file in files)
                  Row(children: [
                    const Icon(Icons.attach_file,
                        size: ChatReadingStyle.iconSize),
                    const SizedBox(width: 6),
                    Expanded(
                        child:
                            Text(file.name, style: theme.textTheme.bodySmall)),
                  ]),
              ],
              if (_error != null)
                Semantics(
                  liveRegion: true,
                  child: Text(_error!,
                      style: TextStyle(color: theme.colorScheme.error)),
                ),
              OverflowBar(
                alignment: MainAxisAlignment.end,
                overflowAlignment: OverflowBarAlignment.end,
                spacing: 8,
                children: [
                  TextButton(
                      onPressed: widget.close,
                      child: Text(strings.Chat_cancel)),
                  FilledButton(
                    key: const Key('chat-edit-send'),
                    onPressed: !_submitting && _changed ? _send : null,
                    child: _submitting
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(strings.Chat_edit_send),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
