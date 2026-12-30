import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show SelectedContent;
import 'package:gpt_markdown/custom_widgets/markdown_config.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:url_launcher/url_launcher.dart';

import '../model/chat_answer_document.dart';
import '../model/chat_citation.dart';
import 'chat_citation_widgets.dart';
import 'chat_code_block.dart';
import 'chat_markdown_math.dart';
import 'chat_markdown_table.dart';
import 'chat_reading_style.dart';

class AiMarkdownMessage extends StatelessWidget {
  const AiMarkdownMessage({
    super.key,
    required this.markdown,
    this.citations = const [],
    this.onCitationDraftApplied,
    this.onQuoteReply,
  })  : _document = null,
        _blockKeys = null;

  AiMarkdownMessage.reader({
    super.key,
    required ChatAnswerDocument document,
    required List<GlobalKey> blockKeys,
    required this.citations,
    this.onCitationDraftApplied,
    this.onQuoteReply,
  })  : markdown = document.markdown,
        _document = document,
        _blockKeys = blockKeys;

  final String markdown;
  final List<ChatCitation> citations;
  final VoidCallback? onCitationDraftApplied;
  final ValueChanged<String>? onQuoteReply;
  final ChatAnswerDocument? _document;
  final List<GlobalKey>? _blockKeys;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final baseStyle = ChatReadingStyle.body(context);
    final blocks = (_document ?? ChatAnswerDocument.parse(markdown)).blocks;
    final markdownTheme = GptMarkdownThemeData(
      brightness: theme.brightness,
      autoAddDividerLineAfterH1: false,
      linkColor: scheme.primary,
      linkHoverColor: scheme.primary,
      hrLineColor: scheme.outlineVariant,
      hrLinePadding: const EdgeInsets.symmetric(vertical: 6),
      highlightColor: scheme.surfaceContainerHighest,
    );
    final components = [
      for (final component in MarkdownComponent.globalComponents)
        if (component is NewLines) _ParagraphBreak() else component,
    ];
    final inline = [
      for (final component in MarkdownComponent.inlineComponents)
        if (component is SourceTag)
          _CitationTag(citations, onCitationDraftApplied)
        else if (component is HighlightedText)
          _InlineCode()
        else
          component,
    ];
    Widget render(ChatAnswerBlock block, TextStyle style) => GptMarkdown(
          block.displayMarkdown,
          style: style,
          followLinkColor: true,
          latexBuilder: buildChatMarkdownMath,
          codeBuilder: _buildCodeBlock,
          tableBuilder: buildChatMarkdownTable,
          components:
              block.kind == ChatBlockKind.heading ? [NewLines()] : components,
          inlineComponents: inline,
          orderedListBuilder: (context, number, child, config) =>
              _ListItem(number: number, child: child),
          unOrderedListBuilder: (context, child, config) =>
              _ListItem(child: child),
          onLinkTap: (url, title) => _openLink(context, url, title),
        );

    Widget section(ChatAnswerBlock block) => switch (block.kind) {
          ChatBlockKind.heading => Semantics(
              header: true,
              child:
                  render(block, ChatReadingStyle.heading(context, block.level)),
            ),
          ChatBlockKind.code =>
            _buildCodeBlock(context, block.language, block.text, block.closed),
          ChatBlockKind.formula => buildChatMarkdownMath(
              context, block.text, baseStyle, false,
              standalone: true),
          ChatBlockKind.quotation => Container(
              decoration: BoxDecoration(
                color: scheme.primary.withValues(
                    alpha: theme.brightness == Brightness.dark ? .09 : .045),
                border: BorderDirectional(
                    start: BorderSide(width: 3, color: scheme.primary)),
                borderRadius: const BorderRadiusDirectional.horizontal(
                    end: Radius.circular(10)),
              ),
              padding: const EdgeInsetsDirectional.fromSTEB(13, 11, 13, 11),
              child: render(
                  block, baseStyle.copyWith(color: scheme.onSurfaceVariant)),
            ),
          ChatBlockKind.prose => render(block, baseStyle),
        };

    final content = GptMarkdownTheme(
      gptThemeData: markdownTheme,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, block) in blocks.indexed)
            Padding(
              key: _blockKeys?[i],
              padding:
                  EdgeInsets.only(top: i == 0 ? 0 : _gap(blocks[i - 1], block)),
              child: section(block),
            ),
        ],
      ),
    );
    final quote = onQuoteReply;
    if (quote == null) return SelectionArea(child: content);
    return _QuoteSelection(
      // Retire the selection and any open toolbar when an answer changes.
      key: ValueKey(markdown),
      onQuoteReply: quote,
      child: content,
    );
  }

  static double _gap(ChatAnswerBlock previous, ChatAnswerBlock next) {
    if (next.kind == ChatBlockKind.heading) {
      return previous.kind == ChatBlockKind.heading ? 10 : 20;
    }
    if (next.kind == ChatBlockKind.code ||
        previous.kind == ChatBlockKind.code) {
      return 4;
    }
    return previous.kind == ChatBlockKind.heading ? 7 : 12;
  }

  static Future<void> _openLink(
    BuildContext context,
    String url,
    String title,
  ) async {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty) {
      return;
    }
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            S.maybeOf(context)?.Chat_open_link_failed ??
                'Could not open this link.',
          ),
        ),
      );
    }
  }

  Widget _buildCodeBlock(
    BuildContext context,
    String language,
    String code,
    bool closed,
  ) {
    return ChatCodeBlock(
      language: language.trim().isEmpty
          ? (S.maybeOf(context)?.Chat_code ?? 'code')
          : language.trim(),
      code: code,
      isStreaming: !closed,
      useAnswerSelection: onQuoteReply != null,
    );
  }
}

// Shorter blank lines leave room for section breaks without doubling the
// gap between two ordinary paragraphs.
class _ParagraphBreak extends NewLines {
  @override
  InlineSpan span(
          BuildContext context, String text, GptMarkdownConfig config) =>
      TextSpan(text: '\n\n', style: config.style?.copyWith(height: .75));
}

class _InlineCode extends HighlightedText {
  @override
  InlineSpan span(BuildContext context, String text, GptMarkdownConfig config) {
    final colors = Theme.of(context).colorScheme;
    final style = config.style ?? ChatReadingStyle.body(context);
    return TextSpan(
      text: text.substring(1, text.length - 1),
      style: style.copyWith(
        fontFamily: 'monospace',
        fontSize: (style.fontSize ?? 16) * .91,
        backgroundColor: colors.surfaceContainerHighest,
        color: colors.onSurface,
      ),
    );
  }
}

class _ListItem extends StatelessWidget {
  const _ListItem({this.number, required this.child});

  final String? number;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    // WidgetSpan has already applied the surrounding paragraph's scaler.
    return MediaQuery.withNoTextScaling(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 22, maxWidth: 64),
              child: Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: Text(
                  number == null ? '•' : '$number.',
                  textAlign: TextAlign.center,
                  style: ChatReadingStyle.body(context, color: primary)
                      .copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

class _QuoteSelection extends StatefulWidget {
  const _QuoteSelection({
    super.key,
    required this.onQuoteReply,
    required this.child,
  });

  final ValueChanged<String> onQuoteReply;
  final Widget child;

  @override
  State<_QuoteSelection> createState() => _QuoteSelectionState();
}

class _QuoteSelectionState extends State<_QuoteSelection> {
  final _area = GlobalKey<SelectionAreaState>();
  final _selection = ValueNotifier<SelectedContent?>(null);

  @override
  void dispose() {
    _selection.dispose();
    super.dispose();
  }

  void _quote(SelectedContent selected) {
    if (!mounted ||
        !identical(selected, _selection.value) ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    final region = _area.currentState?.selectableRegion;
    if (region == null) return;
    region.hideToolbar();
    region.clearSelection();
    widget.onQuoteReply(selected.plainText);
  }

  @override
  Widget build(BuildContext context) {
    final label = S.maybeOf(context)?.Chat_quote_reply ?? 'Quote and reply';
    final area = SelectionArea(
      key: _area,
      onSelectionChanged: (selection) {
        _selection.value =
            selection?.plainText.trim().isNotEmpty == true ? selection : null;
      },
      contextMenuBuilder: (_, region) {
        final selected = _selection.value;
        final actions = region.contextMenuButtonItems;
        return AdaptiveTextSelectionToolbar.buttonItems(
          anchors: region.contextMenuAnchors,
          buttonItems: [
            // Keep Copy first and Quote visible on narrow mobile toolbars.
            ...actions.take(1),
            if (selected != null)
              ContextMenuButtonItem(
                label: label,
                onPressed: () => _quote(selected),
              ),
            ...actions.skip(1),
          ],
        );
      },
      child: widget.child,
    );
    // A mouse drag doesn't open the toolbar. Browsers may also replace it.
    final platform = Theme.of(context).platform;
    if (!kIsWeb &&
        platform != TargetPlatform.linux &&
        platform != TargetPlatform.macOS &&
        platform != TargetPlatform.windows) {
      return area;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        area,
        ValueListenableBuilder(
          valueListenable: _selection,
          builder: (_, selected, __) => selected == null
              ? const SizedBox.shrink()
              : TextButton.icon(
                  onPressed: () => _quote(selected),
                  icon: const Icon(Icons.format_quote_rounded),
                  label: Text(label),
                ),
        ),
      ],
    );
  }
}

class _CitationTag extends SourceTag {
  _CitationTag(List<ChatCitation> citations, this._onDraftApplied)
      : _byNumber = {
          for (final citation in citations) citation.number: citation
        };

  final Map<int, ChatCitation> _byNumber;
  final VoidCallback? _onDraftApplied;

  @override
  RegExp get exp => _numberedTag;

  static final _numberedTag = RegExp(r'(?<!\\)\[(\d+)\]');

  @override
  InlineSpan span(
    BuildContext context,
    String text,
    GptMarkdownConfig config,
  ) {
    final number = int.tryParse(exp.firstMatch(text)?.group(1) ?? '');
    final citation = _byNumber[number];
    if (citation == null) return TextSpan(text: text, style: config.style);
    return WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: ChatCitationBadge(
          citation: citation,
          onTap: () => ChatCitationSheets.showCitation(
            context,
            citation,
            onDraftApplied: _onDraftApplied,
          ),
        ),
      ),
    );
  }
}
