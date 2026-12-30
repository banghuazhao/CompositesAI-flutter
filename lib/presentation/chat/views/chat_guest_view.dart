import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/util/app_theme.dart';

import '../../tools/page/tool_catalog.dart';
import '../../tools/widget/tool_list.dart';
import 'chat_hero.dart';

class ChatGuestView extends StatelessWidget {
  const ChatGuestView({
    super.key,
    required this.onSignIn,
    required this.onOpenCalculators,
  });

  final VoidCallback onSignIn;
  final VoidCallback onOpenCalculators;

  @override
  Widget build(BuildContext context) {
    final strings = S.maybeOf(context) ?? S();
    return SafeArea(
      top: false,
      child: LayoutBuilder(builder: (context, constraints) {
        final wide = constraints.maxWidth >= 820 &&
            MediaQuery.textScalerOf(context).scale(16) <= 22;
        final intro = ChatHero(
          title: strings.Chat_engineering_copilot,
          description: strings.Chat_welcome_description,
          expanded: true,
          illustrationHeight:
              wide ? 186 : (constraints.maxHeight * .2).clamp(86.0, 164.0),
          action: Tooltip(
            message: strings.Chat_sign_in,
            excludeFromSemantics: true,
            child: FilledButton.icon(
              onPressed: onSignIn,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF322B90),
              ),
              icon: const Icon(Icons.login_rounded, size: 20),
              label: Text(strings.Chat_sign_in_to_chat,
                  textAlign: TextAlign.center),
            ),
          ),
        );
        final calculators =
            _QuickCalculators(strings: strings, onOpen: onOpenCalculators);

        return Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(wide ? AppSpacing.xl : AppSpacing.md),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 984 : 520),
              child: wide
                  ? Row(
                      children: [
                        Expanded(child: intro),
                        const SizedBox(width: AppSpacing.xl),
                        Expanded(child: calculators),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        intro,
                        const SizedBox(height: AppSpacing.lg),
                        calculators,
                      ],
                    ),
            ),
          ),
        );
      }),
    );
  }
}

class _QuickCalculators extends StatelessWidget {
  const _QuickCalculators({required this.strings, required this.onOpen});

  final S strings;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(strings.Chat_quick_calculators,
              style: theme.textTheme.titleLarge?.copyWith(fontSize: 20)),
        ),
        const SizedBox(height: 2),
        Text(strings.Chat_guest_calculators,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 13,
              color: theme.colorScheme.onSurfaceVariant,
            )),
      ],
    );
    final browse = Tooltip(
      message: strings.Chat_composite_calculators,
      excludeFromSemantics: true,
      child: TextButton.icon(
        onPressed: onOpen,
        iconAlignment: IconAlignment.end,
        style: TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 4)),
        icon: const Icon(Icons.arrow_forward_rounded, size: 18),
        label: Text(strings.Chat_open_calculators),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.xs,
          children: [heading, browse],
        ),
        const SizedBox(height: AppSpacing.sm),
        ToolList(
          tools:
              calculatorTools(strings).where((tool) => tool.shortcut).toList(),
          showInfo: false,
        ),
      ],
    );
  }
}
