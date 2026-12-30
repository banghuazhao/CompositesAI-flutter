import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:data/chat/message_delta_dto.dart';
import 'package:data/chat/chat_socket_session.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/chat_repository.dart';
import 'package:domain/chat/entities/chat_model.dart';
import 'package:domain/chat/entities/chat_configuration.dart';
import 'package:domain/chat/entities/chat_quota.dart';
import 'package:domain/chat/entities/chat_stream_event.dart';
import 'package:domain/chat/entities/feedback_response.dart';
import 'package:domain/chat/entities/chat_folder.dart';
import 'package:domain/chat/entities/chat_history.dart';
import 'package:domain/chat/entities/chat_knowledge.dart';
import 'package:domain/chat/entities/knowledge_document.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:domain/chat/entities/chat_source.dart';
import 'package:domain/chat/entities/chat_tool.dart';
import 'package:domain/chat/entities/chat_file.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:infrastructure/api_environment.dart';
import 'package:infrastructure/authenticated_http_client.dart';
import 'package:infrastructure/token_provider.dart';

import '../mappers/domain_exception_mapper.dart';

const Duration _chatConnectionTimeout = Duration(seconds: 30);
const Duration _chatInactivityTimeout = Duration(minutes: 3);

class _ChatResponseCancellation {
  bool requested = false;
  Future<void> Function()? stopAndClose;

  Future<void> cancel() async {
    requested = true;
    await stopAndClose?.call();
  }
}

/// Main chat list: `GET {base}/chats/` (trailing slash matters on some servers).
String _unpinnedChatsListUri(String baseURL, {int? page}) {
  final base = baseURL.endsWith('/')
      ? baseURL.substring(0, baseURL.length - 1)
      : baseURL;
  final root = Uri.parse('$base/chats/');
  if (page == null) return root.toString();
  return root.replace(queryParameters: {'page': '$page'}).toString();
}

List<Chat> _decodeChatListResponse(http.Response response, String label) {
  if (response.statusCode == 200) {
    final decoded = utf8.decode(response.bodyBytes);
    final data = jsonDecode(decoded);
    if (data is! List) {
      throw FormatException('$label: expected JSON array');
    }
    final rows = data
        .whereType<Map<String, dynamic>>()
        .map(Chat.fromJson)
        .where((chat) => chat.id.trim().isNotEmpty)
        .toList();
    if (data.isNotEmpty && rows.isEmpty) {
      throw FormatException('$label: missing chat IDs');
    }
    return rows;
  }
  throw mapServerErrorToDomainException(response);
}

Map<String, dynamic> _decodeMapResponse(http.Response response, String label) {
  final decoded = utf8.decode(response.bodyBytes);
  final data = jsonDecode(decoded);
  if (data is Map<String, dynamic>) {
    return data;
  }
  throw FormatException('$label: expected JSON object');
}

List<ChatFolder> _decodeFolderListResponse(
  http.Response response,
  String label,
) {
  if (response.statusCode == 200) {
    final decoded = utf8.decode(response.bodyBytes);
    final data = jsonDecode(decoded);
    if (data is! List) {
      throw FormatException('$label: expected JSON array');
    }
    final folders = data
        .whereType<Map<String, dynamic>>()
        .map(ChatFolder.fromJson)
        .where((folder) => folder.id.trim().isNotEmpty)
        .toList();
    if (data.isNotEmpty && folders.isEmpty) {
      throw FormatException('$label: missing folder IDs');
    }
    return folders;
  }
  throw mapServerErrorToDomainException(response);
}

class ChatRepositoryImpl implements ChatRepository {
  final AuthenticatedHttpClient authClient;
  final APIEnvironment apiEnvironment;
  final TokenProvider tokenProvider;
  final http.Client Function() _streamClientFactory;
  final Future<ChatSocketSession?> Function({
    required Uri webBaseUri,
    required String token,
  }) _connectSocketSession;

  ChatRepositoryImpl({
    required this.authClient,
    required this.apiEnvironment,
    required this.tokenProvider,
    http.Client Function()? streamClientFactory,
    Future<ChatSocketSession?> Function({
      required Uri webBaseUri,
      required String token,
    })? connectSocketSession,
  })  : _streamClientFactory = streamClientFactory ?? http.Client.new,
        _connectSocketSession =
            connectSocketSession ?? ChatSocketSession.connect;

  @override
  Future<List<Chat>> fetchChats({int? page}) async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse(_unpinnedChatsListUri(baseURL, page: page));
    final response = await authClient.get(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Cache-Control': 'no-cache, no-store, must-revalidate',
        'Pragma': 'no-cache',
      },
    );

    if (response.statusCode == 200) {
      final decoded = utf8.decode(response.bodyBytes).trimLeft();
      if (decoded.startsWith('<') || decoded.startsWith('<!')) {
        throw const FormatException(
          'GET /chats/ returned HTML, not JSON. '
          'Check base URL and path (use /chats/ with trailing slash).',
        );
      }
      final data = jsonDecode(decoded);
      if (data is! List) {
        throw mapServerErrorToDomainException(response);
      }
      final chats = (data).map((json) => Chat.fromJson(json)).toList();
      return chats;
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<bool> fetchChatPinned(String chatId) async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/chats/$chatId/pinned');
    final response = await authClient.get(
      url,
      headers: {'Content-Type': 'application/json'},
    );

    if (response.statusCode == 200) {
      final decoded = utf8.decode(response.bodyBytes);
      final data = jsonDecode(decoded);
      if (data is bool) {
        return data;
      }
      if (data is Map<String, dynamic>) {
        final v = data['pinned'] ?? data['is_pinned'];
        if (v is bool) return v;
        if (v == true || v == 1) return true;
        if (v == false || v == 0) return false;
      }
      throw const FormatException(
          'Unexpected /chats/.../pinned response shape');
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<List<Chat>> fetchPinnedChats() async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/chats/pinned');
    final response = await authClient.get(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Cache-Control': 'no-cache, no-store, must-revalidate',
        'Pragma': 'no-cache',
      },
    );

    if (response.statusCode == 200) {
      final decoded = utf8.decode(response.bodyBytes);
      final data = jsonDecode(decoded);
      if (data is! List) {
        throw mapServerErrorToDomainException(response);
      }
      return (data).map((json) => Chat.fromJson(json)).toList();
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<List<Chat>> searchChats(String text, {int page = 1}) async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/chats/search').replace(
      queryParameters: {
        'text': text,
        'page': '$page',
      },
    );
    final response = await authClient.get(
      url,
      headers: {'Accept': 'application/json'},
    );
    return _decodeChatListResponse(response, 'GET /chats/search');
  }

  @override
  Future<List<Chat>> fetchArchivedChats() async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/chats/archived');
    final response = await authClient.get(
      url,
      headers: {'Accept': 'application/json'},
    );
    return _decodeChatListResponse(response, 'GET /chats/archived');
  }

  @override
  Future<List<Chat>> fetchChatsByFolder(String folderId) async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/chats/folder/$folderId');
    final response = await authClient.get(
      url,
      headers: {'Accept': 'application/json'},
    );
    return _decodeChatListResponse(response, 'GET /chats/folder/:id');
  }

  @override
  Future<List<ChatFolder>> fetchFolders() async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/folders/');
    final response = await authClient.get(
      url,
      headers: {'Accept': 'application/json'},
    );
    return _decodeFolderListResponse(response, 'GET /folders/');
  }

  @override
  Future<ChatFolder> createFolder(String name) async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/folders/');
    final response = await authClient.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'name': name}),
    );
    if (response.statusCode == 200 || response.statusCode == 201) {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is Map<String, dynamic>) {
        return ChatFolder.fromJson(data);
      }
      throw const FormatException('POST /folders/: expected JSON object');
    }
    throw mapServerErrorToDomainException(response);
  }

  @override
  Future<List<Message>> fetchMessages(Chat chat) async =>
      (await fetchChatHistory(chat)).activeMessages;

  @override
  Future<ChatHistory> fetchChatHistory(Chat chat) async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/chats/${chat.id}');
    final response = await authClient
        .get(url, headers: {'Content-Type': 'application/json'});

    if (response.statusCode == 200) {
      final decoded = utf8.decode(response.bodyBytes);
      final Map<String, dynamic> data = jsonDecode(decoded);
      final chatPayload = data['chat'];
      if (chatPayload is! Map<String, dynamic>) {
        throw const FormatException(
            'GET /chats/:id: missing or invalid "chat"');
      }
      return _historyFromChatPayload(chatPayload);
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  /// Prefer `history.messages` (where CompositesAI stores sources/citations),
  /// falling back to the flat `messages` array and hydrating missing fields.
  ChatHistory _historyFromChatPayload(Map<String, dynamic> chatPayload) {
    final history = chatPayload['history'];
    final historyMessagesRaw = history is Map ? history['messages'] : null;
    final currentId = history is Map ? history['currentId']?.toString() : null;

    final historyById = <String, Map<String, dynamic>>{};
    if (historyMessagesRaw is Map) {
      historyMessagesRaw.forEach((key, value) {
        if (key is String && key.isNotEmpty && value is Map) {
          final json = Map<String, dynamic>.from(value);
          json['id'] = key;
          historyById[key] = json;
        }
      });
    }

    final preferredChildren = <String, String>{};
    final preferredRaw = history is Map ? history['preferredChildren'] : null;
    if (preferredRaw is Map) {
      for (final entry in preferredRaw.entries) {
        if (entry.key is String && entry.value is String) {
          preferredChildren[entry.key as String] = entry.value as String;
        }
      }
    }
    final messages = <String, Message>{
      for (final entry in historyById.entries)
        if (_tryParseSavedMessage(entry.value) case final message?)
          entry.key: message,
    };
    final hasCurrent = messages.containsKey(currentId);
    final flatHistory = ChatHistory.linear(
      _legacyFlatMessages(chatPayload['messages'], historyById),
    );
    if (!hasCurrent || flatHistory.currentId == currentId) {
      for (final entry in flatHistory.messagesById.entries) {
        final stored = messages[entry.key];
        final flat = entry.value;
        if (stored == null) {
          messages[entry.key] = flat;
          continue;
        }
        // Repair missing links on the selected flat path while retaining
        // the extra children stored only in the graph.
        final chosen = hasCurrent ? stored : flat;
        chosen.parentId = messages.containsKey(stored.parentId)
            ? stored.parentId
            : flat.parentId;
        chosen.childrenIds =
            {...stored.childrenIds, ...flat.childrenIds}.toList();
        messages[entry.key] = chosen;
      }
    }

    return ChatHistory(
      messages: messages.values,
      currentId: hasCurrent
          ? currentId
          : flatHistory.currentId ?? messages.keys.lastOrNull,
      preferredChildren: preferredChildren,
    );
  }

  List<Message> _legacyFlatMessages(
    Object? value,
    Map<String, Map<String, dynamic>> historyById,
  ) {
    if (value is! List) return const [];
    final rows = value.whereType<Map>().toList();
    final reservedIds = {
      ...historyById.keys,
      for (final row in rows)
        if (row['id'] != null) row['id'].toString(),
    };
    final usedIds = <String>{};
    final messages = <Message>[];
    for (var index = 0; index < rows.length; index++) {
      final json = Map<String, dynamic>.from(rows[index]);
      var id = json['id']?.toString() ?? '';
      final historyJson = historyById[id];
      if (id.trim().isEmpty || usedIds.contains(id)) {
        id = 'legacy-message-$index';
        while (reservedIds.contains(id)) {
          id = '$id-';
        }
      }
      usedIds.add(id);
      json['id'] = id;
      if (historyJson != null) _hydrateMessageJson(json, historyJson);
      if (_tryParseSavedMessage(json) case final message?) {
        messages.add(message);
      }
    }
    return messages;
  }

  Message? _tryParseSavedMessage(Map<String, dynamic> json) {
    try {
      return Message.fromJson(json);
    } catch (_) {
      if (kDebugMode) debugPrint('Skipping a malformed saved chat message.');
      return null;
    }
  }

  void _hydrateMessageJson(
    Map<String, dynamic> target,
    Map<String, dynamic> historyJson,
  ) {
    bool missingList(String key) {
      final value = target[key];
      return value is! List || value.isEmpty;
    }

    if (missingList('sources') && historyJson['sources'] is List) {
      target['sources'] = historyJson['sources'];
    }
    if (missingList('citations') && historyJson['citations'] is List) {
      target['citations'] = historyJson['citations'];
    }
    if (target['calculator_evidence'] == null &&
        target['content'] == historyJson['content'] &&
        historyJson['calculator_evidence'] is Map) {
      target['calculator_evidence'] = historyJson['calculator_evidence'];
    }
    if (missingList('statusHistory') && historyJson['statusHistory'] is List) {
      target['statusHistory'] = historyJson['statusHistory'];
    }
    if (missingList('status_history') &&
        historyJson['status_history'] is List) {
      target['status_history'] = historyJson['status_history'];
    }
  }

  @override
  Future<List<ChatTool>> fetchTools() async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/tools/');
    final response = await authClient.get(
      url,
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
    );

    if (response.statusCode == 200) {
      final decoded = utf8.decode(response.bodyBytes);
      final data = jsonDecode(decoded);
      if (data is! List) {
        throw const FormatException('GET /tools/: expected a JSON array');
      }
      return data
          .whereType<Map<String, dynamic>>()
          .map(ChatTool.fromJson)
          .where((tool) => tool.id.isNotEmpty)
          .toList();
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<List<ChatModel>> fetchModels() async {
    final webBaseUrl = await apiEnvironment.getWebBaseUrl();
    final url = Uri.parse('$webBaseUrl/api/models');
    final response = await authClient.get(
      url,
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
    );

    if (response.statusCode == 200) {
      final decoded = utf8.decode(response.bodyBytes);
      final data = jsonDecode(decoded);
      final modelsRaw = data is Map<String, dynamic> ? data['data'] : null;
      if (modelsRaw is! List) {
        throw const FormatException('GET /api/models: expected data array');
      }
      return modelsRaw
          .whereType<Map<String, dynamic>>()
          .map(ChatModel.fromJson)
          .where((model) => model.id.isNotEmpty)
          .toList();
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<ChatConfiguration> fetchChatConfiguration() async {
    final webBaseUrl = await apiEnvironment.getWebBaseUrl();
    final url = Uri.parse('$webBaseUrl/api/config');
    final token = kIsWeb ? null : await tokenProvider.getToken();
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Cookie': 'token=$token',
    };
    final response = await authClient.get(url, headers: headers);

    if (response.statusCode == 200) {
      return ChatConfiguration.fromJson(
        _decodeMapResponse(response, 'GET /api/config'),
      );
    }
    throw mapServerErrorToDomainException(response);
  }

  @override
  Future<List<ChatKnowledge>> fetchKnowledgeBases() async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/knowledge/');
    final response = await authClient.get(
      url,
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
    );

    if (response.statusCode == 200) {
      final decoded = utf8.decode(response.bodyBytes);
      final data = jsonDecode(decoded);
      if (data is! List) {
        throw const FormatException('GET /knowledge/: expected a JSON array');
      }
      return data
          .whereType<Map<String, dynamic>>()
          .map(ChatKnowledge.fromJson)
          .where((knowledge) => knowledge.id.isNotEmpty)
          .toList();
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<KnowledgeDocument> fetchKnowledgeDocument(String fileId) async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final id = Uri.encodeComponent(fileId);
    final response = await authClient.get(
      Uri.parse('$baseURL/files/$id/markdown'),
      headers: {'Accept': 'application/json'},
    );
    if (response.statusCode != 200) {
      throw mapServerErrorToDomainException(response);
    }
    return KnowledgeDocument.fromJson(
      _decodeMapResponse(response, 'GET /files/:id/markdown'),
    );
  }

  @override
  Future<String> fetchKnowledgeDocumentVersion(
    String fileId,
    int version,
  ) async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final id = Uri.encodeComponent(fileId);
    final response = await authClient.get(
      Uri.parse('$baseURL/files/$id/versions/$version'),
      headers: {'Accept': 'application/json'},
    );
    if (response.statusCode != 200) {
      throw mapServerErrorToDomainException(response);
    }
    final data =
        _decodeMapResponse(response, 'GET /files/:id/versions/:version');
    final content = data['content'];
    if (content is! String) {
      throw const FormatException('Document version has no text content.');
    }
    return content;
  }

  @override
  Future<Uint8List> fetchKnowledgeDocumentImage(
    String fileId,
    String name,
  ) async {
    if (name.isEmpty ||
        name == '.' ||
        name == '..' ||
        name.contains('/') ||
        name.contains('\\') ||
        name.contains('\u0000')) {
      throw ArgumentError.value(name, 'name', 'Invalid document image name');
    }
    final baseURL = await apiEnvironment.getBaseUrl();
    final id = Uri.encodeComponent(fileId);
    final imageName = Uri.encodeComponent(name);
    final request = http.Request(
      'GET',
      Uri.parse('$baseURL/files/$id/images/$imageName'),
    )..headers['Accept'] = 'image/*';
    final response = await authClient.send(request);
    if (response.statusCode != 200) {
      throw mapServerErrorToDomainException(
        await http.Response.fromStream(response),
      );
    }
    const maxImageBytes = 12 * 1024 * 1024;
    if (response.contentLength != null &&
        response.contentLength! > maxImageBytes) {
      throw const FormatException('Document image is too large to display.');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      if (bytes.length + chunk.length > maxImageBytes) {
        throw const FormatException('Document image is too large to display.');
      }
      bytes.add(chunk);
    }
    return bytes.takeBytes();
  }

  @override
  Future<List<ChatModel>> fetchWorkspaceModels() async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/models/');
    final response = await authClient.get(
      url,
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
    );

    if (response.statusCode == 200) {
      final decoded = utf8.decode(response.bodyBytes);
      final data = jsonDecode(decoded);
      if (data is! List) {
        throw const FormatException('GET /models/: expected a JSON array');
      }
      return data
          .whereType<Map<String, dynamic>>()
          .map(ChatModel.fromJson)
          .where((model) => model.id.isNotEmpty)
          .toList();
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<ChatModel> createModel(Map<String, dynamic> model) async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/models/create');
    final response = await authClient.post(
      url,
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(model),
    );

    if (response.statusCode == 200) {
      return ChatModel.fromJson(
          _decodeMapResponse(response, 'POST /models/create'));
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<ChatModel> updateModel(String id, Map<String, dynamic> model) async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/models/model/update')
        .replace(queryParameters: {'id': id});
    final response = await authClient.post(
      url,
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(model),
    );

    if (response.statusCode == 200) {
      return ChatModel.fromJson(
        _decodeMapResponse(response, 'POST /models/model/update'),
      );
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<ChatModel> toggleModel(String id) async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/models/model/toggle')
        .replace(queryParameters: {'id': id});
    final response = await authClient.post(
      url,
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
    );

    if (response.statusCode == 200) {
      return ChatModel.fromJson(
        _decodeMapResponse(response, 'POST /models/model/toggle'),
      );
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<void> deleteModel(String id) async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/models/model/delete')
        .replace(queryParameters: {'id': id});
    final response = await authClient.delete(
      url,
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
    );

    if (response.statusCode != 200) {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<List<ChatTool>> fetchToolList() async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/tools/list');
    final response = await authClient.get(
      url,
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
    );

    if (response.statusCode == 200) {
      final decoded = utf8.decode(response.bodyBytes);
      final data = jsonDecode(decoded);
      if (data is! List) {
        throw const FormatException('GET /tools/list: expected a JSON array');
      }
      return data
          .whereType<Map<String, dynamic>>()
          .map(ChatTool.fromJson)
          .where((tool) => tool.id.isNotEmpty)
          .toList();
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<ChatTool> createTool(Map<String, dynamic> tool) async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/tools/create');
    final response = await authClient.post(
      url,
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(tool),
    );

    if (response.statusCode == 200) {
      return ChatTool.fromJson(
          _decodeMapResponse(response, 'POST /tools/create'));
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<ChatTool> updateTool(String id, Map<String, dynamic> tool) async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/tools/id/$id/update');
    final response = await authClient.post(
      url,
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(tool),
    );

    if (response.statusCode == 200) {
      return ChatTool.fromJson(
        _decodeMapResponse(response, 'POST /tools/id/:id/update'),
      );
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<void> deleteTool(String id) async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/tools/id/$id/delete');
    final response = await authClient.delete(
      url,
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
    );

    if (response.statusCode != 200) {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<ChatFile> uploadChatFile({
    required String name,
    required int size,
    String? path,
    List<int>? bytes,
  }) async {
    if (size == 0) {
      throw Exception('Cannot upload an empty file.');
    }
    if ((path == null || path.isEmpty) && (bytes == null || bytes.isEmpty)) {
      throw Exception('No readable file data found.');
    }

    final sessionClient = await authClient.forCurrentSession();
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/files/');
    final request = http.MultipartRequest('POST', url)
      ..headers.addAll({
        'Accept': 'application/json',
      });

    if (path != null && path.isNotEmpty) {
      request.files.add(
        await http.MultipartFile.fromPath('file', path, filename: name),
      );
    } else {
      request.files.add(
        http.MultipartFile.fromBytes('file', bytes!, filename: name),
      );
    }

    final response = await sessionClient.send(request);
    final responseBody = await response.stream.bytesToString();

    if (response.statusCode == 200 || response.statusCode == 201) {
      final decoded = jsonDecode(responseBody);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Upload response was not a JSON object.');
      }
      final id = decoded['id']?.toString();
      if (id == null || id.isEmpty) {
        throw const FormatException('Upload response did not include file id.');
      }
      return ChatFile.fromUploadResponse(
        json: decoded,
        url: '$baseURL/files/$id',
      );
    }

    throw Exception(
        'File upload failed (${response.statusCode}): $responseBody');
  }

  @override
  Future<Chat> createChat(Message message) => _createChat(
        title: message.content,
        history: ChatHistory(messages: [message], currentId: message.id),
      );

  @override
  Future<Chat> createChatBranch(
    String title,
    List<Message> messages, {
    bool Function()? isActive,
  }) =>
      _createChat(
        title: title,
        history: ChatHistory.linear(messages),
        isActive: isActive,
      );

  Future<Chat> _createChat({
    required String title,
    required ChatHistory history,
    bool Function()? isActive,
  }) async {
    final messages = history.activeMessages;
    if (messages.isEmpty) throw ArgumentError('Chat history is empty.');
    final client = isActive == null
        ? authClient
        : await authClient.forCurrentSession(isActive: isActive);
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/chats/new');
    final response = await client.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'chat': {
          'id': "",
          'title': title,
          'models': _modelIdsForPersist(messages),
          'history': _historyJson(history),
          'messages': messages.map((message) => message.toJson()).toList(),
        }
      }),
    );
    if (response.statusCode == 200 ||
        response.statusCode == 201 ||
        response.statusCode == 204) {
      if (response.statusCode == 204 || response.bodyBytes.isEmpty) {
        throw const FormatException('POST /chats/new: missing chat response');
      }
      final decoded = utf8.decode(response.bodyBytes);
      final data = jsonDecode(decoded) as Map<String, dynamic>;
      final chat = Chat.fromJson(data);
      if (chat.id.isEmpty) {
        throw const FormatException('POST /chats/new: missing chat ID');
      }
      return chat;
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<void> deleteChat(Chat chat) async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/chats/${chat.id}');
    final response = await authClient.delete(
      url,
      headers: {'Content-Type': 'application/json'},
    );
    if (response.statusCode == 200 || response.statusCode == 204) {
      return;
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<Chat> updateChatTitle(Chat chat, String newTitle) async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/chats/${chat.id}');
    final response = await authClient.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'chat': {'title': newTitle}
      }),
    );
    if (response.statusCode == 200 || response.statusCode == 204) {
      if (response.statusCode == 204 || response.bodyBytes.isEmpty) {
        chat.title = newTitle;
        return chat;
      }
      final decoded = utf8.decode(response.bodyBytes);
      final data = jsonDecode(decoded) as Map<String, dynamic>;
      return Chat.fromJson(data);
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<Chat> togglePin(Chat chat) async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/chats/${chat.id}/pin');
    // Toggle: no body; server updates pinned state.
    final response = await authClient.post(
      url,
      headers: {'Content-Type': 'application/json'},
    );
    if (response.statusCode == 200 || response.statusCode == 204) {
      if (response.statusCode == 204 || response.bodyBytes.isEmpty) {
        return chat;
      }
      final decoded = utf8.decode(response.bodyBytes);
      final data = jsonDecode(decoded);
      if (data is Map<String, dynamic>) {
        return Chat.fromJson(data);
      }
      return chat;
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<Chat> updateChatFolder(Chat chat, String? folderId) async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/chats/${chat.id}/folder');
    final response = await authClient.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'folder_id': folderId}),
    );
    if (response.statusCode == 200 || response.statusCode == 204) {
      if (response.statusCode == 204 || response.bodyBytes.isEmpty) {
        chat.folderId = folderId;
        return chat;
      }
      final decoded = utf8.decode(response.bodyBytes);
      final data = jsonDecode(decoded);
      if (data is Map<String, dynamic>) {
        return Chat.fromJson(data);
      }
      chat.folderId = folderId;
      return chat;
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<Chat> archiveChat(Chat chat) async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/chats/${chat.id}/archive');
    final response = await authClient.post(
      url,
      headers: {'Content-Type': 'application/json'},
    );
    if (response.statusCode == 200 || response.statusCode == 204) {
      if (response.statusCode == 204 || response.bodyBytes.isEmpty) {
        return chat;
      }
      final decoded = utf8.decode(response.bodyBytes);
      final data = jsonDecode(decoded);
      if (data is Map<String, dynamic>) {
        return Chat.fromJson(data);
      }
      return chat;
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<String> shareChat(Chat chat) async {
    // Both IDs must form a single non-empty URL segment. Do not turn a
    // missing share ID into a link to the share root or another resource.
    String segment(Object? id) {
      if (id is! String ||
          id == '.' ||
          id == '..' ||
          !RegExp(r'^[a-zA-Z0-9._~-]+$').hasMatch(id)) {
        throw const FormatException('POST /chats/:id/share: invalid ID');
      }
      return id;
    }

    final chatId = segment(chat.id);
    final sessionClient = await authClient.forCurrentSession();
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/chats/$chatId/share');
    final response = await sessionClient.post(
      url,
      headers: {'Content-Type': 'application/json'},
    );
    if (response.statusCode == 204) {
      throw const FormatException('POST /chats/:id/share: missing share id');
    }
    if (response.statusCode != 200) {
      throw mapServerErrorToDomainException(response);
    }
    final data = _decodeMapResponse(response, 'POST /chats/:id/share');
    final shareId = segment(data['id']);
    final webBaseUrl = await apiEnvironment.getWebBaseUrl();
    return '$webBaseUrl/s/$shareId';
  }

  @override
  Stream<ChatStreamEvent> sendMessages(
    List<Message> messages,
    Chat chat,
    String id, {
    List<String> toolIds = const [],
    ChatModel? model,
  }) {
    final cancellation = _ChatResponseCancellation();
    StreamSubscription<ChatStreamEvent>? subscription;
    late final StreamController<ChatStreamEvent> controller;
    controller = StreamController<ChatStreamEvent>(
      onListen: () {
        subscription = _sendMessages(
          messages,
          chat,
          id,
          toolIds: toolIds,
          model: model,
          cancellation: cancellation,
        ).listen(
          controller.add,
          onError: controller.addError,
          onDone: () => unawaited(controller.close()),
        );
      },
      onPause: () => subscription?.pause(),
      onResume: () => subscription?.resume(),
      onCancel: () async {
        // An async* socket loop can wait for another event after cancellation.
        // Stop and close its transport first, then wait for generator cleanup.
        subscription?.resume();
        await cancellation.cancel();
        await subscription?.cancel();
      },
    );
    return controller.stream;
  }

  Stream<ChatStreamEvent> _sendMessages(
    List<Message> messages,
    Chat chat,
    String id, {
    required List<String> toolIds,
    required ChatModel? model,
    required _ChatResponseCancellation cancellation,
  }) async* {
    final accessToken = await tokenProvider.getToken();
    if (cancellation.requested) return;
    if (accessToken == null || accessToken.isEmpty) {
      throw Exception('No active chat session token found.');
    }

    final webBaseUrl = await apiEnvironment.getWebBaseUrl();
    final webBaseUri = Uri.parse(webBaseUrl);
    final url = Uri.parse('$webBaseUrl/api/chat/completions');
    final chatModel = model ?? ChatModel.fallback();
    final attachedFiles = _attachedFilesFromMessages(messages);
    ChatSocketSession? socketSession;
    if (cancellation.requested) return;

    if (toolIds.isNotEmpty) {
      socketSession = await _connectSocketSession(
        webBaseUri: webBaseUri,
        token: accessToken,
      );

      if (socketSession == null) {
        throw Exception(
          'Unable to connect to the chat socket required for tool execution.',
        );
      }
      if (cancellation.requested) {
        await socketSession.close();
        return;
      }
    }

    final body = {
      "model": chatModel.id,
      "stream": true,
      "chat_id": chat.id,
      "id": id,
      if (socketSession != null) "session_id": socketSession.sessionId,
      if (toolIds.isNotEmpty) "tool_ids": toolIds,
      if (attachedFiles.isNotEmpty) "files": attachedFiles,
      "model_item": chatModel.rawJson,
      'features': {
        'image_generation': false,
        'code_interpreter': false,
        'web_search': false
      },
      'messages': messages.map((message) {
        return {
          'role': message.role,
          'content': message.content,
        };
      }).toList()
    };
    final request = http.Request('POST', url)
      ..headers.addAll({
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $accessToken'
      })
      ..body = jsonEncode(body);

    if (kDebugMode) {
      debugPrint(
        'sendMessages request: url=$url model=${chatModel.id} '
        'toolIds=$toolIds messages=${messages.length} chatId=${chat.id} '
        'id=$id sessionId=${socketSession?.sessionId ?? ''}',
      );
    }

    final client = _streamClientFactory();
    String? backendTaskId;
    var backendTaskFinished = false;
    Future<void>? backendStop;
    Future<void> stopAndClose() async {
      if (backendTaskId != null && !backendTaskFinished) {
        backendStop ??= _stopBackendTask(webBaseUrl, backendTaskId);
        await backendStop;
      }
      if (socketSession != null) {
        await socketSession.close();
      } else {
        client.close();
      }
    }

    cancellation.stopAndClose = stopAndClose;
    try {
      final response = await client.send(request).timeout(
            _chatConnectionTimeout,
            onTimeout: () => throw TimeoutException(
              'Timed out while connecting to the chat service.',
            ),
          );
      if (kDebugMode) {
        debugPrint(
          'sendMessages response: status=${response.statusCode} '
          'contentType=${response.headers['content-type']}',
        );
      }

      final contentType = response.headers['content-type'] ?? '';
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final responseBody = await response.stream.bytesToString();
        if (kDebugMode) {
          debugPrint('sendMessages error body: $responseBody');
        }
        throw mapServerErrorToDomainException(
          http.Response(
            responseBody,
            response.statusCode,
            headers: response.headers,
            reasonPhrase: response.reasonPhrase,
            request: request,
          ),
        );
      }

      if (socketSession != null &&
          !contentType.contains('text/event-stream') &&
          !contentType.contains('application/x-ndjson')) {
        final responseBody = await response.stream
            .bytesToString()
            .timeout(_chatConnectionTimeout);
        if (kDebugMode) {
          debugPrint('sendMessages socket kickoff body: $responseBody');
        }
        backendTaskId = _taskIdFromKickoff(responseBody);
        if (cancellation.requested) return;

        yield* _eventsFromChatSocket(
          socketSession,
          chatId: chat.id,
          messageId: id,
          onTaskFinished: () => backendTaskFinished = true,
        );
        return;
      }

      await for (final line in response.stream
          .timeout(
            _chatInactivityTimeout,
            onTimeout: (sink) {
              sink
                ..addError(
                  TimeoutException(
                    'Timed out waiting for the next chat response event.',
                  ),
                )
                ..close();
            },
          )
          .transform(utf8.decoder)
          .transform(const LineSplitter())) {
        final jsonString = _jsonStringFromStreamLine(line);

        if (jsonString == null || jsonString.isEmpty) continue;

        if (jsonString == '[DONE]') return;

        final dynamic decoded;
        try {
          decoded = jsonDecode(jsonString);
        } catch (e) {
          if (kDebugMode) {
            debugPrint(
                'sendMessages ignored unparsable stream line: $jsonString');
          }
          continue;
        }

        if (decoded is! Map<String, dynamic>) {
          if (kDebugMode) {
            debugPrint(
                'sendMessages ignored non-object stream event: $decoded');
          }
          continue;
        }

        final event = _chatStreamEventFromJson(decoded);
        if (event != null) {
          if (kDebugMode) {
            final type = decoded['type']?.toString() ?? 'chat:completion';
            debugPrint(
              'sendMessages event: type=$type '
              'contentLength=${event.content.length} '
              'replace=${event.replacesContent} '
              'status=${event.status?.description ?? ''}',
            );
          }
          yield event;
        } else if (kDebugMode) {
          debugPrint('sendMessages ignored stream event: $decoded');
        }
      }
    } finally {
      client.close();
      // A socket-backed response runs independently on the server. Closing
      // the stream alone does not stop it, including a late kickoff response.
      await stopAndClose();
    }
  }

  List<Map<String, dynamic>> _attachedFilesFromMessages(
      List<Message> messages) {
    final filesById = <String, ChatFile>{};
    for (final message in messages) {
      for (final file in message.files) {
        final key = file.id.isNotEmpty ? file.id : file.url;
        if (key.isNotEmpty) {
          filesById[key] = file;
        }
      }
    }
    return filesById.values.map((file) => file.toJson()).toList();
  }

  String? _taskIdFromKickoff(String responseBody) {
    if (responseBody.trim().isEmpty) return null;

    try {
      final decoded = jsonDecode(responseBody);
      if (decoded is Map<String, dynamic>) {
        final error = decoded['error'];
        if (error != null) {
          throw Exception(error.toString());
        }
        if (decoded['status'] == false) {
          throw Exception(responseBody);
        }
        final taskId = decoded['task_id'];
        if (taskId is String && taskId.isNotEmpty) return taskId;
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  Future<void> _stopBackendTask(String webBaseUrl, String taskId) async {
    try {
      final response = await authClient
          .post(
            Uri.parse(
                '$webBaseUrl/api/tasks/stop/${Uri.encodeComponent(taskId)}'),
          )
          .timeout(_chatConnectionTimeout);
      // A task that finished between Stop and this request is already gone.
      if (response.statusCode != 200 && response.statusCode != 404) {
        throw mapServerErrorToDomainException(response);
      }
    } catch (_) {
      // Cleanup must still close the socket and preserve the partial response.
      if (kDebugMode) debugPrint('Unable to stop the backend chat task.');
    }
  }

  Stream<ChatStreamEvent> _eventsFromChatSocket(
    ChatSocketSession socketSession, {
    required String chatId,
    required String messageId,
    required VoidCallback onTaskFinished,
  }) async* {
    var sawContent = false;

    await for (final envelope in socketSession.events.timeout(
      _chatInactivityTimeout,
      onTimeout: (sink) {
        sink.addError(
          TimeoutException('Timed out waiting for chat socket response.'),
        );
      },
    )) {
      if (!_isSocketEventForMessage(envelope, chatId, messageId)) {
        continue;
      }

      final data = envelope['data'];
      if (data is! Map<String, dynamic>) {
        if (kDebugMode) {
          debugPrint('sendMessages ignored socket event payload: $envelope');
        }
        continue;
      }

      if (data['type'] == 'task-cancelled') {
        onTaskFinished();
        yield const ChatStreamEvent(cancelled: true);
        return;
      }
      final taskFinished = _isDoneChatCompletion(data);
      if (taskFinished) onTaskFinished();
      final event = _chatStreamEventFromJson(data);
      if (event != null) {
        sawContent = sawContent ||
            event.hasContent ||
            event.error != null ||
            event.quotaError != null;
        if (kDebugMode) {
          final type = data['type']?.toString() ?? 'chat:completion';
          debugPrint(
            'sendMessages socket event: type=$type '
            'contentLength=${event.content.length} '
            'replace=${event.replacesContent} '
            'status=${event.status?.description ?? ''} '
            'error=${event.error ?? ''}',
          );
        }
        yield event;
      } else if (kDebugMode) {
        debugPrint('sendMessages ignored socket event: $data');
      }

      if (taskFinished) {
        if (!sawContent && kDebugMode) {
          debugPrint('sendMessages socket completed without content.');
        }
        return;
      }
    }
  }

  bool _isSocketEventForMessage(
    Map<String, dynamic> envelope,
    String chatId,
    String messageId,
  ) {
    return envelope['chat_id']?.toString() == chatId &&
        envelope['message_id']?.toString() == messageId;
  }

  bool _isDoneChatCompletion(Map<String, dynamic> data) {
    final type = data['type']?.toString();
    final eventData = data['data'];
    if (type == 'chat:completion' && eventData is Map<String, dynamic>) {
      return eventData['done'] == true;
    }
    return data['done'] == true;
  }

  String? _jsonStringFromStreamLine(String line) {
    final trimmedLine = line.trim();
    if (trimmedLine.isEmpty) return null;

    if (trimmedLine.startsWith('data:')) {
      return trimmedLine.replaceFirst(RegExp(r'^data:\s*'), '').trim();
    }

    if (trimmedLine.startsWith('{') || trimmedLine.startsWith('[')) {
      return trimmedLine;
    }

    if (kDebugMode) {
      debugPrint('sendMessages ignored non-data stream line: $trimmedLine');
    }
    return null;
  }

  @override
  Future<void> completeSendMessages(
      List<Message> messages, Chat chat, String id) async {
    final webBaseUrl = await apiEnvironment.getWebBaseUrl();
    final url = Uri.parse('$webBaseUrl/api/chat/completed');
    final modelItem = _completedModelItemFromMessages(messages);
    final response = await authClient.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'chat_id': chat.id,
        'id': id,
        'model': modelItem['id'] ?? ChatModel.defaultModelId,
        'messages': messages.map((m) => m.toCompletedJson()).toList(),
        'model_item': modelItem,
      }),
    );

    if (response.statusCode == 200 || response.statusCode == 204) {
      return;
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  ChatStreamEvent? _chatStreamEventFromJson(Map<String, dynamic> data) {
    final type = data['type']?.toString();
    final eventData = data['data'];

    if (type == 'status' && eventData is Map<String, dynamic>) {
      return ChatStreamEvent(status: ToolStatus.fromJson(eventData));
    }
    if ((type == 'source' || type == 'citation') && eventData != null) {
      final sources = ChatSource.listFromPayload(eventData);
      return sources.isEmpty ? null : ChatStreamEvent(sources: sources);
    }
    if ((type == 'chat:message:delta' || type == 'message') &&
        eventData is Map<String, dynamic>) {
      final content = eventData['content']?.toString() ?? '';
      return content.isEmpty ? null : ChatStreamEvent(content: content);
    }
    if ((type == 'chat:message' || type == 'replace') &&
        eventData is Map<String, dynamic>) {
      final content = eventData['content']?.toString() ?? '';
      return content.isEmpty
          ? null
          : ChatStreamEvent(content: content, replacesContent: true);
    }
    if (type == 'chat:completion' && eventData is Map<String, dynamic>) {
      return _chatCompletionEventFromJson(eventData);
    }
    if (type == 'token:limit') {
      final quota = ChatQuotaException.fromPayload(eventData);
      return quota == null ? null : ChatStreamEvent(quotaNotice: quota);
    }

    return _chatCompletionEventFromJson(data);
  }

  ChatStreamEvent? _chatCompletionEventFromJson(Map<String, dynamic> data) {
    final error = data['error'];
    if (error != null) {
      final quota = ChatQuotaException.fromPayload(error);
      if (quota != null) {
        final content = data['content'];
        return ChatStreamEvent(
          quotaError: quota,
          content: content is String ? content : '',
          replacesContent: true,
        );
      }
      return ChatStreamEvent(error: error.toString());
    }

    final sources = ChatSource.merge(
      ChatSource.listFromPayload(data['sources']),
      ChatSource.listFromPayload(data['citations']),
    );

    final content = data['content'];
    if (content is String && content.isNotEmpty) {
      return ChatStreamEvent(
        content: content,
        replacesContent: true,
        sources: sources,
      );
    }

    final messageDelta = MessageDeltaDTO.fromJson(data);
    final deltaContent = messageDelta.choice.delta.content;
    if (deltaContent != null && deltaContent.isNotEmpty) {
      return ChatStreamEvent(content: deltaContent, sources: sources);
    }

    final choices = data['choices'];
    if (choices is List && choices.isNotEmpty) {
      final first = choices.first;
      if (first is Map<String, dynamic>) {
        final message = first['message'];
        if (message is Map<String, dynamic>) {
          final messageContent = message['content'];
          if (messageContent is String && messageContent.isNotEmpty) {
            return ChatStreamEvent(
              content: messageContent,
              sources: sources,
            );
          }
        }
      }
    }

    if (sources.isNotEmpty) {
      return ChatStreamEvent(sources: sources);
    }

    return null;
  }

  Map<String, dynamic> _completedModelItemFromMessages(List<Message> messages) {
    for (final message in messages.reversed) {
      if (message.role == 'assistant' && message.model.isNotEmpty) {
        return ChatModel.fallback(
          id: message.model,
          name: message.modelName.isNotEmpty
              ? message.modelName
              : ChatModel.defaultModelName,
        ).rawJson;
      }
    }
    return ChatModel.fallback().rawJson;
  }

  List<String> _modelIdsForPersist(List<Message> messages) {
    for (final message in messages.reversed) {
      if (message.model.isNotEmpty) {
        return [message.model];
      }
    }
    return const [ChatModel.defaultModelId];
  }

  @override
  Future<void> persistMessages(List<Message> messages, Chat chat) =>
      persistChatHistory(ChatHistory.linear(messages), chat);

  Map<String, dynamic> _historyJson(ChatHistory history) => {
        'currentId': history.currentId,
        'messages': history.messagesById.map(
          (id, message) => MapEntry(id, message.toJson()),
        ),
        if (history.preferredChildren.isNotEmpty)
          'preferredChildren': history.preferredChildren,
      };

  @override
  Future<void> persistChatHistory(
    ChatHistory history,
    Chat chat, {
    bool Function()? isActive,
  }) async {
    final messages = history.activeMessages;
    final client = isActive == null
        ? authClient
        : await authClient.forCurrentSession(isActive: isActive);
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/chats/${chat.id}');
    final response = await client.post(url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'chat': {
            'id': chat.id,
            'title': chat.title,
            'models': [_modelIdsForPersist(messages)],
            'files': [],
            'params': {},
            'history': _historyJson(history),
            'messages': messages.map((m) => m.toJson()).toList(),
            'timestamp': DateTime.now().microsecondsSinceEpoch
          },
          'created_at': chat.createdAt,
          'updated_at': chat.updatedAt,
          'dismissed_at': null
        }));

    if (response.statusCode == 200 || response.statusCode == 204) {
      return;
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<void> updateChatMessage(Message message, Chat chat) async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/chats/${chat.id}/messages/${message.id}');
    final response = await authClient.post(url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'content': message.content}));

    if (response.statusCode == 200 || response.statusCode == 204) {
      return;
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<Map<String, dynamic>> fetchChatSnapshot(String chatId) async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/chats/$chatId');
    final response = await authClient.get(
      url,
      headers: {'Content-Type': 'application/json'},
    );

    if (response.statusCode == 200) {
      final decoded = utf8.decode(response.bodyBytes);
      final data = jsonDecode(decoded);
      if (data is Map<String, dynamic>) {
        return data;
      }
      throw const FormatException('Unexpected chat snapshot format');
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<FeedbackResponse> createFeedback(
      Map<String, dynamic> feedbackForm) async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/evaluations/feedback');
    final response = await authClient.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(feedbackForm),
    );

    if (response.statusCode == 200 ||
        response.statusCode == 201 ||
        response.statusCode == 204) {
      if (response.bodyBytes.isEmpty) {
        throw Exception('Feedback create returned empty body.');
      }
      final decoded = utf8.decode(response.bodyBytes);
      final data = jsonDecode(decoded);
      if (data is Map<String, dynamic>) {
        return FeedbackResponse.fromJson(data);
      }
      throw const FormatException('Unexpected feedback format');
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }

  @override
  Future<FeedbackResponse> updateFeedback(
      String feedbackId, Map<String, dynamic> feedbackForm) async {
    final baseURL = await apiEnvironment.getBaseUrl();
    final url = Uri.parse('$baseURL/evaluations/feedback/$feedbackId');
    final response = await authClient.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(feedbackForm),
    );

    if (response.statusCode == 200 ||
        response.statusCode == 201 ||
        response.statusCode == 204) {
      if (response.bodyBytes.isEmpty) {
        throw Exception('Feedback update returned empty body.');
      }
      final decoded = utf8.decode(response.bodyBytes);
      final data = jsonDecode(decoded);
      if (data is Map<String, dynamic>) {
        return FeedbackResponse.fromJson(data);
      }
      throw const FormatException('Unexpected feedback format');
    } else {
      throw mapServerErrorToDomainException(response);
    }
  }
}
