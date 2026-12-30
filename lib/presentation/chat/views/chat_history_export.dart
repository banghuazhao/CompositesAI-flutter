import 'package:domain/chat/entities/chat.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/util/app_theme.dart';
import 'package:swiftcomp/util/export/chat_export_destination.dart';

import '../model/chat_export_bundle.dart';
import '../viewModels/chat_view_model.dart';
import 'chat_history_export_frame.dart';
import 'chat_history_file.dart';
import 'chat_history_sheet.dart';

/// A fixed selection, or a fresh, unfiltered account backup. No chat is opened
/// and nothing is sent to the OS until the user reviews the prepared file.
Future<void> showChatExport(
  BuildContext context,
  ChatViewModel model,
  List<Chat> chats, {
  bool backupAll = false,
  ChatExportFormat? initialFormat,
  ChatExportDestination destination = const ChatExportDestination(),
}) async {
  final targets = {for (final chat in chats) chat.id: chat}.values.toList();
  if (!backupAll && targets.isEmpty) return;
  await showHistorySheet<bool>(
    context: context,
    model: model,
    showDragHandle: true,
    trackSelection: true,
    builder: (_) =>
        _ExportPanel(model, targets, backupAll, initialFormat, destination),
  );
}

class _ExportPanel extends StatefulWidget {
  const _ExportPanel(
      this.model, this.chats, this.all, this.initialFormat, this.destination);
  final ChatViewModel model;
  final List<Chat> chats;
  final bool all;
  final ChatExportFormat? initialFormat;
  final ChatExportDestination destination;

  @override
  State<_ExportPanel> createState() => _ExportPanelState();
}

enum _Stage { options, loading, missing, ready }

class _ExportPanelState extends State<_ExportPanel> {
  late final _session = widget.model.chatSessionKey;
  late final _selection = widget.model.chatSelectionRevision;
  late ChatExportFormat _format = widget.all
      ? ChatExportFormat.json
      : widget.initialFormat ?? ChatExportFormat.markdown;
  bool get _backup => _format == ChatExportFormat.json;
  bool _archived = false;
  _Stage _stage = _Stage.options;
  String? _problem;
  String _progress = '';
  double? _fraction;
  List<Chat> _targets = const [];
  final _loaded = <String, ChatExportEntry>{};
  final _failed = <Chat>[];
  Uint8List? _bytes;
  late int _chatCount;
  late String _fileName;
  late int _messageCount;

  @override
  void initState() {
    super.initState();
    if (widget.initialFormat != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_current) _prepare();
      });
    }
  }

  bool get _current =>
      mounted &&
      !widget.model.isDisposed &&
      _session == widget.model.chatSessionKey &&
      _selection == widget.model.chatSelectionRevision &&
      ModalRoute.isCurrentOf(context) == true;

  int _count(ChatExportEntry entry) =>
      _backup ? entry.backupCount : entry.activeCount;

  void _options([String? problem]) {
    setState(() {
      _stage = _Stage.options;
      _bytes = null;
      _problem = problem;
      _loaded.clear();
      _failed.clear();
      _targets = const [];
    });
  }

  Future<void> _prepare({bool partial = false}) async {
    if (_stage == _Stage.loading || !_current) return;
    final s = S.maybeOf(context) ?? S();
    final locale = Localizations.localeOf(context).toString();
    final fresh = _stage == _Stage.options;
    setState(() {
      _stage = _Stage.loading;
      _problem = null;
      _fraction = null;
      _progress = s.Chat_history_export_searching(0);
    });
    try {
      if (fresh) {
        final chats = widget.all
            ? await widget.model.discoverBackupChats(
                includeArchived: _archived,
                isCurrent: () => _current,
                onProgress: (count) {
                  if (_current) {
                    setState(() =>
                        _progress = s.Chat_history_export_searching(count));
                  }
                })
            : widget.chats;
        if (!_current) return;
        if (chats == null || chats.isEmpty) {
          _options(chats == null
              ? s.Chat_history_export_lookup_error
              : s.Chat_history_export_empty);
          return;
        }
        _targets = chats;
      }
      if (!partial) {
        _failed.clear();
        final total = _targets.length;
        for (final chat in _targets) {
          if (_loaded.containsKey(chat.id)) continue;
          final done = _loaded.length + _failed.length;
          setState(() {
            _progress = s.Chat_history_export_loading(done, total);
            _fraction = done / total;
          });
          final entry = await widget.model.loadChatExport(chat);
          if (!_current) return;
          if (entry == null || _count(entry) == 0) {
            _failed.add(chat);
          } else {
            _loaded[chat.id] = entry;
          }
        }
        if (_failed.isNotEmpty) {
          setState(() => _stage = _Stage.missing);
          return;
        }
      }

      setState(() {
        _progress = s.Chat_history_export_building;
        _fraction = null;
      });
      // Preserve selection order even if only a subset needed retrying.
      final entries = [
        for (final chat in _targets)
          if (_loaded[chat.id] case final entry?) entry
      ];
      final bundle = ChatExportBundle(
        entries,
        language: locale,
        scope: !widget.all
            ? ChatBackupScope.selection
            : _archived
                ? ChatBackupScope.historyWithArchive
                : ChatBackupScope.activeHistory,
        skippedChats: _failed.length,
      );
      final bytes = await bundle.build(_format);
      if (!_current) return;
      final stamp = DateFormat('yyyyMMdd-HHmm', 'en').format(bundle.exportedAt);
      final name = !widget.all && _targets.length == 1
          ? entries.single.chat.title
          : '${_backup ? "Backup" : "Chats"}-$stamp';
      setState(() {
        _bytes = bytes;
        _fileName = partial ? '$name-partial' : name;
        _messageCount = entries.fold(0, (sum, e) => sum + _count(e));
        _chatCount = entries.length;
        _loaded.clear();
        _targets = const [];
        _stage = _Stage.ready;
      });
    } on ChatExportFontUnavailable {
      if (_current) _options(s.Chat_history_export_font_error);
    } catch (_) {
      if (_current) _options(s.Chat_export_failed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.maybeOf(context) ?? S();
    final theme = Theme.of(context);
    final title = widget.all
        ? s.Chat_history_backup
        : widget.chats.length == 1
            ? s.Chat_export_conversation
            : s.Chat_history_export_selection;
    final subtitle = widget.all
        ? s.Chat_history_backup_scope
        : widget.chats.length > 1
            ? s.Chat_history_export_scope(widget.chats.length)
            : widget.chats.single.title.trim().isEmpty
                ? s.Chat_untitled_chat
                : widget.chats.single.title;
    if (_stage == _Stage.ready) {
      return ChatHistoryFile(
        format: _format,
        name: _fileName,
        bytes: _bytes!,
        summary: s.Chat_history_export_summary(_chatCount, _messageCount),
        missing: _failed.length,
        destination: widget.destination,
        isCurrent: () => _current,
        onBack: _options,
      );
    }
    return HistoryExportFrame(
      key: ValueKey(_stage),
      title: title,
      subtitle: _stage == _Stage.options ? subtitle : null,
      children: switch (_stage) {
        _Stage.loading => [
            Semantics(liveRegion: true, child: Text(_progress)),
            const SizedBox(height: 12),
            LinearProgressIndicator(
                value: _fraction, borderRadius: BorderRadius.circular(8)),
            const SizedBox(height: 16),
            OutlinedButton(
              key: const Key('chat-history-export-stop'),
              onPressed: () => Navigator.pop(context),
              child: Text(s.Chat_cancel),
            ),
          ],
        _Stage.missing => [
            HistoryExportNote(s.Chat_history_export_incomplete(_failed.length),
                error: true),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 150),
              child: ListView.builder(
                primary: false,
                shrinkWrap: true,
                itemCount: _failed.length,
                itemBuilder: (_, i) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                      _failed[i].title.trim().isEmpty
                          ? s.Chat_untitled_chat
                          : _failed[i].title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const Key('chat-history-export-retry'),
              onPressed: _prepare,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(s.Chat_history_retry),
            ),
            if (_loaded.isNotEmpty)
              TextButton(
                key: const Key('chat-history-export-partial'),
                onPressed: () => _prepare(partial: true),
                child: Text(s.Chat_history_export_partial(_loaded.length)),
              ),
            TextButton(
                onPressed: _options, child: Text(s.Chat_history_export_change)),
          ],
        _Stage.options => [
            if (widget.all) ...[
              SwitchListTile.adaptive(
                key: const Key('chat-history-backup-archived'),
                contentPadding: EdgeInsets.zero,
                title: Text(s.Chat_history_backup_archived,
                    style: theme.textTheme.titleMedium),
                secondary: const Icon(Icons.archive_outlined),
                value: _archived,
                onChanged: (value) => setState(() {
                  _archived = value;
                  _problem = null;
                }),
              ),
              const SizedBox(height: 10),
            ] else ...[
              _FormatOptions(
                  format: _format,
                  onChanged: (format) => setState(() {
                        _format = format;
                        _problem = null;
                      })),
              const SizedBox(height: 16),
            ],
            HistoryExportNote(
              '${_backup ? s.Chat_history_backup_info : s.Chat_history_export_info} ${s.Chat_history_export_exclusions}',
              icon:
                  _backup ? Icons.shield_outlined : Icons.lock_outline_rounded,
            ),
            if (_problem case final problem?)
              HistoryExportNote(problem, error: true),
            FilledButton.icon(
              key: const Key('chat-history-export-prepare'),
              onPressed: _prepare,
              icon: Icon(
                  _backup
                      ? Icons.inventory_2_outlined
                      : Icons.file_download_outlined,
                  size: 20),
              label: Text(_backup
                  ? s.Chat_history_backup_create
                  : s.Chat_history_export_create),
            ),
          ],
        _Stage.ready => const [],
      },
    );
  }
}

class _FormatOptions extends StatelessWidget {
  const _FormatOptions({required this.format, required this.onChanged});
  final ChatExportFormat format;
  final ValueChanged<ChatExportFormat> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = S.maybeOf(context) ?? S();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final options = {
      ChatExportFormat.markdown: ('Markdown', Icons.article_outlined),
      ChatExportFormat.text: (s.Chat_history_export_text, Icons.notes_rounded),
      ChatExportFormat.pdf: ('PDF', Icons.picture_as_pdf_outlined),
      ChatExportFormat.json: (
        s.Chat_history_export_json,
        Icons.data_object_rounded
      ),
    };
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final two = width >= 10 + 22 * MediaQuery.textScalerOf(context).scale(14);
      return Wrap(spacing: 10, runSpacing: 10, children: [
        for (final MapEntry(key: type, value: (label, icon)) in options.entries)
          SizedBox(
            width: two ? (width - 10) / 2 : width,
            child: Semantics(
              button: true,
              selected: type == format,
              child: Material(
                color: type == format
                    ? colors.primaryContainer.withValues(alpha: .55)
                    : colors.surface,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadii.md),
                    side: BorderSide(
                        color: type == format
                            ? colors.primary
                            : colors.outlineVariant,
                        width: type == format ? 1.5 : 1)),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: ValueKey('chat-history-format-${type.name}'),
                  onTap: () => onChanged(type),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 15),
                    child: Row(children: [
                      Icon(icon,
                          size: 20,
                          color: type == format
                              ? colors.primary
                              : colors.onSurfaceVariant),
                      const SizedBox(width: 8),
                      Expanded(
                          child: Text(label,
                              style: theme.textTheme.labelLarge?.copyWith(
                                  fontWeight: type == format
                                      ? FontWeight.w700
                                      : FontWeight.w500))),
                      if (type == format)
                        Icon(Icons.check_circle_rounded,
                            size: 18, color: colors.primary),
                    ]),
                  ),
                ),
              ),
            ),
          ),
      ]);
    });
  }
}
