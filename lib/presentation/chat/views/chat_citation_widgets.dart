import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat_file.dart';
import 'package:domain/chat/entities/chat_source.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/app/injection_container.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:url_launcher/url_launcher.dart';

import '../model/chat_citation.dart';
import '../viewModels/chat_view_model.dart';
import 'knowledge_document_page.dart';

class ChatCitationBadge extends StatelessWidget {
  const ChatCitationBadge({
    super.key,
    required this.citation,
    required this.onTap,
  });

  final ChatCitation citation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: 'View citation ${citation.number}, ${citation.displayTitle}',
      child: Tooltip(
        message: 'Source [${citation.number}]',
        child: Material(
          color: scheme.primaryContainer,
          shape: const StadiumBorder(),
          child: InkWell(
            onTap: onTap,
            customBorder: const StadiumBorder(),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                child: Text(
                  '${citation.number}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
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

class ChatCitationSheets {
  const ChatCitationSheets._();

  static Future<void> showCitation(
    BuildContext context,
    ChatCitation citation,
  ) {
    final model = context.read<ChatViewModel?>();
    final session = model == null ? null : _CitationSession(model);
    final details = _CitationDetails(citation: citation, session: session);
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => session?.guard(details) ?? details,
    );
  }
}

class _CitationSession {
  _CitationSession(this.model)
      : _sessionKey = model.chatSessionKey,
        _selectionRevision = model.chatSelectionRevision,
        _changes = Listenable.merge([model, model.disposalListenable]);

  final ChatViewModel model;
  final Object _sessionKey;
  final int _selectionRevision;
  final Listenable _changes;

  bool get isCurrent =>
      !model.isDisposed &&
      model.isLoggedIn &&
      _sessionKey == model.chatSessionKey &&
      _selectionRevision == model.chatSelectionRevision;

  Widget guard(Widget content, {Widget fallback = const SizedBox.shrink()}) {
    return ListenableBuilder(
      listenable: _changes,
      builder: (_, child) => isCurrent ? child! : fallback,
      child: content,
    );
  }
}

class _CitationDetails extends StatelessWidget {
  const _CitationDetails({required this.citation, this.session});

  final ChatCitation citation;
  final _CitationSession? session;

  Future<void> _copyCitation(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: citation.copyText));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Citation copied.')),
      );
    }
  }

  Future<void> _openUri(BuildContext context, Uri uri) async {
    if (!(uri.isScheme('http') || uri.isScheme('https')) || uri.host.isEmpty) {
      return;
    }
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open this source.')),
      );
    }
  }

  void _openDocument(
    BuildContext context, {
    String? excerpt,
    ChatSourceLocation? location,
  }) {
    final fileId = location?.fileId ?? citation.fileId;
    if (fileId == null ||
        session?.isCurrent == false ||
        !sl.isRegistered<ChatUseCase>()) {
      return;
    }
    final reader = KnowledgeDocumentPage(
      file: ChatFile(id: fileId, name: citation.displayTitle, url: ''),
      useCase: sl<ChatUseCase>(),
      citedExcerpt: excerpt,
      citedLocation: location,
    );
    Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) =>
          session?.guard(
            reader,
            fallback: Scaffold(appBar: AppBar()),
          ) ??
          reader,
    ));
  }

  Widget _passageLocation(
    BuildContext context, {
    required ChatSourceLocation? location,
    required bool hasPrivateReader,
    String? excerpt,
  }) {
    final strings = S.maybeOf(context);
    final page = location?.page;
    final section = location?.section;
    final table = location?.table;
    final row = location?.row;
    final labels = [
      if (page != null) strings?.Chat_citation_page(page) ?? 'Page $page',
      if (section != null)
        strings?.Chat_citation_section(section) ?? 'Section $section',
      if (table != null) strings?.Chat_citation_table(table) ?? 'Table $table',
      if (row != null) strings?.Chat_citation_row(row) ?? 'Row $row',
    ];
    final excerptFileId = location?.fileId;
    final sameFile = excerptFileId == null || excerptFileId == citation.fileId;
    final destination = location?.destination(sameFile ? citation.uri : null);
    final canOpenPrivatePassage = hasPrivateReader &&
        (excerptFileId != null || citation.fileId != null) &&
        (excerpt != null || section != null || table != null || row != null);
    final canOpenPrivateSource =
        hasPrivateReader && excerptFileId != null && !sameFile;
    final exact = destination != null || canOpenPrivatePassage;
    final sourceUrl =
        location?.baseUri == citation.uri ? null : location?.baseUri;
    final url = destination ?? (canOpenPrivatePassage ? null : sourceUrl);
    final canOpen = exact || url != null || canOpenPrivateSource;
    if (labels.isEmpty && !canOpen) {
      return const SizedBox.shrink();
    }
    return Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (labels.isNotEmpty)
          Text(labels.join(' · '),
              style: Theme.of(context).textTheme.bodySmall),
        if (canOpen)
          TextButton.icon(
            onPressed: url != null
                ? () => _openUri(context, url)
                : () => _openDocument(
                      context,
                      excerpt: excerpt,
                      location: location,
                    ),
            icon: Icon(
              url == null ? Icons.subject : Icons.open_in_new_rounded,
              size: 16,
            ),
            label: Text(exact
                ? strings?.Chat_citation_open_passage ?? 'Open passage'
                : 'Open source'),
          ),
      ],
    );
  }

  String get _citationBody {
    final bibliographic = citation.bibliographicText?.trim() ?? '';
    final isWeakBibliographic = bibliographic.isEmpty ||
        RegExp(r'^Source\s*\[?\d+\]?$', caseSensitive: false)
            .hasMatch(bibliographic);

    if (!isWeakBibliographic) return bibliographic;

    final title = citation.displayTitle.trim();
    final hasUsefulTitle = title.isNotEmpty &&
        !RegExp(r'^Source\s*\[?\d+\]?$', caseSensitive: false).hasMatch(title);
    if (citation.uri != null) {
      if (hasUsefulTitle && title != citation.uri.toString()) {
        return '$title\n${citation.uri}';
      }
      return citation.uri.toString();
    }
    if (hasUsefulTitle) return title;
    return 'Source details were not included for citation ${citation.number}.';
  }

  List<String> get _excerpts {
    if (citation.excerpts.isNotEmpty) return citation.excerpts;
    final context = citation.context?.trim() ?? '';
    if (context.isEmpty) return const [];
    // Avoid showing research-status fluff as an "excerpt".
    if (context.startsWith('Referenced while researching')) return const [];
    return [context];
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final excerpts = _excerpts;
    final hasPrivateReader = sl.isRegistered<ChatUseCase>();
    final citationBody = _citationBody;
    final linkMatches = RegExp(r'https?://[^\s]+').allMatches(citationBody);

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.78,
        ),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            4,
            20,
            MediaQuery.viewInsetsOf(context).bottom + 24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Source [${citation.number}]',
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _copyCitation(context),
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Copy'),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      shape: const StadiumBorder(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CITATION',
                      style: textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SelectableText.rich(
                      TextSpan(
                        style: textTheme.bodyMedium?.copyWith(height: 1.45),
                        children: _linkifiedSpans(
                          citationBody,
                          linkMatches,
                          scheme.primary,
                        ),
                      ),
                      onTap: () {
                        final uri = citation.uri;
                        if (uri != null) _openUri(context, uri);
                      },
                    ),
                  ],
                ),
              ),
              if (excerpts.isEmpty && citation.location != null)
                _passageLocation(
                  context,
                  location: citation.location,
                  hasPrivateReader: hasPrivateReader,
                ),
              for (final location in citation.unpairedLocations)
                _passageLocation(
                  context,
                  location: location,
                  hasPrivateReader: hasPrivateReader,
                ),
              for (var index = 0; index < excerpts.length; index++) ...[
                const SizedBox(height: 18),
                Text(
                  'EXCERPT ${index + 1}',
                  style: textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
                _passageLocation(
                  context,
                  location: citation.locationForExcerpt(index),
                  hasPrivateReader: hasPrivateReader,
                  excerpt: excerpts[index],
                ),
                const SizedBox(height: 8),
                SelectableText(
                  excerpts[index],
                  style: textTheme.bodyMedium?.copyWith(
                    height: 1.5,
                    color: scheme.onSurface,
                  ),
                ),
              ],
              if (citation.uri != null ||
                  (hasPrivateReader && citation.fileId != null)) ...[
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: citation.uri != null
                        ? () => _openUri(context, citation.uri!)
                        : () => _openDocument(context),
                    icon: Icon(
                      citation.uri != null
                          ? Icons.open_in_new_rounded
                          : Icons.description_outlined,
                      size: 18,
                    ),
                    label: const Text('Open source'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  List<InlineSpan> _linkifiedSpans(
    String text,
    Iterable<RegExpMatch> matches,
    Color linkColor,
  ) {
    if (matches.isEmpty) return [TextSpan(text: text)];

    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in matches) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, match.start)));
      }
      final url = match.group(0)!;
      spans.add(
        TextSpan(
          text: url,
          style: TextStyle(
            color: linkColor,
            decoration: TextDecoration.underline,
            decorationColor: linkColor,
          ),
        ),
      );
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }
    return spans;
  }
}
