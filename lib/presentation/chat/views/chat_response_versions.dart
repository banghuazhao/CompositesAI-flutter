import 'package:domain/chat/entities/chat_quota.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../model/chat_citation.dart';
import '../viewModels/chat_view_model.dart';
import 'chat_message_timestamp.dart';
import 'chat_message_viewport.dart';
import 'chat_quota_notice.dart';
import 'chat_reading_style.dart';

/// Choose a sibling answer. The caller owns switching and persisting the branch.
Future<Message?> showChatResponseVersions(
  BuildContext context, {
  required ChatViewModel model,
  required Message displayed,
  required List<Message> versions,
}) async {
  if (!context.mounted || model.isDisposed || versions.length < 2) return null;
  final owner = ModalRoute.of(context);
  if (owner == null || !owner.isCurrent) return null;
  final selected = versions.indexWhere((item) => identical(item, displayed));
  final index = model.messages.indexWhere((item) => identical(item, displayed));
  if (selected < 0 || index < 0) return null;

  final session = model.chatSessionKey;
  final chat = model.selectedChat?.id;
  final revision = model.chatSelectionRevision;
  final snapshots = versions.map(_Version.new).toList(growable: false);
  final navigator = Navigator.of(context, rootNavigator: true);
  late final ModalBottomSheetRoute<Message> route;
  var watching = true;
  var invalidated = false;

  bool available() {
    if (invalidated ||
        !context.mounted ||
        !owner.isActive ||
        model.isDisposed ||
        !model.isLoggedIn ||
        model.isSendingMessage ||
        model.isLoadingMessages ||
        model.isChangingBranch ||
        !model.canSelectResponseVariant ||
        model.chatSessionKey != session ||
        chat == null ||
        model.selectedChat?.id != chat ||
        model.chatSelectionRevision != revision ||
        model.messages.length <= index ||
        !identical(model.messages[index], displayed)) {
      return false;
    }
    final live = model.responseVariants(displayed);
    if (live.length != snapshots.length) return false;
    for (var i = 0; i < live.length; i++) {
      if (!snapshots[i].matches(live[i])) return false;
    }
    return true;
  }

  if (!available()) return null;

  void check() {
    if (!watching || invalidated || available()) return;
    invalidated = true;
    // The caller can disappear during build or while another route is above us.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (navigator.mounted && route.isActive) navigator.removeRoute(route);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void watchOwner() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!watching || invalidated) return;
      if (!context.mounted || !owner.isActive) {
        check();
      } else {
        watchOwner();
      }
    });
  }

  void choose(Message? value) {
    if (!watching || !route.isCurrent) return;
    check();
    if (!invalidated) navigator.pop(identical(value, displayed) ? null : value);
  }

  route = ModalBottomSheetRoute<Message>(
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    capturedThemes:
        InheritedTheme.capture(from: context, to: navigator.context),
    builder: (_) => !available()
        ? const SizedBox.shrink()
        : _VersionSheet(
            versions: snapshots,
            selected: selected,
            choose: choose,
          ),
  );
  model.addListener(check);
  model.responseUpdates.addListener(check);
  model.disposalListenable.addListener(check);
  watchOwner();
  try {
    final result = await navigator.push(route);
    return result != null &&
            available() &&
            snapshots.any((entry) => identical(entry.message, result))
        ? result
        : null;
  } finally {
    watching = false;
    model.removeListener(check);
    model.responseUpdates.removeListener(check);
    model.disposalListenable.removeListener(check);
  }
}

class _Version {
  _Version(this.message)
      : content = message.content,
        timestamp = message.timestamp,
        quota = message.quotaError,
        parent = message.parentId,
        status = _status(message);

  final Message message;
  final String content;
  final int timestamp;
  final ChatQuotaException? quota;
  final String? parent;
  final String? status;

  static String? _status(Message message) => message.statusHistory.reversed
      .where((item) => !item.hidden)
      .map((item) => item.action)
      .where((action) =>
          action == 'response_stopped' || action == 'response_interrupted')
      .firstOrNull;

  bool matches(Message current) =>
      identical(message, current) &&
      current.role == 'assistant' &&
      current.content == content &&
      current.quotaError == quota &&
      current.parentId == parent &&
      current.timestamp == timestamp &&
      _status(current) == status;

  // Avoid rendering Markdown widgets or interactive links inside a choice.
  late final String excerpt = _excerpt(content);
  static String _excerpt(String input) {
    final text = ChatCitationParser.normalizeMarkdown(input)
        .replaceAllMapped(
            RegExp(r'^[ \t]*\|([^\n]*)\|[ \t]*$', multiLine: true), (match) {
          final cells = match[1]!.split('|').map((cell) => cell.trim());
          if (cells.every((cell) => RegExp(r'^:?-+:?$').hasMatch(cell))) {
            return '';
          }
          return cells.where((cell) => cell.isNotEmpty).join(' · ');
        })
        .replaceAll(RegExp(r'^[ \t]*(?:`{3,}|~{3,}).*$', multiLine: true), ' ')
        .replaceAll(
            RegExp(r'^[ \t]*(?:#{1,6}|>|[-+*])\s+', multiLine: true), '')
        .replaceAllMapped(RegExp(r'!?\[([^\]\n]+)\]\([^)]+\)'), (m) => m[1]!)
        .replaceAll(RegExp(r'\*\*|__|`'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (text.isEmpty) return '…';
    if (text.length <= 240) return text;
    return '${CharacterRange.at(text, 0, 240).current}…';
  }
}

class _VersionSheet extends StatefulWidget {
  const _VersionSheet({
    required this.versions,
    required this.selected,
    required this.choose,
  });

  final List<_Version> versions;
  final int selected;
  final ValueChanged<Message?> choose;

  @override
  State<_VersionSheet> createState() => _VersionSheetState();
}

class _VersionSheetState extends State<_VersionSheet> {
  final _scroll = ScrollController(keepScrollOffset: false);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.maybeOf(context);
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .78,
          maxWidth: 640,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 8, 12),
              child: Row(children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      strings?.Chat_response_versions ?? 'Response versions',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ),
                CloseButton(onPressed: () => widget.choose(null)),
              ]),
            ),
            Flexible(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: widget.versions.length *
                      (56 + MediaQuery.textScalerOf(context).scale(96)),
                ),
                child: ChatMessageViewport(
                  controller: _scroll,
                  index: widget.selected,
                  itemCount: widget.versions.length,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                  itemBuilder: _row,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, int index) {
    final entry = widget.versions[index];
    final selected = index == widget.selected;
    final strings = S.maybeOf(context);
    final colors = Theme.of(context).colorScheme;
    final total = widget.versions.length;
    final label = strings?.Chat_response_variant(index + 1, total) ??
        '${index + 1} of $total';
    final stopped = entry.quota == null && entry.status == 'response_stopped';
    final status = entry.quota != null
        ? chatQuotaTitle(context, entry.quota!)
        : stopped
            ? strings?.Chat_response_stopped ?? 'Response stopped'
            : strings?.Chat_response_interrupted ?? 'Response interrupted';
    final radius = BorderRadius.circular(16);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected
            ? colors.primaryContainer.withValues(alpha: .48)
            : colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: selected ? BorderSide(color: colors.primary) : BorderSide.none,
        ),
        child: InkWell(
          key: ValueKey('chat-response-version-${entry.message.id}'),
          borderRadius: radius,
          onTap: () => widget.choose(entry.message),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(label,
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: selected
                                      ? colors.primary
                                      : colors.onSurface,
                                )),
                        IgnorePointer(
                            child: ChatMessageTimestamp(
                                timestamp: entry.timestamp)),
                      ],
                    ),
                  ),
                  if (selected)
                    Icon(Icons.check_circle_rounded,
                        color: colors.primary, size: 21),
                ]),
                if (entry.status != null || entry.quota != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      children: [
                        Icon(
                            stopped
                                ? Icons.stop_circle_outlined
                                : Icons.error_outline_rounded,
                            size: 16,
                            color: stopped
                                ? colors.onSurfaceVariant
                                : colors.error),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            status,
                            style: ChatReadingStyle.metadata(context,
                                color: stopped
                                    ? colors.onSurfaceVariant
                                    : colors.error),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 6),
                Text(entry.excerpt,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: ChatReadingStyle.body(context)
                        .copyWith(fontSize: 15, height: 1.4)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
