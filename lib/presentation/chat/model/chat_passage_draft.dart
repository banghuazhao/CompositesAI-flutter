import 'package:domain/chat/entities/chat_source.dart';
import 'package:flutter/foundation.dart';

import 'chat_citation.dart';

/// Source context for an editable follow-up about one quoted passage.
@immutable
class ChatPassage {
  const ChatPassage({
    required this.citation,
    required this.excerpt,
    ChatSourceLocation? location,
    this.selectedRevision,
  })  : _location = location,
        _fromDocument = false;

  const ChatPassage.fromDocument({
    required this.citation,
    required this.excerpt,
    ChatSourceLocation? location,
    this.selectedRevision,
  })  : _location = location,
        _fromDocument = true;

  final ChatCitation citation;
  final String excerpt;
  final String? selectedRevision;
  final ChatSourceLocation? _location;
  final bool _fromDocument;

  ChatSourceLocation? get _attributionLocation =>
      _location ?? citation.location;

  ChatSourceLocation? get location =>
      _matchesSelectedRevision ? _attributionLocation : null;

  String get sourceTitle {
    final location = _attributionLocation;
    final title = location?.sourceTitle?.trim();
    if (title != null && title.isNotEmpty) return title;
    if (citation.matchesSourceDocument(location)) return citation.displayTitle;
    final uri = _httpUri(location?.baseUri ?? location?.uri);
    return location?.fileId ?? uri?.host ?? citation.displayTitle;
  }

  String? get revision {
    final selected = _normalizeRevision(selectedRevision);
    return selected ?? (_fromDocument ? null : _citedRevision);
  }

  /// The precise link takes priority over the URL for the entire source.
  Uri? get sourceUri {
    if (!_matchesSelectedRevision) return null;
    final location = _attributionLocation;
    final matchesSource = citation.matchesSourceDocument(location);
    final source = matchesSource ? citation.uri : null;
    return location?.destination(source) ??
        _httpUri(location?.baseUri ?? source);
  }

  bool get _matchesSelectedRevision {
    final selected = _normalizeRevision(selectedRevision);
    return selected == null ? !_fromDocument : selected == _citedRevision;
  }

  String? get _citedRevision =>
      _normalizeRevision(citation.revisionForLocation(_attributionLocation));

  static String? _normalizeRevision(String? revision) {
    final value = revision?.trim() ?? '';
    return value.isEmpty ? null : value;
  }

  static Uri? _httpUri(Uri? uri) {
    if (uri == null ||
        !(uri.isScheme('http') || uri.isScheme('https')) ||
        uri.host.isEmpty) {
      return null;
    }
    return uri;
  }
}
