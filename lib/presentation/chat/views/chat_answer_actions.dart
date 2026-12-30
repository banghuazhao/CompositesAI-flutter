import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';

import 'chat_reading_style.dart';

/// Sends a follow-up for this answer without editing the user's draft.
class ChatAnswerActions extends StatefulWidget {
  const ChatAnswerActions({
    super.key,
    required this.messageId,
    this.compact = false,
    required this.isCurrent,
    required this.onAction,
  });

  final String messageId;
  final bool compact;
  final bool Function() isCurrent;
  final ValueChanged<String> onAction;

  @override
  State<ChatAnswerActions> createState() => _ChatAnswerActionsState();
}

class _ChatAnswerActionsState extends State<ChatAnswerActions> {
  // Show each language in its own script in every UI locale.
  static const _languages = [
    'English',
    '简体中文',
    '繁體中文（香港）',
    '日本語',
    '한국어',
    'Español',
    'Français',
    'Deutsch',
  ];

  static const _itemStyle = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(48, 48)),
  );

  final _controller = MenuController();
  DialogRoute<String>? _languageDialog;

  bool _canAct(ChatAnswerActions source) =>
      mounted &&
      source.messageId == widget.messageId &&
      source.isCurrent() &&
      ModalRoute.isCurrentOf(context) == true;

  @override
  void didUpdateWidget(ChatAnswerActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.messageId != widget.messageId || !widget.isCurrent()) {
      _dismissLanguageDialog();
      _closeMenu();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ModalRoute.isCurrentOf(context) != true) _closeMenu();
  }

  void _closeMenu() {
    if (!_controller.isOpen) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _controller.isOpen) _controller.close();
    });
  }

  void _dismissLanguageDialog() {
    final route = _languageDialog;
    if (route == null) return;
    _languageDialog = null;
    // Remove only this dialog, including if another route now covers it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (route.isActive) route.navigator?.removeRoute(route);
    });
  }

  @override
  void dispose() {
    _dismissLanguageDialog();
    super.dispose();
  }

  Future<void> _otherLanguage(ChatAnswerActions source, S strings) async {
    if (_languageDialog != null) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    var language = '';
    late final DialogRoute<String> route;
    void finish(String? result) {
      if (route.isCurrent && _languageDialog == route) navigator.pop(result);
    }

    route = DialogRoute<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.all(16),
          title: Text(strings.Chat_ask_ai_translate),
          content: TextField(
            autofocus: true,
            textInputAction: TextInputAction.send,
            decoration:
                InputDecoration(labelText: strings.Chat_ask_ai_language),
            onChanged: (value) => update(() => language = value.trim()),
            onSubmitted: (value) {
              if (value.trim().isNotEmpty) finish(value.trim());
            },
          ),
          actions: [
            TextButton(
              onPressed: () => finish(null),
              child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
            ),
            FilledButton(
              onPressed: language.isEmpty ? null : () => finish(language),
              child: Text(strings.Chat_ask_ai_send),
            ),
          ],
        ),
      ),
    );
    _languageDialog = route;
    final target = await navigator.push(route);
    if (_languageDialog != route) return;
    _languageDialog = null;
    if (target != null && _canAct(source)) {
      source.onAction(strings.Chat_ask_ai_prompt_translate(target));
    }
  }

  @override
  Widget build(BuildContext context) {
    final source = widget;
    final strings = S.maybeOf(context) ?? S();
    final width = (MediaQuery.sizeOf(context).width - 40).clamp(48.0, 360.0);
    final menuStyle = MenuStyle(
      maximumSize: WidgetStatePropertyAll(Size(width, double.infinity)),
    );
    Key key(String action) =>
        ValueKey('chat-ask-ai-$action-${source.messageId}');

    Widget item(String id, String label, VoidCallback activate,
        [IconData? icon]) {
      // Capture the overlay entry, so a dismissed menu's retained callback
      // cannot submit a request after another menu opens for this answer.
      return Builder(
          builder: (entry) => MenuItemButton(
                key: key(id),
                style: _itemStyle,
                closeOnActivate: false,
                leadingIcon: icon == null
                    ? null
                    : Icon(icon, size: ChatReadingStyle.iconSize),
                onPressed: () {
                  if (!entry.mounted || !_controller.isOpen) return;
                  _controller.close();
                  if (_canAct(source)) activate();
                },
                child: Text(label),
              ));
    }

    return MenuAnchor(
      controller: _controller,
      consumeOutsideTap: true,
      crossAxisUnconstrained: false,
      style: menuStyle,
      menuChildren: [
        item(
            'simplify',
            strings.Chat_ask_ai_simplify,
            () => source.onAction(strings.Chat_ask_ai_prompt_simplify),
            Icons.short_text_rounded),
        item(
            'elaborate',
            strings.Chat_ask_ai_elaborate,
            () => source.onAction(strings.Chat_ask_ai_prompt_elaborate),
            Icons.notes_rounded),
        item(
            'summarize',
            strings.Chat_ask_ai_summarize,
            () => source.onAction(strings.Chat_ask_ai_prompt_summarize),
            Icons.format_list_bulleted_rounded),
        item(
            'examples',
            strings.Chat_ask_ai_examples,
            () => source.onAction(strings.Chat_ask_ai_prompt_examples),
            Icons.lightbulb_outline_rounded),
        SubmenuButton(
          key: key('translate'),
          style: _itemStyle,
          menuStyle: menuStyle,
          leadingIcon: const Icon(Icons.translate_rounded,
              size: ChatReadingStyle.iconSize),
          menuChildren: [
            for (final language in _languages)
              item(
                  language,
                  language,
                  () => source.onAction(
                      strings.Chat_ask_ai_prompt_translate(language))),
            item('other', strings.Chat_ask_ai_more_languages,
                () => _otherLanguage(source, strings)),
          ],
          child: Text(strings.Chat_ask_ai_translate),
        ),
      ],
      builder: (context, controller, _) => Tooltip(
        message: strings.Chat_ask_ai_hint,
        child: TextButton.icon(
          key: ValueKey('chat-ask-ai-${source.messageId}'),
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 5),
          ),
          onPressed: source.isCurrent()
              ? () {
                  if (!_canAct(source)) return;
                  controller.isOpen ? controller.close() : controller.open();
                }
              : null,
          icon: source.compact
              ? null
              : const Icon(Icons.auto_awesome_outlined,
                  size: ChatReadingStyle.iconSize),
          label: source.compact
              ? Icon(Icons.auto_awesome_outlined,
                  semanticLabel: strings.Chat_ask_ai,
                  size: ChatReadingStyle.iconSize)
              : Text(strings.Chat_ask_ai),
        ),
      ),
    );
  }
}
