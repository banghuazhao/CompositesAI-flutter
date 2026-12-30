import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';

import '../model/chat_answer_document.dart';
import '../model/chat_citation.dart';
import '../viewModels/chat_view_model.dart';
import 'ai_markdown_message.dart';
import 'chat_layup_previews.dart';

typedef _ReaderDraft = ({String? selection});

/// The original list stays mounted with its scroll position and drafts intact.
/// Retire only this route if a different account, chat or answer replaces it.
Future<void> showChatAnswerReader(
  BuildContext context, {
  required ChatViewModel model,
  required String markdown,
  required List<ChatCitation> citations,
  required bool Function() isCurrent,
  required VoidCallback? onDraftApplied,
}) async {
  if (!isCurrent() || ModalRoute.isCurrentOf(context) == false) return;
  final navigator = Navigator.of(context);
  final document = ChatAnswerDocument.parse(markdown);
  final route = MaterialPageRoute<_ReaderDraft>(
    fullscreenDialog: true,
    builder: (_) => ChangeNotifierProvider<ChatViewModel>.value(
      value: model,
      child: _AnswerReader(
        document: document,
        citations: citations,
        canQuote: model.canQuoteReply,
      ),
    ),
  );
  var retired = false;
  void checkAnswer() {
    if (retired || isCurrent()) return;
    retired = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (navigator.mounted && route.isActive) navigator.removeRoute(route);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  final changes = Listenable.merge([model, model.disposalListenable]);
  changes.addListener(checkAnswer);
  try {
    final result = await navigator.push(route);
    if (result == null ||
        retired ||
        !context.mounted ||
        !isCurrent() ||
        ModalRoute.isCurrentOf(context) == false) {
      return;
    }
    // A source passage has already been applied by its citation sheet.
    final quote = result.selection;
    if (quote == null || model.quoteAnswer(quote)) {
      onDraftApplied?.call();
    }
  } finally {
    changes.removeListener(checkAnswer);
  }
}

class _AnswerReader extends StatefulWidget {
  const _AnswerReader({
    required this.document,
    required this.citations,
    required this.canQuote,
  });

  final ChatAnswerDocument document;
  final List<ChatCitation> citations;
  final bool canQuote;

  @override
  State<_AnswerReader> createState() => _AnswerReaderState();
}

class _AnswerReaderState extends State<_AnswerReader> {
  final _scroll = ScrollController(keepScrollOffset: false);
  final _progress = ValueNotifier<double?>(null);
  final _scaffold = GlobalKey<ScaffoldState>();
  late final _keys =
      List.generate(widget.document.blocks.length, (_) => GlobalKey());
  late final _headings = widget.document.blocks.indexed
      .where((entry) => entry.$2.kind == ChatBlockKind.heading)
      .toList();
  int _size = 18;
  int? _activeSection;

  @override
  void dispose() {
    _progress.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _updateProgress(ScrollMetrics position) {
    if (position.axis != Axis.vertical) return;
    _progress.value = position.maxScrollExtent <= 0
        ? null
        : (position.pixels / position.maxScrollExtent).clamp(0.0, 1.0);
  }

  double _top(int index) {
    final box = _keys[index].currentContext!.findRenderObject()!;
    return RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset;
  }

  void _resize(int size) {
    var index = _keys.length - 1;
    while (index >= 0 && _top(index) > _scroll.offset) {
      index--;
    }
    setState(() => _size = size);
    if (index < 0) return;
    // Preserve the relative place *within* a long section when lines reflow.
    final height = _keys[index].currentContext!.size!.height;
    final fraction =
        height == 0 ? 0.0 : (_scroll.offset - _top(index)) / height;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || _size != size) return;
      final next =
          _top(index) + fraction * _keys[index].currentContext!.size!.height;
      _scroll.jumpTo(next.clamp(0.0, _scroll.position.maxScrollExtent));
    });
  }

  void _jump(int? index) {
    final target = index == null ? 0.0 : _top(index);
    final offset = target.clamp(0.0, _scroll.position.maxScrollExtent);
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(offset);
    } else {
      _scroll.animateTo(offset,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic);
    }
  }

  void _openContents() {
    final current =
        _headings.where((h) => _top(h.$1) <= _scroll.offset + 24).lastOrNull;
    setState(() => _activeSection = current?.$1);
    _scaffold.currentState!.openEndDrawer();
  }

  Widget _contents(S? strings) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final firstLevel =
        _headings.fold(6, (min, h) => h.$2.level < min ? h.$2.level : min);
    void select(int? index) {
      _scaffold.currentState!.closeEndDrawer();
      _jump(index);
    }

    return Drawer(
      child: SafeArea(
        child: Column(children: [
          ListTile(
            title: Text(strings?.Chat_answer_outline ?? 'Contents',
                style: theme.textTheme.titleLarge),
            trailing: CloseButton(
                onPressed: () => _scaffold.currentState!.closeEndDrawer()),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              primary: false,
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
              itemCount: _headings.length + 1,
              itemBuilder: (_, row) {
                if (row == 0) {
                  return ListTile(
                    leading: const Icon(Icons.vertical_align_top_rounded),
                    title: Text(strings?.Chat_reader_top ?? 'Back to top'),
                    onTap: () => select(null),
                  );
                }
                final (index, block) = _headings[row - 1];
                final depth = (block.level - firstLevel).clamp(0, 3);
                return ListTile(
                  key: ValueKey('chat-reader-section-$index'),
                  contentPadding: EdgeInsetsDirectional.only(
                      start: 16 + 14.0 * depth, end: 12),
                  selected: index == _activeSection,
                  selectedTileColor: colors.primaryContainer,
                  selectedColor: colors.onPrimaryContainer,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  title: Text(block.title,
                      style: TextStyle(
                          fontWeight:
                              depth == 0 ? FontWeight.w700 : FontWeight.w500)),
                  onTap: () => select(index),
                );
              },
            ),
          ),
        ]),
      ),
    );
  }

  void _finish(String? selection) {
    if (!mounted || ModalRoute.isCurrentOf(context) == false) return;
    Navigator.of(context).pop<_ReaderDraft>((selection: selection));
  }

  @override
  Widget build(BuildContext context) {
    final strings = S.maybeOf(context);
    final media = MediaQuery.of(context);
    final colors = Theme.of(context).colorScheme;
    final scale = media.textScaler.scale(_size.toDouble()) / 16;
    return Scaffold(
      key: _scaffold,
      backgroundColor: colors.surface,
      endDrawerEnableOpenDragGesture: false,
      endDrawer: _headings.isEmpty ? null : _contents(strings),
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 0,
        title: Text(strings?.Chat_read_answer ?? 'Reading mode',
            maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: strings?.Chat_reader_smaller ?? 'Decrease text size',
            onPressed: _size > 14 ? () => _resize(_size - 2) : null,
            icon: const Icon(Icons.text_decrease_rounded),
          ),
          IconButton(
            tooltip: strings?.Chat_reader_larger ?? 'Increase text size',
            onPressed: _size < 24 ? () => _resize(_size + 2) : null,
            icon: const Icon(Icons.text_increase_rounded),
          ),
          if (_headings.isNotEmpty)
            IconButton(
              key: const Key('chat-reader-outline'),
              tooltip: strings?.Chat_answer_outline ?? 'Contents',
              icon: const Icon(Icons.format_list_bulleted_rounded),
              onPressed: _openContents,
            ),
          const SizedBox(width: 6),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(2),
          child: ValueListenableBuilder(
            valueListenable: _progress,
            builder: (_, progress, __) => progress == null
                ? const SizedBox(height: 2)
                : LinearProgressIndicator(
                    key: const Key('chat-reader-progress'),
                    value: progress,
                    minHeight: 2,
                    backgroundColor: colors.surfaceContainerHighest,
                    semanticsLabel:
                        strings?.Chat_reading_progress ?? 'Reading progress',
                  ),
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: NotificationListener<ScrollMetricsNotification>(
          onNotification: (event) {
            if (event.depth == 0) _updateProgress(event.metrics);
            return false;
          },
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: (event) {
              if (event.depth == 0) _updateProgress(event.metrics);
              return false;
            },
            child: Scrollbar(
              controller: _scroll,
              child: SingleChildScrollView(
                key: const Key('chat-answer-reader'),
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        MediaQuery(
                          data: media.copyWith(
                              textScaler: TextScaler.linear(scale)),
                          child: AiMarkdownMessage.reader(
                            document: widget.document,
                            blockKeys: _keys,
                            citations: widget.citations,
                            onQuoteReply: widget.canQuote ? _finish : null,
                            onCitationDraftApplied: () => _finish(null),
                          ),
                        ),
                        ChatLayupPreviews(content: widget.document.markdown),
                        ValueListenableBuilder(
                          valueListenable: _progress,
                          builder: (_, progress, __) => progress == null
                              ? const SizedBox.shrink()
                              : Padding(
                                  padding: const EdgeInsets.only(top: 20),
                                  child: Center(
                                    child: TextButton.icon(
                                      icon: const Icon(
                                          Icons.vertical_align_top_rounded),
                                      label: Text(strings?.Chat_reader_top ??
                                          'Back to top'),
                                      onPressed: () => _jump(null),
                                    ),
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
