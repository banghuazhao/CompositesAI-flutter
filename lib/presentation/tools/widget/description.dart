import 'package:flutter/material.dart';
import 'package:swiftcomp/generated/l10n.dart';

class DescriptionItem extends StatelessWidget {
  const DescriptionItem({super.key, required this.content});

  final Widget content;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        leading: const Icon(Icons.menu_book_outlined, size: 20),
        title: Text(
          S.of(context).Description,
          style: theme.textTheme.titleMedium,
        ),
        tilePadding: const EdgeInsets.symmetric(horizontal: 14),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
        expandedAlignment: Alignment.centerLeft,
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        shape: const Border(),
        collapsedShape: const Border(),
        children: [content],
      ),
    );
  }
}
