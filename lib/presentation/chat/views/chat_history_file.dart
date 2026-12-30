import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/util/app_theme.dart';
import 'package:swiftcomp/util/export/chat_export_destination.dart';
import 'package:swiftcomp/util/export/file_share.dart';

import '../model/chat_export_bundle.dart';
import 'chat_history_export_frame.dart';

/// Saving, sharing and copying all use the exact bytes reviewed here. Retrying
/// a cancelled picker never reloads history or regenerates a different file.
class ChatHistoryFile extends StatefulWidget {
  const ChatHistoryFile({
    super.key,
    required this.format,
    required this.name,
    required this.bytes,
    required this.summary,
    required this.missing,
    required this.destination,
    required this.isCurrent,
    required this.onBack,
  });

  final ChatExportFormat format;
  final String name;
  final Uint8List bytes;
  final String summary;
  final int missing;
  final ChatExportDestination destination;
  final bool Function() isCurrent;
  final VoidCallback onBack;

  @override
  State<ChatHistoryFile> createState() => _ChatHistoryFileState();
}

enum _Action { save, share, copy }

class _ChatHistoryFileState extends State<ChatHistoryFile> {
  late final _name = TextEditingController(text: _baseName(widget.name));
  bool _busy = false;
  bool _error = false;
  String? _feedback;
  String get _extension => widget.format.extension;

  String _baseName(String name) {
    final extension = '.$_extension';
    final raw = name.toLowerCase().endsWith(extension)
        ? name.substring(0, name.length - extension.length)
        : name;
    final safe = FileShare.safeFileName(raw, _extension);
    return safe.substring(0, safe.length - extension.length);
  }

  String get _size {
    final n = widget.bytes.length;
    if (n < 1024) return '$n B';
    if (n < 1024 * 1024) return '${(n / 1024).toStringAsFixed(1)} KB';
    return '${(n / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _deliver(_Action action, BuildContext button) async {
    if (_busy || !widget.isCurrent()) return;
    final s = S.maybeOf(context) ?? S();
    FocusScope.of(context).unfocus();
    _name.text = _baseName(_name.text);
    final fileName = '${_name.text}.$_extension';
    setState(() {
      _busy = true;
      _feedback = null;
    });
    try {
      final destination = widget.destination;
      switch (action) {
        case _Action.save:
          final outcome = await destination.save(
            bytes: widget.bytes,
            fileName: fileName,
            mimeType: widget.format.mimeType,
            isCurrent: widget.isCurrent,
          );
          _feedback = exportOutcomeMessage(s, outcome,
              success: kIsWeb
                  ? s.Chat_history_export_download
                  : s.Chat_history_export_saved);
        case _Action.share:
          final outcome = await destination.share(button,
              bytes: widget.bytes,
              fileName: fileName,
              mimeType: widget.format.mimeType);
          _feedback = exportOutcomeMessage(s, outcome);
        case _Action.copy:
          await destination.copy(utf8.decode(widget.bytes));
          _feedback = s.Chat_copied;
      }
      _error = false;
    } catch (_) {
      _error = true;
      _feedback = switch (action) {
        _Action.save => s.Chat_history_export_save_error,
        _Action.share => s.Chat_history_export_share_error,
        _Action.copy => s.Chat_history_export_copy_error,
      };
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.maybeOf(context) ?? S();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final pdf = widget.format == ChatExportFormat.pdf;
    final backup = widget.format == ChatExportFormat.json;
    return HistoryExportFrame(
      title: s.Chat_history_export_ready,
      onBack: _busy ? null : widget.onBack,
      children: [
        if (widget.missing > 0)
          HistoryExportNote(s.Chat_history_export_incomplete(widget.missing),
              error: true),
        Row(children: [
          Container(
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(AppRadii.md),
            ),
            padding: const EdgeInsets.all(12),
            child: Icon(
                backup
                    ? Icons.data_object_rounded
                    : pdf
                        ? Icons.picture_as_pdf_outlined
                        : Icons.description_outlined,
                color: colors.onPrimaryContainer),
          ),
          const SizedBox(width: 12),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text('${_extension.toUpperCase()}  ·  $_size',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
                Text(widget.summary,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: colors.onSurfaceVariant)),
              ])),
        ]),
        const SizedBox(height: 18),
        TextField(
          key: const Key('chat-history-export-name'),
          controller: _name,
          enabled: !_busy,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
              labelText: s.Chat_history_export_name,
              suffixText: '.$_extension'),
          onEditingComplete: () {
            _name.text = _baseName(_name.text);
            FocusScope.of(context).unfocus();
          },
        ),
        const SizedBox(height: 12),
        if (!pdf) _Preview(widget.bytes, s),
        if (backup)
          HistoryExportNote(s.Chat_history_backup_info,
              icon: Icons.shield_outlined),
        if (_feedback case final message?)
          HistoryExportNote(message, error: _error),
        if (_busy)
          const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: LinearProgressIndicator()),
        FilledButton.icon(
          key: const Key('chat-history-export-save'),
          onPressed: _busy ? null : () => _deliver(_Action.save, context),
          icon: const Icon(Icons.save_alt_rounded, size: 20),
          label: Text(s.Chat_history_export_save),
        ),
        const SizedBox(height: 6),
        Builder(
            builder: (button) => OutlinedButton.icon(
                  key: const Key('chat-history-export-share'),
                  onPressed:
                      _busy ? null : () => _deliver(_Action.share, button),
                  icon: const Icon(Icons.ios_share_rounded, size: 19),
                  label: Text(s.Chat_history_export_share),
                )),
        if (!pdf)
          TextButton.icon(
            key: const Key('chat-history-export-copy'),
            onPressed: _busy ? null : () => _deliver(_Action.copy, context),
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: Text(s.Chat_history_export_copy),
          ),
      ],
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview(this.bytes, this.s);
  final Uint8List bytes;
  final S s;

  @override
  Widget build(BuildContext context) {
    // Bound decoding and text layout regardless of the number of chats.
    const limit = 2400;
    final truncated = bytes.length > limit;
    final text = truncated
        ? utf8
            .decode(Uint8List.sublistView(bytes, 0, limit),
                allowMalformed: true)
            .replaceFirst(RegExp(r'�$'), '')
        : utf8.decode(bytes);
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadii.md),
      ),
      child: ExpansionTile(
        key: const Key('chat-history-export-preview'),
        tilePadding: const EdgeInsets.symmetric(horizontal: 14),
        dense: true,
        title: Text(
            truncated
                ? s.Chat_history_export_preview_start
                : s.Chat_history_export_preview,
            style: theme.textTheme.labelLarge),
        shape: const Border(),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        children: [
          ConstrainedBox(
            constraints:
                const BoxConstraints(maxHeight: 180, minWidth: double.infinity),
            child: SingleChildScrollView(
              primary: false,
              child: SelectableText(truncated ? '$text…' : text.trimRight(),
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.5)),
            ),
          ),
        ],
      ),
    );
  }
}
