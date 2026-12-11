import 'dart:typed_data';

import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat_file.dart';
import 'package:domain/chat/entities/chat_source.dart';
import 'package:domain/chat/entities/knowledge_document.dart';
import 'package:flutter/material.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:swiftcomp/generated/l10n.dart';

class KnowledgeDocumentPage extends StatefulWidget {
  const KnowledgeDocumentPage({
    super.key,
    required this.file,
    required this.useCase,
    this.citedExcerpt,
    this.citedLocation,
    this.onAskAboutPassage,
  });

  final ChatFile file;
  final ChatUseCase useCase;
  final String? citedExcerpt;
  final ChatSourceLocation? citedLocation;
  final void Function(String excerpt, int? version)? onAskAboutPassage;

  @override
  State<KnowledgeDocumentPage> createState() => _KnowledgeDocumentPageState();
}

class _KnowledgeDocumentPageState extends State<KnowledgeDocumentPage> {
  static const int _previewLimit = 80000;
  static const int _maxCachedImages = 8;
  static const _passageKey = ValueKey('cited-document-passage');
  late Future<KnowledgeDocument> _documentFuture;
  Future<String>? _versionFuture;
  final Map<String, Future<Uint8List>> _images = {};
  int? _selectedVersion;
  bool _preview = false;

  @override
  void initState() {
    super.initState();
    _documentFuture = widget.useCase.fetchKnowledgeDocument(widget.file.id);
  }

  void _reload() {
    setState(() {
      _selectedVersion = null;
      _versionFuture = null;
      _images.clear();
      _documentFuture = widget.useCase.fetchKnowledgeDocument(widget.file.id);
    });
  }

  void _showHistory(KnowledgeDocument document) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Document history')),
            ListTile(
              title: const Text('Current version'),
              trailing: _selectedVersion == null
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () {
                Navigator.pop(context);
                setState(() {
                  _selectedVersion = null;
                  _versionFuture = null;
                });
              },
            ),
            for (final entry in document.versions.reversed)
              ListTile(
                title: Text('Version ${entry.version}'),
                subtitle: entry.note.isNotEmpty
                    ? Text(entry.note)
                    : Text(entry.kind.isEmpty ? 'Archived text' : entry.kind),
                trailing: _selectedVersion == entry.version
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () {
                  Navigator.pop(context);
                  setState(() {
                    _selectedVersion = entry.version;
                    _versionFuture = widget.useCase
                        .fetchKnowledgeDocumentVersion(
                            widget.file.id, entry.version);
                  });
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.file.name,
            maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Refresh document',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _reload,
          ),
        ],
      ),
      body: FutureBuilder<KnowledgeDocument>(
        future: _documentFuture,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            if (snapshot.hasError) {
              return _LoadError(onRetry: _reload);
            }
            return const Center(child: CircularProgressIndicator());
          }
          final document = snapshot.data!;
          final selectedVersion = _selectedVersion;
          final currentDocumentLoaded =
              snapshot.connectionState == ConnectionState.done;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _selectedVersion == null
                            ? 'Current text'
                            : 'Version $_selectedVersion · archived',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => _showHistory(document),
                      icon: const Icon(Icons.history_rounded),
                      label: const Text('History'),
                    ),
                    IconButton(
                      tooltip:
                          _preview ? 'Show Markdown text' : 'Preview Markdown',
                      icon: Icon(_preview
                          ? Icons.code_rounded
                          : Icons.preview_rounded),
                      onPressed: () => setState(() => _preview = !_preview),
                    ),
                  ],
                ),
              ),
              if (_selectedVersion == null) _DocumentStatus(document: document),
              Expanded(
                child: _selectedVersion == null
                    ? _buildContent(
                        document.content,
                        canAsk: currentDocumentLoaded,
                      )
                    : FutureBuilder<String>(
                        future: _versionFuture,
                        builder: (context, versionSnapshot) {
                          if (!versionSnapshot.hasData) {
                            if (versionSnapshot.hasError) {
                              return _LoadError(onRetry: () {
                                final version = _selectedVersion;
                                if (version == null) return;
                                setState(() {
                                  _versionFuture = widget.useCase
                                      .fetchKnowledgeDocumentVersion(
                                          widget.file.id, version);
                                });
                              });
                            }
                            return const Center(
                                child: CircularProgressIndicator());
                          }
                          return _buildContent(
                            versionSnapshot.data!,
                            canAsk: currentDocumentLoaded &&
                                versionSnapshot.connectionState ==
                                    ConnectionState.done,
                            version: selectedVersion,
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildContent(String content, {required bool canAsk, int? version}) {
    if (content.trim().isEmpty) {
      return const Center(child: Text('No extracted text available.'));
    }
    if (!_preview) {
      final location = widget.citedLocation;
      if (widget.citedExcerpt != null ||
          location?.section != null ||
          location?.table != null ||
          location?.row != null) {
        final passage = _findPassage(content, location);
        if (passage != null) {
          return _buildCitedText(
            content,
            passage,
            canAsk: canAsk,
            version: version,
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                S.maybeOf(context)?.Chat_citation_passage_unavailable ??
                    'The cited passage could not be located in this version.',
              ),
            ),
            Expanded(child: _buildText(content)),
          ],
        );
      }
      return _buildText(content);
    }

    final previewText = content.length > _previewLimit
        ? content.substring(0, _previewLimit)
        : content;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (content.length > _previewLimit)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text(
              'Preview shows the first 80,000 characters. Switch to text to read the full document.',
            ),
          ),
        GptMarkdown(
          previewText,
          imageBuilder: _buildImage,
          onLinkTap: (_, __) {},
        ),
      ],
    );
  }

  Widget _buildText(String content) {
    final chunks = _textChunks(content);
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: chunks.length,
      itemBuilder: (context, index) => SelectableText(
        chunks[index],
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.5),
      ),
    );
  }

  Widget _buildCitedText(
    String content,
    Match passage, {
    required bool canAsk,
    required int? version,
  }) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(height: 1.5);
    final before = _textChunks(content.substring(0, passage.start));
    final after = _textChunks(content.substring(passage.end));
    final excerpt = content.substring(passage.start, passage.end);
    final onAsk = canAsk ? widget.onAskAboutPassage : null;
    return CustomScrollView(
      center: _passageKey,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          sliver: SliverList.builder(
            itemCount: before.length,
            itemBuilder: (context, index) => SelectableText(
              before[before.length - index - 1],
              style: style,
            ),
          ),
        ),
        SliverPadding(
          key: _passageKey,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (onAsk != null)
                  TextButton.icon(
                    icon: const Icon(Icons.chat_bubble_outline_rounded),
                    label: Text(S.maybeOf(context)?.Chat_ask_about_passage ??
                        'Ask about this passage'),
                    onPressed: () => onAsk(excerpt, version),
                  ),
                SelectableText(
                  excerpt,
                  style: style?.copyWith(
                    backgroundColor: theme.colorScheme.primaryContainer,
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          sliver: SliverList.builder(
            itemCount: after.length,
            itemBuilder: (context, index) =>
                SelectableText(after[index], style: style),
          ),
        ),
      ],
    );
  }

  Match? _findPassage(String content, ChatSourceLocation? location) {
    var excerpt = widget.citedExcerpt?.trim() ?? '';
    if (excerpt.length == 1201 && excerpt.endsWith('…')) {
      excerpt = excerpt.substring(0, 1200).trimRight();
    }
    if (excerpt.isNotEmpty) {
      final pattern =
          excerpt.split(RegExp(r'\s+')).map(RegExp.escape).join(r'\s+');
      final match = _uniqueMatch(
        RegExp(pattern, caseSensitive: false),
        content,
      );
      if (match != null) return match;
    }

    final table = location?.table?.trim();
    if (table != null && table.isNotEmpty) {
      final tableLabel =
          table.toLowerCase().startsWith('table ') ? table : 'Table $table';
      final caption = _uniqueMatch(
        RegExp(
          r'^(?:#{1,6}[ \t]+)?(?:\*\*)?' +
              RegExp.escape(tableLabel) +
              r'(?=[ \t:*\.\-—]|\r?$)[^\r\n]*',
          caseSensitive: false,
          multiLine: true,
        ),
        content,
      );
      if (caption != null) {
        final row = location?.row?.trim();
        return row == null || row.isEmpty
            ? caption
            : _tableRow(content, caption.end, row);
      }
    }

    final section = location?.section?.trim();
    if (section == null || section.isEmpty || location?.row != null) {
      return null;
    }
    return _uniqueMatch(
      RegExp(
        r'^#{1,6}[ \t]+' + RegExp.escape(section) + r'[ \t]*#*[ \t]*\r?$',
        caseSensitive: false,
        multiLine: true,
      ),
      content,
    );
  }

  static Match? _tableRow(String content, int start, String row) {
    final table = RegExp(
      r'(?:[ \t]*\r?\n)+((?:[ \t]*\|[^\r\n]*(?:\r?\n|$))+)',
    ).matchAsPrefix(content, start);
    if (table == null) return null;
    final tableStart = table.end - table.group(1)!.length;
    final pattern = RegExp(
      r'^[ \t]*\|[ \t]*' + RegExp.escape(row) + r'[ \t]*\|[^\r\n]*',
      caseSensitive: false,
      multiLine: true,
    );
    final matches = pattern
        .allMatches(content, tableStart)
        .takeWhile((match) => match.start < table.end)
        .take(2)
        .toList(growable: false);
    return matches.length == 1 ? matches.single : null;
  }

  static Match? _uniqueMatch(RegExp pattern, String content) {
    final matches = pattern.allMatches(content).take(2).toList(growable: false);
    return matches.length == 1 ? matches.single : null;
  }

  Widget _buildImage(
    BuildContext context,
    String url,
    double? width,
    double? height,
  ) {
    final name = _imageName(url);
    if (name == null) {
      return const Text('Image unavailable');
    }
    final imageFuture = _images.putIfAbsent(name, () {
      if (_images.length >= _maxCachedImages) {
        _images.remove(_images.keys.first);
      }
      return widget.useCase.fetchKnowledgeDocumentImage(widget.file.id, name);
    });
    return FutureBuilder<Uint8List>(
      future: imageFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) return const Text('Image unavailable');
        if (!snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: CircularProgressIndicator(),
          );
        }
        return Image.memory(
          snapshot.data!,
          width: width,
          height: height,
          cacheWidth: 1600,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => const Text('Image unavailable'),
        );
      },
    );
  }

  static String? _imageName(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.hasScheme ||
        uri.hasAuthority ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.pathSegments.length != 2 ||
        uri.pathSegments.first != 'images') {
      return null;
    }
    final name = uri.pathSegments.last;
    if (name.isEmpty ||
        name == '.' ||
        name == '..' ||
        name.contains('/') ||
        name.contains('\\') ||
        name.contains('\u0000')) {
      return null;
    }
    return name;
  }

  static List<String> _textChunks(String text) {
    const chunkSize = 12000;
    final chunks = <String>[];
    var start = 0;
    while (start < text.length) {
      var end = start + chunkSize;
      if (end >= text.length) {
        end = text.length;
      } else {
        final lineEnd = text.lastIndexOf('\n', end);
        if (lineEnd > start + chunkSize ~/ 2) end = lineEnd + 1;
      }
      chunks.add(text.substring(start, end));
      start = end;
    }
    return chunks;
  }
}

class _DocumentStatus extends StatelessWidget {
  const _DocumentStatus({required this.document});

  final KnowledgeDocument document;

  @override
  Widget build(BuildContext context) {
    final status = document.actionStatus;
    final freshness = document.freshness;
    String? message;
    if (status == 'queued' || status == 'running') {
      message = 'Document processing is $status. Refresh to see the result.';
    } else if (status == 'failed') {
      message = document.actionError.isEmpty
          ? 'The last document action failed.'
          : 'The last document action failed: ${document.actionError}';
    } else if (freshness == 'stale') {
      message =
          'Search may still use older text until this document is re-embedded.';
    } else if (freshness == 'unknown') {
      message = 'The indexed version of this document is unknown.';
    }
    if (message == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(message),
        ),
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Could not load this document.'),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
