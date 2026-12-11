import 'package:domain/chat/entities/chat_source.dart';
import 'package:domain/chat/entities/chat_stream_event.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter/foundation.dart';

@immutable
class ChatCitation {
  const ChatCitation({
    required this.number,
    this.uri,
    this.label,
    this.context,
    this.bibliographicText,
    this.excerpts = const [],
    this.fileId,
    this.location,
    this.excerptLocations = const [],
    this.unpairedLocations = const [],
  });

  final int number;
  final Uri? uri;
  final String? label;
  final String? context;
  final String? bibliographicText;
  final List<String> excerpts;
  final String? fileId;
  final ChatSourceLocation? location;
  final List<ChatSourceLocation?> excerptLocations;
  final List<ChatSourceLocation> unpairedLocations;

  ChatSourceLocation? locationForExcerpt(int index) =>
      (index < excerptLocations.length ? excerptLocations[index] : null) ??
      location;

  String? revisionForLocation(ChatSourceLocation? passageLocation) =>
      passageLocation?.revision ??
      (matchesSourceDocument(passageLocation) ? location?.revision : null);

  bool matchesSourceDocument(ChatSourceLocation? passageLocation) {
    if (passageLocation == null || passageLocation == location) return true;
    final passageFileId = passageLocation.fileId;
    if (passageFileId != null) {
      return passageFileId == (fileId ?? location?.fileId);
    }
    final passageUri = passageLocation.baseUri ?? passageLocation.uri;
    if (passageUri != null) {
      final sourceUri = location?.baseUri ?? uri ?? location?.uri;
      return sourceUri?.removeFragment() == passageUri.removeFragment();
    }
    final passageTitle = passageLocation.sourceTitle;
    return passageTitle == null ||
        passageTitle == (location?.sourceTitle ?? label);
  }

  String get host {
    final value = uri?.host ?? '';
    return value.startsWith('www.') ? value.substring(4) : value;
  }

  String get displayTitle {
    final trimmedLabel = label?.trim() ?? '';
    if (trimmedLabel.isNotEmpty) return trimmedLabel;
    if (host.isNotEmpty) return host;
    return 'Source $number';
  }

  bool get canOpen => uri != null;

  String get copyText {
    final parts = <String>[
      if (bibliographicText?.trim().isNotEmpty == true)
        bibliographicText!.trim(),
      if (uri != null &&
          !(bibliographicText?.contains(uri.toString()) ?? false))
        uri.toString(),
    ];
    if (parts.isNotEmpty) return parts.join('\n');
    return displayTitle;
  }
}

/// Resolves citations using only the active conversation's loaded messages.
class ChatCitationResolver {
  ChatCitationResolver(Iterable<Message> messages) {
    final duplicates = <String>{};
    for (final message in messages) {
      final id = message.id;
      if (id.isEmpty || duplicates.contains(id)) continue;
      if (_messagesById.containsKey(id)) {
        _messagesById.remove(id);
        duplicates.add(id);
      } else {
        _messagesById[id] = message;
      }
    }
  }

  final _messagesById = <String, Message>{};

  List<ChatCitation> resolve(Message message) => message.role == 'assistant'
      ? ChatCitationParser.parse(
          markdown: message.content,
          statusHistory: message.statusHistory,
          sources: message.sources,
          ancestors: _ancestorsOf(message),
        )
      : const [];

  Iterable<Message> _ancestorsOf(Message message) sync* {
    final seen = {message.id};
    var parentId = message.parentId;
    while (parentId != null && seen.add(parentId)) {
      final parent = _messagesById[parentId];
      if (parent == null) return;
      yield parent;
      parentId = parent.parentId;
    }
  }
}

class ChatCitationParser {
  const ChatCitationParser._();

  static final RegExp _markdownCitationLink = RegExp(
    r'\[(\d+)\]\((https?://[^\s)]+)\)',
    caseSensitive: false,
  );
  static final RegExp _openAiCitation = RegExp(
    r'【(\d+)(?::\d+)?†([^】]+)】',
  );
  static final RegExp _prefixedCitation = RegExp(
    r'【([^】]+)】\[(\d+)\]',
  );
  static final RegExp _numberedTag = RegExp(r'(?<!\\)\[(\d+)\]');
  static final RegExp _toolDetails = RegExp(
    r'<details[^>]*type="tool_calls"[\s\S]*?<\/details>',
  );

  static final RegExp _code = RegExp(
    r'(`{3,}|~{3,})[\s\S]*?(?:\1|(?![\s\S]))|(`+)[^\n]*?\2',
  );

  static List<ChatCitation> parse({
    required String markdown,
    List<ToolStatus> statusHistory = const [],
    List<ChatSource> sources = const [],
    Iterable<Message> ancestors = const [],
  }) {
    final prose = markdown.replaceAll(_toolDetails, '').replaceAll(_code, ' ');
    final builders = <int, _CitationBuilder>{};

    for (final match in _markdownCitationLink.allMatches(prose)) {
      final number = int.tryParse(match.group(1)!);
      final uri = _safeHttpUri(match.group(2));
      if (number == null || number < 1 || uri == null) continue;
      builders[number] = _CitationBuilder(number)..uri = uri;
    }
    for (final match in _openAiCitation.allMatches(prose)) {
      final number = int.tryParse(match.group(1)!);
      if (number == null || number < 1) continue;
      final source = match.group(2);
      final builder =
          builders.putIfAbsent(number, () => _CitationBuilder(number));
      builder.uri ??= _safeHttpUri(source);
      builder.label ??= _cleanLabel(source);
    }
    for (final match in _prefixedCitation.allMatches(prose)) {
      final number = int.tryParse(match.group(2)!);
      if (number == null || number < 1) continue;
      final source = match.group(1);
      final builder =
          builders.putIfAbsent(number, () => _CitationBuilder(number));
      builder.uri ??= _safeHttpUri(source);
      if (builder.uri == null) builder.label ??= _cleanLabel(source);
    }

    final markers = _markerNumbers(prose)..addAll(builders.keys);
    final current = _numberSources(sources);
    for (final entry in current.entries) {
      if (entry.value.length != 1) continue;
      final source = entry.value.single;
      if (source.citationId == null &&
          markers.isNotEmpty &&
          !markers.contains(entry.key)) {
        continue;
      }
      builders[entry.key] =
          _fromSource(entry.key, source, fallbackUri: builders[entry.key]?.uri);
    }

    final missing = markers
        .where((number) =>
            !current.containsKey(number) && !builders.containsKey(number))
        .toSet();
    final previous = _findAncestorSources(ancestors, missing);
    for (final entry in previous.entries) {
      final candidates = entry.value;
      final applicable = candidates.length == 1
          ? candidates
          : candidates.where((candidate) => candidate.cited).toList();
      if (applicable.length == 1) {
        builders[entry.key] = _fromSource(entry.key, applicable.single.source);
      }
    }

    if (sources.isEmpty) {
      _applyLegacyStatusLinks(builders, statusHistory, markers, previous.keys);
    }

    return (builders.values.where((builder) => builder.hasDetails).toList()
          ..sort((a, b) => a.number.compareTo(b.number)))
        .map((builder) => ChatCitation(
              number: builder.number,
              uri: builder.uri,
              label: builder.label,
              context: builder.context,
              bibliographicText: builder.bibliographicText,
              excerpts: List<String>.unmodifiable(builder.excerpts),
              fileId: builder.fileId,
              location: builder.location,
              excerptLocations: builder.excerptLocations,
              unpairedLocations: builder.unpairedLocations,
            ))
        .toList(growable: false);
  }

  static String normalizeMarkdown(String markdown) {
    return markdown
        .replaceAll('\r\n', '\n')
        .replaceAll(_toolDetails, '')
        .splitMapJoin(
          _code,
          onMatch: (match) => match.group(0)!,
          onNonMatch: (prose) => prose
              .replaceAllMapped(
                _markdownCitationLink,
                (match) => '[${match.group(1)}]',
              )
              .replaceAllMapped(
                _openAiCitation,
                (match) => '[${match.group(1)}]',
              )
              .replaceAllMapped(
                _prefixedCitation,
                (match) => '[${match.group(2)}]',
              ),
        )
        .trimRight();
  }

  static Set<int> _markerNumbers(String markdown) => _numberedTag
      .allMatches(markdown)
      .map((match) => int.tryParse(match.group(1)!))
      .whereType<int>()
      .where((number) => number > 0)
      .toSet();

  static Map<int, List<ChatSource>> _numberSources(List<ChatSource> sources) {
    final byNumber = <int, List<ChatSource>>{};
    for (final source in sources) {
      final number = source.citationId;
      if (number == null || number < 1) continue;
      final candidates = byNumber.putIfAbsent(number, () => []);
      if (!candidates.any((candidate) => _sameSource(candidate, source))) {
        candidates.add(source);
      }
    }
    // Older payloads used the source's array index as its citation number.
    // Only assume this numbering when the entire payload predates explicit IDs.
    if (byNumber.isEmpty) {
      for (var index = 0; index < sources.length; index++) {
        byNumber[index + 1] = [sources[index]];
      }
    }
    return byNumber;
  }

  static Map<int, List<({ChatSource source, bool cited})>> _findAncestorSources(
    Iterable<Message> ancestors,
    Set<int> missing,
  ) {
    final matches = <int, List<({ChatSource source, bool cited})>>{};
    if (missing.isEmpty) return matches;
    for (final ancestor in ancestors) {
      if (ancestor.sources.isEmpty) continue;
      final cited = _markerNumbers(
          normalizeMarkdown(ancestor.content).replaceAll(_code, ' '));
      for (final entry in _numberSources(ancestor.sources).entries) {
        if (!missing.contains(entry.key)) continue;
        final wasCited = cited.contains(entry.key);
        final candidates = matches.putIfAbsent(entry.key, () => []);
        for (final source in entry.value) {
          final index = candidates.indexWhere(
            (candidate) => _sameSource(candidate.source, source),
          );
          if (index < 0) {
            candidates.add((source: source, cited: wasCited));
          } else if (wasCited && !candidates[index].cited) {
            candidates[index] = (source: source, cited: true);
          }
        }
      }
    }
    return matches;
  }

  static bool _sameSource(ChatSource left, ChatSource right) =>
      left.sourceId == right.sourceId &&
      left.uri == right.uri &&
      left.name == right.name &&
      left.fileId == right.fileId &&
      left.location == right.location &&
      listEquals(left.unpairedLocations, right.unpairedLocations) &&
      left.bibliographicText == right.bibliographicText &&
      listEquals(left.passageTexts, right.passageTexts) &&
      _sameLocations(left, right);

  static bool _sameLocations(ChatSource left, ChatSource right) {
    for (var index = 0; index < left.passageTexts.length; index++) {
      final leftLocation = index < left.excerptLocations.length
          ? left.excerptLocations[index]
          : null;
      final rightLocation = index < right.excerptLocations.length
          ? right.excerptLocations[index]
          : null;
      if (leftLocation != rightLocation) return false;
    }
    return true;
  }

  static _CitationBuilder _fromSource(
    int number,
    ChatSource source, {
    Uri? fallbackUri,
  }) {
    final excerpts = source.passageTexts;
    return _CitationBuilder(number)
      ..uri = source.uri ?? fallbackUri
      ..label = _cleanLabel(source.name) ??
          _titleFromBibliographic(source.bibliographicText)
      ..bibliographicText =
          source.bibliographicText ?? _fallbackBibliographic(source)
      ..excerpts = excerpts
      ..fileId = source.fileId
      ..location = source.location
      ..excerptLocations = source.excerptLocations
      ..unpairedLocations = source.unpairedLocations
      ..context = excerpts.firstOrNull;
  }

  static void _applyLegacyStatusLinks(
    Map<int, _CitationBuilder> builders,
    List<ToolStatus> statusHistory,
    Set<int> markers,
    Iterable<int> ancestorNumbers,
  ) {
    final sourceUris = _sourceUris(statusHistory);
    final context = _sourceContext(statusHistory);
    for (var index = 0; index < sourceUris.length; index++) {
      final number = index + 1;
      if (ancestorNumbers.contains(number) ||
          (markers.isNotEmpty && !markers.contains(number))) {
        continue;
      }
      final uri = sourceUris[index];
      if (builders.values
          .any((builder) => builder.uri == uri && builder.number != number)) {
        continue;
      }
      final builder =
          builders.putIfAbsent(number, () => _CitationBuilder(number));
      builder.uri ??= uri;
      builder.context ??= context;
    }
  }

  static String? _titleFromBibliographic(String? bibliographic) {
    final text = bibliographic?.trim() ?? '';
    if (text.isEmpty) return null;
    final firstSentence = text.split(RegExp(r'(?<=\.)\s+')).first.trim();
    if (firstSentence.isEmpty || _safeHttpUri(firstSentence) != null) {
      return null;
    }
    return firstSentence.replaceAll(RegExp(r'\.$'), '');
  }

  static String? _fallbackBibliographic(ChatSource source) {
    final name = _cleanLabel(source.name);
    if (name != null && source.uri != null) {
      return '$name\n${source.uri}';
    }
    return name ?? source.uri?.toString();
  }

  static List<Uri> _sourceUris(List<ToolStatus> statusHistory) {
    final seen = <String>{};
    final uris = <Uri>[];
    for (final status in statusHistory) {
      for (final value in status.urls) {
        final uri = _safeHttpUri(value);
        if (uri != null && seen.add(uri.toString())) uris.add(uri);
      }
    }
    return uris;
  }

  static String? _sourceContext(List<ToolStatus> statusHistory) {
    for (final status in statusHistory.reversed) {
      final query = status.query.trim();
      if (query.isNotEmpty) return 'Referenced while researching “$query”.';
      final description = status.description.trim();
      if (description.isNotEmpty) return description;
    }
    return null;
  }

  static Uri? _safeHttpUri(String? value) {
    final uri = Uri.tryParse(value?.trim() ?? '');
    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty) {
      return null;
    }
    return uri;
  }

  static String? _cleanLabel(String? value) {
    final label = value?.trim() ?? '';
    if (label.isEmpty || _safeHttpUri(label) != null) return null;
    return label;
  }
}

class _CitationBuilder {
  _CitationBuilder(this.number);

  final int number;
  Uri? uri;
  String? label;
  String? context;
  String? bibliographicText;
  List<String> excerpts = const [];
  String? fileId;
  ChatSourceLocation? location;
  List<ChatSourceLocation?> excerptLocations = const [];
  List<ChatSourceLocation> unpairedLocations = const [];

  bool get hasDetails =>
      uri != null ||
      fileId != null ||
      location != null ||
      unpairedLocations.isNotEmpty ||
      label != null ||
      bibliographicText?.trim().isNotEmpty == true ||
      excerpts.isNotEmpty;
}
