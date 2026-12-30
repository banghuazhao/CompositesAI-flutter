import 'package:domain/chat/entities/chat.dart';
import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/util/export/chat_export_destination.dart';

import '../viewModels/chat_view_model.dart';
import 'chat_history_export.dart';
import 'chat_history_export_frame.dart';
import 'chat_history_sheet.dart';

Future<void> showChatShare(BuildContext context, ChatViewModel model, Chat chat,
    {ChatExportDestination destination = const ChatExportDestination()}) async {
  final file = await showHistorySheet<bool>(
    context: context,
    model: model,
    trackSelection: true,
    showDragHandle: true,
    builder: (_) => _SharePanel(model, chat, destination),
  );
  if (file == true && context.mounted) {
    await showChatExport(context, model, [chat], destination: destination);
  }
}

class _SharePanel extends StatefulWidget {
  const _SharePanel(this.model, this.chat, this.destination);

  final ChatViewModel model;
  final Chat chat;
  final ChatExportDestination destination;

  @override
  State<_SharePanel> createState() => _SharePanelState();
}

class _SharePanelState extends State<_SharePanel> {
  late final _session = widget.model.chatSessionKey;
  late final _selection = widget.model.chatSelectionRevision;
  bool _busy = false;
  bool _error = false;
  String? _feedback;
  String? _link;

  bool get _current =>
      mounted &&
      !widget.model.isDisposed &&
      _session == widget.model.chatSessionKey &&
      _selection == widget.model.chatSelectionRevision &&
      ModalRoute.isCurrentOf(context) == true;

  Future<void> _send(BuildContext button, {required bool copy}) async {
    if (_busy || !_current) return;
    final s = S.maybeOf(context) ?? S();
    setState(() {
      _busy = true;
      _feedback = null;
    });
    try {
      // Create a public snapshot only on explicit request. Retain the same URL
      // when a platform action is cancelled, fails or needs a new user gesture.
      final link = _link ?? await widget.model.createChatShareLink(widget.chat);
      if (!_current || !button.mounted) return;
      if (link == null) {
        _error = true;
        _feedback = s.Chat_history_link_error;
        return;
      }
      _link = link;
      if (copy) {
        await widget.destination.copy(link);
        _feedback = s.Chat_link_copied;
      } else {
        _feedback = exportOutcomeMessage(
            s, await widget.destination.shareLink(button, link));
      }
      _error = false;
    } catch (_) {
      _error = true;
      _feedback = _link == null
          ? s.Chat_history_link_error
          : copy
              ? s.Chat_history_export_copy_error
              : s.Chat_history_export_share_error;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.maybeOf(context) ?? S();
    final theme = Theme.of(context);
    return HistoryExportFrame(
      title: s.Chat_share_chat,
      subtitle: widget.chat.title.trim().isEmpty
          ? s.Chat_untitled_chat
          : widget.chat.title,
      children: [
        Row(children: [
          Icon(Icons.public_rounded,
              color: theme.colorScheme.primary, size: 19),
          const SizedBox(width: 8),
          Expanded(
              child: Text(s.Chat_history_link_public,
                  style: theme.textTheme.titleSmall)),
        ]),
        const SizedBox(height: 6),
        Text(s.Chat_share_chat_description,
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.5)),
        const SizedBox(height: 16),
        if (_link case final link?) ...[
          SelectableText(link,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.primary)),
          const SizedBox(height: 12),
        ],
        if (_feedback case final message?)
          HistoryExportNote(message, error: _error),
        if (_busy)
          const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: LinearProgressIndicator()),
        Builder(
            builder: (button) => FilledButton.icon(
                  key: const Key('chat-history-copy-link'),
                  onPressed: _busy ? null : () => _send(button, copy: true),
                  icon: const Icon(Icons.link_rounded),
                  label: Text(s.Chat_copy_link),
                )),
        const SizedBox(height: 6),
        Builder(
            builder: (button) => OutlinedButton.icon(
                  key: const Key('chat-history-share-link'),
                  onPressed: _busy ? null : () => _send(button, copy: false),
                  icon: const Icon(Icons.ios_share_rounded, size: 19),
                  label: Text(s.Chat_history_share_link),
                )),
        if (_link == null)
          TextButton(
            key: const Key('chat-history-link-file'),
            onPressed: _busy ? null : () => Navigator.pop(context, true),
            child: Text(s.Chat_history_link_file, textAlign: TextAlign.center),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(_link == null ? s.Chat_cancel : s.Chat_composer_done),
        ),
      ],
    );
  }
}
