import 'dart:convert';

class ChatSourceLocation {
  const ChatSourceLocation({
    this.page,
    this.pdfPage,
    this.section,
    this.table,
    this.row,
    this.anchor,
    this.uri,
    this.baseUri,
    this.fileId,
    this.revision,
    this.sourceTitle,
  });

  final String? page;
  final int? pdfPage;
  final String? section;
  final String? table;
  final String? row;
  final String? anchor;
  final Uri? uri;
  final Uri? baseUri;
  final String? fileId;
  final String? revision;
  final String? sourceTitle;

  static ChatSourceLocation? fromMetadata(Map<String, dynamic>? metadata) {
    if (metadata == null) return null;
    final location = ChatSource._asMap(metadata['location']);
    final fields = {...metadata, ...?location};
    final pageIndex = int.tryParse(fields['page_index']?.toString() ?? '');
    final numberedPage = ChatSource._positiveInt(fields['page_number']);
    final pdfPage = ChatSource._positiveInt(fields['pdf_page']) ??
        (pageIndex != null && pageIndex >= 0 ? pageIndex + 1 : numberedPage);
    final page = _label(fields['page_label']) ??
        _label(fields['page_number']) ??
        pdfPage?.toString() ??
        _label(fields['page']);
    final section = _label(fields['section_title']) ??
        _label(fields['section']) ??
        _label(fields['section_number']);
    final table = _label(fields['table_label']) ??
        _label(fields['table_number']) ??
        _label(fields['table']);
    final row = _label(fields['row_label']) ??
        _label(fields['table_row']) ??
        _label(fields['row_number']) ??
        _label(fields['row']);
    final revision = _revisionLabel(location) ?? _revisionLabel(metadata);
    final sourceTitle = ChatSource._decodeName(
      _label(fields['source_title']) ??
          _label(fields['document_title']) ??
          _label(fields['file_name']) ??
          _label(fields['filename']) ??
          _label(fields['source_name']),
    );
    final fileId = ChatSource._fileId(fields['file_id']);
    final anchor = _label(fields['anchor']) ?? _label(fields['fragment']);
    final link = ChatSource._httpUrl(fields['passage_url']) ??
        ChatSource._httpUrl(fields['location_url']) ??
        ChatSource._httpUrl(location?['url']);
    final sourceLink = ChatSource._httpUrl(fields['base_url']) ??
        ChatSource._httpUrl(fields['url']) ??
        ChatSource._httpUrl(fields['source']);
    final sourceUri = sourceLink == null ? null : Uri.parse(sourceLink);
    final uri = link == null
        ? (sourceUri?.hasFragment == true ? sourceUri : null)
        : Uri.parse(link);
    if (page == null &&
        section == null &&
        table == null &&
        row == null &&
        anchor == null &&
        uri == null &&
        fileId == null &&
        revision == null &&
        sourceTitle == null) {
      return null;
    }
    return ChatSourceLocation(
      page: page,
      pdfPage: pdfPage,
      section: section,
      table: table,
      row: row,
      anchor: anchor,
      uri: uri,
      baseUri: sourceUri?.hasFragment == false ? sourceUri : null,
      fileId: fileId,
      revision: revision,
      sourceTitle: sourceTitle,
    );
  }

  Map<String, dynamic> toJson() => {
        if (page != null) 'page_label': page,
        if (pdfPage != null) 'pdf_page': pdfPage,
        if (section != null) 'section': section,
        if (table != null) 'table': table,
        if (row != null) 'row_label': row,
        if (anchor != null) 'anchor': anchor,
        if (uri != null) 'passage_url': uri.toString(),
        if (baseUri != null) 'base_url': baseUri.toString(),
        if (fileId != null) 'file_id': fileId,
        if (revision != null) 'revision': revision,
        if (sourceTitle != null) 'source_title': sourceTitle,
      };

  // A printed page label alone may differ from the physical PDF page.
  Uri? destination(Uri? sourceUri) {
    final explicitUri = uri;
    if (explicitUri != null &&
        ChatSource._httpUrl(explicitUri.toString()) != null) {
      return explicitUri;
    }
    final documentUri = baseUri ?? sourceUri;
    if (documentUri == null ||
        ChatSource._httpUrl(documentUri.toString()) == null) {
      return null;
    }
    final sourceAnchor = anchor;
    if (sourceAnchor != null) {
      final fragment = sourceAnchor.startsWith('#')
          ? sourceAnchor.substring(1)
          : sourceAnchor;
      if (fragment.isNotEmpty) return documentUri.replace(fragment: fragment);
    }
    final page = pdfPage;
    if (page != null &&
        documentUri.path.toLowerCase().endsWith('.pdf') &&
        !documentUri.hasFragment) {
      return documentUri.replace(fragment: 'page=$page');
    }
    return null;
  }

  static String? _label(Object? value) =>
      value is String || value is num ? ChatSource._nonEmpty(value) : null;

  static String? _revisionLabel(Map<String, dynamic>? fields) =>
      _label(fields?['document_revision']) ??
      _label(fields?['document_version']) ??
      _label(fields?['file_revision']) ??
      _label(fields?['file_version']) ??
      _label(fields?['revision']) ??
      _label(fields?['version']);

  @override
  bool operator ==(Object other) =>
      other is ChatSourceLocation &&
      _samePosition(other) &&
      revision == other.revision &&
      sourceTitle == other.sourceTitle;

  bool _samePosition(ChatSourceLocation other) =>
      page == other.page &&
      pdfPage == other.pdfPage &&
      section == other.section &&
      table == other.table &&
      row == other.row &&
      anchor == other.anchor &&
      uri == other.uri &&
      baseUri == other.baseUri &&
      fileId == other.fileId;

  @override
  int get hashCode => Object.hash(page, pdfPage, section, table, row, anchor,
      uri, baseUri, fileId, revision, sourceTitle);
}

/// A citation/RAG source attached to an assistant message.
///
/// Mirrors the CompositesAI/Open WebUI source payload shape:
/// `{ citation_id, source: { name, url, ... }, metadata: [{ source, name, bibliographic, ... }], document: [...] }`.
class ChatSource {
  const ChatSource({
    this.citationId,
    this.sourceId,
    this.fileId,
    this.name,
    this.url,
    this.excerpt,
    this.excerpts = const [],
    this.excerptLocations = const [],
    this.location,
    this.unpairedLocations = const [],
    this.bibliographicText,
  });

  final int? citationId;
  final String? sourceId;
  final String? fileId;
  final String? name;
  final String? url;
  final String? excerpt;
  final List<String> excerpts;
  final List<ChatSourceLocation?> excerptLocations;
  final ChatSourceLocation? location;
  final List<ChatSourceLocation> unpairedLocations;
  final String? bibliographicText;

  List<String> get passageTexts => excerpts.isNotEmpty
      ? excerpts
      : (excerpt == null ? const [] : [excerpt!]);

  Uri? get uri {
    final value = url?.trim() ?? '';
    if (value.isEmpty) return null;
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty) {
      return null;
    }
    return uri;
  }

  factory ChatSource.fromJson(Map<String, dynamic> json) {
    final rawMetadata = json['metadata'];
    final metadata = _asMap(
      rawMetadata is List ? rawMetadata.firstOrNull : rawMetadata,
    );
    final sourceObj = _asMap(json['source']);
    final bibliographic = _bibliographicMap(metadata, sourceObj);

    final citationId = _positiveInt(json['citation_id']) ??
        _positiveInt(metadata?['citation_id']);
    final location = ChatSourceLocation.fromMetadata({
      if (rawMetadata is! List) ...?metadata,
      ...json,
      ...?sourceObj,
    });
    final fileId = location?.fileId ??
        (sourceObj?['type'] == 'file' ? _fileId(sourceObj?['id']) : null);
    final sourceId = _nonEmpty(sourceObj?['id']) ??
        fileId ??
        _nonEmpty(metadata?['source_id']) ??
        _nonEmpty(metadata?['file_id']);

    var name = _decodeName(
      _nonEmpty(sourceObj?['name']) ??
          _nonEmpty(metadata?['name']) ??
          _nonEmpty(metadata?['title']) ??
          _nonEmpty(bibliographic?['title']) ??
          _nonEmpty(metadata?['file_name']) ??
          _nonEmpty(metadata?['filename']) ??
          _nonEmpty(sourceObj?['file_name']),
    );
    if (_isWeakSourceLabel(name)) name = null;

    var url = _httpUrl(sourceObj?['url']) ??
        _httpUrl(metadata?['url']) ??
        _httpUrl(metadata?['source']) ??
        _httpUrl(sourceObj?['id']) ??
        _formatDoi(bibliographic?['doi'] ?? metadata?['doi']);

    if (url == null && sourceObj?['urls'] is List) {
      for (final entry in sourceObj!['urls'] as List) {
        final candidate = _httpUrl(entry);
        if (candidate != null) {
          url = candidate;
          break;
        }
      }
    }

    final excerpts = <String>[];
    final excerptLocations = <ChatSourceLocation?>[];
    final documents = json['document'];
    if (documents is List) {
      for (var index = 0; index < documents.length; index++) {
        final doc = documents[index];
        final document = doc is Map ? _asMap(doc) : null;
        final text = _nonEmpty(document?['text'] ??
            document?['content'] ??
            (doc is String ? doc : null));
        if (text == null) continue;
        final excerptMetadata =
            rawMetadata is List && index < rawMetadata.length
                ? _asMap(rawMetadata[index])
                : null;
        final fields = {
          ...?excerptMetadata,
          ...?_asMap(document?['metadata']),
          ...?document,
        };
        excerpts.add(text.length > 1200 ? '${text.substring(0, 1200)}…' : text);
        excerptLocations.add(ChatSourceLocation.fromMetadata(fields));
      }
    }
    final savedLocations = sourceObj?['unpaired_locations'];
    final unpairedLocations = <ChatSourceLocation>{
      if (savedLocations is List)
        ...savedLocations
            .map((entry) => ChatSourceLocation.fromMetadata(_asMap(entry)))
            .whereType<ChatSourceLocation>(),
      if (rawMetadata is List && (documents is! List || documents.isEmpty))
        ...rawMetadata
            .map((entry) => ChatSourceLocation.fromMetadata(_asMap(entry)))
            .whereType<ChatSourceLocation>()
            .where((entry) => entry != location),
    };

    final bibliographicText = _buildBibliographicText(
      bibliographic: bibliographic,
      metadata: metadata,
      fallbackName: name,
      url: url,
    );

    return ChatSource(
      citationId: citationId,
      sourceId: sourceId,
      fileId: fileId,
      name: name,
      url: url,
      excerpt: excerpts.isEmpty ? null : excerpts.first,
      excerpts: List<String>.unmodifiable(excerpts),
      excerptLocations:
          List<ChatSourceLocation?>.unmodifiable(excerptLocations),
      location: location,
      unpairedLocations:
          List<ChatSourceLocation>.unmodifiable(unpairedLocations),
      bibliographicText: bibliographicText,
    );
  }

  Map<String, dynamic> toJson() {
    final passages = passageTexts;
    return {
      if (citationId != null) 'citation_id': citationId,
      'source': {
        if (sourceId != null) 'id': sourceId,
        if (fileId != null) 'file_id': fileId,
        if (name != null) 'name': name,
        if (url != null) 'url': url,
        if (location != null) 'location': location!.toJson(),
        if (unpairedLocations.isNotEmpty)
          'unpaired_locations':
              unpairedLocations.map((item) => item.toJson()).toList(),
      },
      if (passages.isNotEmpty) 'document': passages,
      'metadata': [
        for (var index = 0;
            index < (passages.isEmpty ? 1 : passages.length);
            index++)
          {
            if (index == 0) ...{
              if (citationId != null) 'citation_id': citationId,
              if (name != null) 'name': name,
              if (url != null) 'source': url,
              if (bibliographicText != null)
                'bibliographic_text': bibliographicText,
            },
            if (index < excerptLocations.length &&
                excerptLocations[index] != null)
              'location': excerptLocations[index]!.toJson(),
          },
      ],
    };
  }

  static List<ChatSource> listFromPayload(Object? payload) {
    if (payload == null) return const [];
    if (payload is List) {
      return payload
          .whereType<Map>()
          .map((raw) => ChatSource.fromJson(Map<String, dynamic>.from(raw)))
          .where((source) =>
              source.citationId != null ||
              (source.name?.isNotEmpty ?? false) ||
              source.uri != null ||
              source.fileId != null ||
              source.location != null ||
              source.unpairedLocations.isNotEmpty ||
              (source.bibliographicText?.isNotEmpty ?? false) ||
              source.excerpts.isNotEmpty)
          .toList(growable: false);
    }
    if (payload is Map) {
      return listFromPayload([payload]);
    }
    return const [];
  }

  /// Keep each source's link, bibliography and excerpts together. Old replies
  /// can have several documents under the same citation number.
  static List<ChatSource> merge(
    List<ChatSource> existing,
    List<ChatSource> incoming,
  ) {
    if (incoming.isEmpty) return List<ChatSource>.from(existing);
    if (existing.isEmpty) return List<ChatSource>.from(incoming);

    final byKey = <(int?, String), ChatSource>{};
    var fallbackIndex = 0;

    void add(ChatSource source) {
      final identity = source.sourceId != null
          ? 'source:${source.sourceId}'
          : source.uri != null
              ? 'url:${source.uri}'
              : source.name != null
                  ? 'name:${source.name}'
                  : 'index:${fallbackIndex++}';
      final key = (source.citationId, identity);
      final current = byKey[key];
      byKey[key] = current == null ? source : current._mergeDetails(source);
    }

    existing.forEach(add);
    incoming.forEach(add);
    return byKey.values.toList(growable: false);
  }

  int get _detailCount =>
      (passageTexts.isNotEmpty ? 4 : 0) +
      (uri != null ? 2 : 0) +
      (bibliographicText?.isNotEmpty == true ? 1 : 0);

  ChatSource _mergeDetails(ChatSource incoming) {
    final preferred = _detailCount > incoming._detailCount ? this : incoming;
    final other = identical(preferred, this) ? incoming : this;
    final passages = <(String, ChatSourceLocation?)>[];
    for (final source in [preferred, other]) {
      final texts = source.passageTexts;
      for (var index = 0; index < texts.length; index++) {
        final text = texts[index];
        final location = index < source.excerptLocations.length
            ? source.excerptLocations[index]
            : null;
        final existing = passages.indexWhere((entry) =>
            entry.$1 == text && _canMergeLocations(entry.$2, location));
        if (existing < 0) {
          passages.add((text, location));
        } else {
          final current = passages[existing].$2;
          passages[existing] = (text, _mergeAttribution(current, location));
        }
      }
    }
    final preferredLocation = preferred.location;
    final otherLocation = other.location;
    final locationsMatch = _canMergeLocations(preferredLocation, otherLocation);
    final sourceLocation = locationsMatch
        ? _mergeAttribution(preferredLocation, otherLocation)
        : preferredLocation;
    return ChatSource(
      citationId: preferred.citationId,
      sourceId: preferred.sourceId ?? other.sourceId,
      fileId: preferred.fileId ?? other.fileId,
      name: preferred.name ?? other.name,
      url: preferred.url ?? other.url,
      excerpt: passages.firstOrNull?.$1,
      excerpts: List<String>.unmodifiable(passages.map((entry) => entry.$1)),
      excerptLocations: List<ChatSourceLocation?>.unmodifiable(
          passages.map((entry) => entry.$2)),
      location: sourceLocation,
      unpairedLocations: List<ChatSourceLocation>.unmodifiable({
        ...preferred.unpairedLocations,
        ...other.unpairedLocations,
        if (!locationsMatch && otherLocation?.revision != null) otherLocation!,
      }),
      bibliographicText: preferred.bibliographicText ?? other.bibliographicText,
    );
  }

  static bool _canMergeLocations(
    ChatSourceLocation? left,
    ChatSourceLocation? right,
  ) =>
      left == null ||
      right == null ||
      (left._samePosition(right) &&
          (left.revision == null ||
              right.revision == null ||
              left.revision == right.revision) &&
          (left.sourceTitle == null ||
              right.sourceTitle == null ||
              left.sourceTitle == right.sourceTitle));

  static ChatSourceLocation? _mergeAttribution(
    ChatSourceLocation? first,
    ChatSourceLocation? second,
  ) {
    if (first == null || second == null) return first ?? second;
    return ChatSourceLocation(
      page: first.page,
      pdfPage: first.pdfPage,
      section: first.section,
      table: first.table,
      row: first.row,
      anchor: first.anchor,
      uri: first.uri,
      baseUri: first.baseUri,
      fileId: first.fileId,
      revision: first.revision ?? second.revision,
      sourceTitle: first.sourceTitle ?? second.sourceTitle,
    );
  }

  static Map<String, dynamic>? _bibliographicMap(
    Map<String, dynamic>? metadata,
    Map<String, dynamic>? sourceObj,
  ) {
    final candidates = [
      metadata?['bibliographic'],
      metadata?['meta'] is Map
          ? (metadata!['meta'] as Map)['bibliographic']
          : null,
      sourceObj?['bibliographic'],
      metadata?['file_table_metadata'],
    ];
    for (final candidate in candidates) {
      final parsed = _asMap(candidate);
      if (parsed != null) return parsed;
    }
    return metadata;
  }

  static Map<String, dynamic>? _asMap(Object? value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    if (value is String) {
      final text = value.trim();
      if (text.isEmpty || (!text.startsWith('{') && !text.startsWith('['))) {
        return null;
      }
      try {
        final decoded = jsonDecode(text);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  static String? _buildBibliographicText({
    required Map<String, dynamic>? bibliographic,
    required Map<String, dynamic>? metadata,
    required String? fallbackName,
    required String? url,
  }) {
    final stored = _nonEmpty(metadata?['bibliographic_text']);
    if (stored != null && !_isWeakSourceLabel(stored)) return stored;

    final author = _nonEmpty(bibliographic?['author_full_name']) ??
        _nonEmpty(bibliographic?['authors']) ??
        _nonEmpty(metadata?['author_full_name']) ??
        _nonEmpty(metadata?['author']);
    final title = _nonEmpty(bibliographic?['title']) ??
        _nonEmpty(metadata?['title']) ??
        _nonEmpty(metadata?['file_table_metadata'] is Map
            ? (metadata!['file_table_metadata'] as Map)['title']
            : null);
    final journal = _nonEmpty(bibliographic?['journal']) ??
        _nonEmpty(bibliographic?['container_title']) ??
        _nonEmpty(metadata?['journal']);
    final publisher = _nonEmpty(bibliographic?['publisher']) ??
        _nonEmpty(metadata?['publisher']);
    final year = _nonEmpty(bibliographic?['publication_year']) ??
        _nonEmpty(bibliographic?['year']) ??
        _nonEmpty(metadata?['publication_year']);
    final place = _nonEmpty(bibliographic?['publication_place']) ??
        _nonEmpty(metadata?['publication_place']);
    final doi = _formatDoi(bibliographic?['doi'] ?? metadata?['doi']);

    final parts = <String>[];
    void appendSentence(String? value) {
      final text = value?.trim() ?? '';
      if (text.isEmpty) return;
      parts.add(RegExp(r'''[.!?]["']?$''').hasMatch(text) ? text : '$text.');
    }

    if (author != null) appendSentence(author);
    if (title != null) appendSentence(title);

    final publicationBits = <String>[
      if (journal != null) journal,
      if (place != null) place,
      if (publisher != null) publisher,
      if (year != null) year,
    ];
    if (publicationBits.isNotEmpty) {
      appendSentence(publicationBits.join(', '));
    }

    if (doi != null) {
      appendSentence(doi);
    } else if (url != null &&
        (author != null || title != null || publicationBits.isNotEmpty)) {
      appendSentence(url);
    }

    if (parts.isNotEmpty) return parts.join(' ');

    if (fallbackName != null &&
        !_isWeakSourceLabel(fallbackName) &&
        url != null &&
        fallbackName != url) {
      return '$fallbackName\n$url';
    }
    if (fallbackName != null && !_isWeakSourceLabel(fallbackName)) {
      return fallbackName;
    }
    return url;
  }

  static String? _formatDoi(Object? value) {
    final raw = _nonEmpty(value);
    if (raw == null) return null;
    var doi = raw;
    if (doi.toLowerCase().startsWith('doi:')) {
      doi = doi.substring(4).trim();
    }
    if (doi.startsWith('http://') || doi.startsWith('https://')) return doi;
    return 'https://doi.org/$doi';
  }

  static int? _positiveInt(Object? value) {
    final number = value is int ? value : int.tryParse(value?.toString() ?? '');
    return number != null && number > 0 ? number : null;
  }

  static String? _fileId(Object? value) {
    final id = _nonEmpty(value);
    return id != null && RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(id) ? id : null;
  }

  static String? _nonEmpty(Object? value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  static String? _decodeName(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    try {
      return Uri.decodeComponent(text);
    } catch (_) {
      return text;
    }
  }

  static bool _isWeakSourceLabel(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return true;
    return RegExp(r'^Source\s*\[?\d+\]?$', caseSensitive: false).hasMatch(text);
  }

  static String? _httpUrl(Object? value) {
    final text = _nonEmpty(value);
    if (text == null) return null;
    final uri = Uri.tryParse(text);
    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty) {
      return null;
    }
    return uri.toString();
  }
}
