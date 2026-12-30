import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/util/app_theme.dart';

enum ChatHistoryTab { all, favorites, drafts, archived }

/// Keeps search and navigation available while browsing a long history.
class ChatHistoryToolbar extends StatelessWidget {
  const ChatHistoryToolbar({
    super.key,
    required this.controller,
    required this.onChanged,
    required this.onSearch,
    required this.onClear,
    required this.onNewChat,
    required this.onSwitch,
    required this.onManage,
    required this.onBackup,
    required this.activeTab,
    required this.onTab,
    required this.folder,
    this.filters,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSearch;
  final VoidCallback onClear;
  final VoidCallback onNewChat;
  final VoidCallback onSwitch;
  final VoidCallback? onManage;
  final VoidCallback onBackup;
  final ChatHistoryTab activeTab;
  final ValueChanged<ChatHistoryTab> onTab;
  final String? folder;
  final Widget? filters;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final strings = S.maybeOf(context) ?? S();
    final scale = MediaQuery.textScalerOf(context).scale(14);
    return Material(
      color: colors.surface,
      child: LayoutBuilder(builder: (context, constraints) {
        final small = constraints.maxWidth < 234 + 7 * scale;
        final compactNew = constraints.maxWidth < 236 + scale * 12;
        final tools = [
          IconButton(
            key: const Key('chat-history-switch'),
            tooltip: strings.Chat_history_switch,
            onPressed: onSwitch,
            icon: const Icon(Icons.swap_horiz_rounded),
          ),
          IconButton(
            key: const Key('chat-history-backup'),
            tooltip: strings.Chat_history_backup,
            onPressed: onBackup,
            icon: const Icon(Icons.download_outlined),
          ),
          IconButton(
            key: const Key('chat-history-manage'),
            tooltip: strings.Chat_history_select,
            onPressed: onManage,
            icon: const Icon(Icons.checklist_rounded),
          ),
        ];
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(4, 6, 16, 6),
              child: Row(
                children: [
                  IconButton(
                    key: const Key('chat-history-close'),
                    tooltip:
                        MaterialLocalizations.of(context).closeButtonTooltip,
                    onPressed: () => Scaffold.maybeOf(context)?.closeDrawer(),
                    icon: const Icon(Icons.menu_open_rounded),
                    constraints:
                        const BoxConstraints(minWidth: 48, minHeight: 48),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        strings.Chat_chats,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: (small
                                ? theme.textTheme.titleMedium
                                : theme.textTheme.titleLarge)
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  ...tools.skip(small ? 1 : 0),
                  const SizedBox(width: 6),
                  Tooltip(
                    message: strings.Chat_new_chat,
                    child: FilledButton(
                      key: const Key('chat-history-new'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 40),
                        padding: EdgeInsets.symmetric(
                            horizontal: compactNew ? 0 : 12),
                        tapTargetSize: MaterialTapTargetSize.padded,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(AppRadii.md)),
                      ),
                      onPressed: onNewChat,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.add_rounded, size: 21),
                          if (!compactNew) ...[
                            const SizedBox(width: 5),
                            Text(strings.Chat_new_chat),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                key: const Key('chat-history-search'),
                controller: controller,
                textInputAction: TextInputAction.search,
                onChanged: onChanged,
                onSubmitted: onSearch,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: folder != null
                      ? strings.Chat_history_search_titles
                      : activeTab == ChatHistoryTab.archived
                          ? strings.Chat_history_archive_search
                          : strings.Chat_search_chats,
                  hintMaxLines: 1,
                  filled: true,
                  fillColor: colors.surfaceContainer,
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadii.md),
                      borderSide: BorderSide.none),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadii.md),
                      borderSide:
                          BorderSide(color: colors.primary, width: 1.5)),
                  prefixIcon: const Icon(Icons.search_rounded, size: 22),
                  suffixIcon: ValueListenableBuilder<TextEditingValue>(
                    valueListenable: controller,
                    builder: (context, value, _) => value.text.isEmpty
                        ? const SizedBox.shrink()
                        : IconButton(
                            tooltip: strings.Chat_clear_search,
                            icon: const Icon(Icons.close_rounded, size: 20),
                            onPressed: onClear,
                          ),
                  ),
                ),
              ),
            ),
            if (folder != null)
              Row(
                children: [
                  IconButton(
                    key: const Key('chat-history-folder-back'),
                    tooltip:
                        MaterialLocalizations.of(context).backButtonTooltip,
                    onPressed: () => onTab(ChatHistoryTab.all),
                    icon: const Icon(Icons.arrow_back_rounded, size: 20),
                  ),
                  Expanded(
                    child: Text(folder!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall),
                  ),
                  if (small) tools.first,
                  const SizedBox(width: 16),
                ],
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    for (final tab in ChatHistoryTab.values)
                      Expanded(child: _tab(context, tab, small, strings)),
                    if (small) ...[
                      Container(
                          width: 1,
                          height: 22,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          color: colors.outlineVariant),
                      tools.first,
                    ],
                  ],
                ),
              ),
            Divider(height: 1, color: colors.outlineVariant),
            if (filters != null) filters!,
          ],
        );
      }),
    );
  }

  Widget _tab(
      BuildContext context, ChatHistoryTab tab, bool compact, S strings) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selected = activeTab == tab;
    final color = selected ? colors.primary : colors.onSurfaceVariant;
    final (label, icon) = switch (tab) {
      ChatHistoryTab.all => (strings.Chat_search_all, Icons.history_rounded),
      ChatHistoryTab.favorites => (
          strings.Chat_history_favorites,
          Icons.star_border_rounded
        ),
      ChatHistoryTab.drafts => (
          strings.Chat_history_drafts,
          Icons.edit_note_rounded
        ),
      ChatHistoryTab.archived => (
          strings.Chat_archived,
          Icons.archive_outlined
        ),
    };
    final button = Semantics(
      selected: selected,
      child: InkWell(
        key: ValueKey('chat-history-${tab.name}'),
        onTap: () => onTab(tab),
        child: Container(
          alignment: Alignment.center,
          height: 48,
          decoration: BoxDecoration(
            border: Border(
                bottom: BorderSide(
              width: 2,
              color: selected ? color : Colors.transparent,
            )),
          ),
          child: compact
              ? Icon(icon, color: color)
              : Text(
                  label,
                  maxLines: 1,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: color,
                    letterSpacing: 0,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
        ),
      ),
    );
    return compact ? Tooltip(message: label, child: button) : button;
  }
}

class ChatHistoryFilters extends StatelessWidget {
  const ChatHistoryFilters({
    super.key,
    required this.pinned,
    required this.category,
    required this.onPinned,
    required this.onLabels,
    required this.onFolders,
  });

  final bool pinned;
  final String? category;
  final VoidCallback onPinned;
  final VoidCallback onLabels;
  final VoidCallback onFolders;

  @override
  Widget build(BuildContext context) {
    final s = S.maybeOf(context) ?? S();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final scale = MediaQuery.textScalerOf(context).scale(13);
    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < 24 * scale;
      Widget action(String key, IconData icon, String label, VoidCallback press,
          {bool selected = false, String? tooltip, int flex = 1}) {
        final color =
            selected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant;
        return Expanded(
            flex: flex,
            child: Semantics(
                selected: selected,
                button: true,
                child: Tooltip(
                    message: tooltip ?? label,
                    child: InkWell(
                        key: ValueKey('chat-history-$key'),
                        onTap: press,
                        borderRadius: BorderRadius.circular(AppRadii.md),
                        child: Container(
                          height: 36,
                          margin: const EdgeInsets.symmetric(
                              horizontal: 3, vertical: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          decoration: BoxDecoration(
                            color: selected
                                ? scheme.primaryContainer
                                : scheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(AppRadii.md),
                          ),
                          child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(icon,
                                    size: compact ? 20 : 16, color: color),
                                if (!compact ||
                                    (key == 'labels' && selected)) ...[
                                  const SizedBox(width: 5),
                                  Flexible(
                                      child: Text(label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.labelMedium
                                              ?.copyWith(
                                                  fontSize: 12,
                                                  letterSpacing: 0,
                                                  color: color,
                                                  fontWeight: selected
                                                      ? FontWeight.bold
                                                      : FontWeight.w600))),
                                ],
                              ]),
                        )))));
      }

      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9),
        child: Row(children: [
          action(
              'pinned-only',
              pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
              s.Chat_history_pinned_only,
              onPinned,
              selected: pinned),
          action(
              'labels',
              category == null
                  ? Icons.label_outline_rounded
                  : Icons.label_rounded,
              category ?? s.Chat_history_labels,
              onLabels,
              selected: category != null,
              flex: compact && category != null ? 2 : 1),
          action('folders', Icons.folder_open_rounded, s.Chat_history_folders,
              onFolders,
              tooltip: s.Chat_history_folder_directory),
        ]),
      );
    });
  }
}
