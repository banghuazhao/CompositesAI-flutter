import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/util/app_theme.dart';

enum ChatHistoryTab { all, drafts, archived }

/// Keeps search and navigation available while browsing a long history.
class ChatHistoryToolbar extends StatelessWidget {
  const ChatHistoryToolbar({
    super.key,
    required this.controller,
    required this.onChanged,
    required this.onSearch,
    required this.onClear,
    required this.onNewChat,
    required this.activeTab,
    required this.onTab,
    required this.folder,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSearch;
  final VoidCallback onClear;
  final VoidCallback onNewChat;
  final ChatHistoryTab activeTab;
  final ValueChanged<ChatHistoryTab> onTab;
  final String? folder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final strings = S.maybeOf(context) ?? S();
    final scale = MediaQuery.textScalerOf(context).scale(14);
    return Material(
      color: colors.surface,
      child: LayoutBuilder(builder: (context, constraints) {
        final small = constraints.maxWidth < 20 * scale;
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
                        style: theme.textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Tooltip(
                    message: strings.Chat_new_chat,
                    child: FilledButton(
                      key: const Key('chat-history-new'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 40),
                        padding:
                            EdgeInsets.symmetric(horizontal: small ? 0 : 14),
                        tapTargetSize: MaterialTapTargetSize.padded,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(AppRadii.md)),
                      ),
                      onPressed: onNewChat,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.add_rounded, size: 21),
                          if (!small) ...[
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
                  hintText: strings.Chat_search_chats,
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
                  ],
                ),
              ),
            Divider(height: 1, color: colors.outlineVariant),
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
