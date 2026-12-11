import 'package:uuid/uuid.dart';

import 'chat_calculator_quantity.dart';
import 'chat_file.dart';
import 'chat_model.dart';
import 'chat_quota.dart';
import 'chat_source.dart';
import 'chat_stream_event.dart';

class Message {
  final String id;
  final String role;
  String content;
  int timestamp;
  List<String> childrenIds = [];
  String? parentId;
  List<String> models = [];
  String model;
  String modelName;
  int thinkingElapsed = 0;
  bool isDone = false;
  List<ToolStatus> statusHistory = [];
  List<ChatSource> sources = [];
  List<ChatFile> files = [];
  final List<ChatCalculatorQuantity> _calculatorQuantities;
  final String _calculatorContent;
  ChatQuotaException? quotaError;
  // Client-side cache for evaluation update.
  // Filled after first POST /evaluations/feedback returns FeedbackModel.id.
  String? feedbackId;
  int? feedbackRating;
  int? feedbackDetailsRating;
  List<String> feedbackReasons = [];
  String? feedbackComment;

  Message(
      {required this.role,
      this.content = '',
      this.parentId,
      this.childrenIds = const [],
      List<ChatFile> files = const [],
      List<ToolStatus> statusHistory = const [],
      List<ChatSource> sources = const [],
      List<ChatCalculatorQuantity> calculatorQuantities = const []})
      : id = const Uuid().v4(),
        timestamp = DateTime.now().microsecondsSinceEpoch ~/ 1000,
        statusHistory = List<ToolStatus>.from(statusHistory),
        sources = List<ChatSource>.from(sources),
        files = List<ChatFile>.from(files),
        _calculatorContent = content,
        _calculatorQuantities =
            role == 'user' ? List.unmodifiable(calculatorQuantities) : const [],
        models = [ChatModel.defaultModelId],
        model = ChatModel.defaultModelId,
        modelName = role == 'assistant' ? ChatModel.defaultModelName : '';

  Message.fromJson(Map<String, dynamic> json)
      : id = json['id'] ?? '',
        role = json['role'] ?? 'user',
        content = json['content'] ?? '',
        timestamp = json['timestamp'] ?? 0,
        childrenIds = List<String>.from(json['childrenIds'] ?? []),
        parentId = json['parentId'],
        modelName = json['modelName'] ?? '',
        models = List<String>.from(json['models'] ?? []),
        model = json['model'] ?? '',
        thinkingElapsed = json['thinking_elapsed'] ?? 0,
        isDone = json['done'] ?? false,
        quotaError = ChatQuotaException.fromPayload(json['error']),
        files = _parseFiles(json),
        statusHistory = _parseStatusHistory(json),
        sources = _parseSources(json),
        _calculatorContent = json['content'] ?? '',
        _calculatorQuantities = _parseCalculatorEvidence(json),
        feedbackId = json['feedbackId'] ?? json['feedback_id'],
        feedbackRating = json['feedbackRating'] ?? json['feedback_rating'],
        feedbackDetailsRating =
            json['feedbackDetailsRating'] ?? json['feedback_details_rating'],
        feedbackReasons =
            List<String>.from(json['feedbackReasons'] ?? const []),
        feedbackComment = json['feedbackComment'] ?? json['feedback_comment'];

  List<ChatCalculatorQuantity> get calculatorQuantities =>
      content == _calculatorContent ? _calculatorQuantities : const [];

  // Method for converting a Message instance to JSON format
  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = <String, dynamic>{};
    data['id'] = id;
    data['role'] = role;
    data['content'] = content;
    data['timestamp'] = timestamp;
    data['childrenIds'] = childrenIds;
    data['parentId'] = parentId;
    if (files.isNotEmpty) {
      data['files'] = files.map((file) => file.toJson()).toList();
    }

    if (role == 'assistant') {
      data['model'] = model;
      data['modelName'] = modelName;
      data['userContext'] = null;
      data['modelIdx'] = 0;
      if (isDone) {
        data['done'] = true;
      }
      if (quotaError != null) {
        data['error'] = quotaError!.toJson();
      }
      data['thinking_elapsed'] = thinkingElapsed;
      if (statusHistory.isNotEmpty) {
        data['statusHistory'] =
            statusHistory.map((status) => status.toJson()).toList();
      }
      if (sources.isNotEmpty) {
        data['sources'] = sources.map((source) => source.toJson()).toList();
      }
      if (feedbackId != null) {
        data['feedbackId'] = feedbackId;
      }
      if (feedbackRating != null) {
        data['feedbackRating'] = feedbackRating;
      }
      if (feedbackDetailsRating != null) {
        data['feedbackDetailsRating'] = feedbackDetailsRating;
      }
      if (feedbackReasons.isNotEmpty) {
        data['feedbackReasons'] = feedbackReasons;
      }
      if (feedbackComment != null && feedbackComment!.trim().isNotEmpty) {
        data['feedbackComment'] = feedbackComment;
      }
    } else {
      data['models'] = models;
      final quantities = calculatorQuantities;
      if (quantities.isNotEmpty) {
        data['calculator_evidence'] = {
          'content_id': _calculatorContentId(content),
          'quantities': quantities.map((entry) => entry.toJson()).toList(),
        };
      }
    }
    return data;
  }

  Map<String, dynamic> toCompletedJson() {
    final Map<String, dynamic> data = <String, dynamic>{};
    data['id'] = id;
    data['role'] = role;
    data['content'] = content;
    data['timestamp'] = timestamp;
    if (files.isNotEmpty) {
      data['files'] = files.map((file) => file.toJson()).toList();
    }
    return data;
  }

  Map<String, dynamic> toHistoryJson() {
    final Map<String, dynamic> data = <String, dynamic>{};
    data[id] = toJson();
    return data;
  }

  static List<ChatCalculatorQuantity> _parseCalculatorEvidence(
      Map<String, dynamic> json) {
    final evidence = json['calculator_evidence'];
    final content = json['content'];
    if (json['role'] != 'user' ||
        evidence is! Map ||
        content is! String ||
        evidence['content_id'] is! String ||
        evidence['content_id'] != _calculatorContentId(content)) {
      return const [];
    }
    return ChatCalculatorQuantity.listFromJson(evidence['quantities']);
  }

  // Keep saved outputs tied to the submitted prompt, including after a reload.
  static String _calculatorContentId(String content) =>
      const Uuid().v5(Namespace.oid.value, 'calculator evidence\n$content');

  static List<ToolStatus> _parseStatusHistory(Map<String, dynamic> json) {
    final rawStatuses = json['statusHistory'] ?? json['status_history'];
    final rawStatus = json['status'];
    final statuses = <ToolStatus>[];

    if (rawStatuses is List) {
      for (final raw in rawStatuses) {
        if (raw is Map<String, dynamic>) {
          statuses.add(ToolStatus.fromJson(raw));
        } else if (raw is Map) {
          statuses.add(ToolStatus.fromJson(Map<String, dynamic>.from(raw)));
        }
      }
    }
    if (rawStatus is Map<String, dynamic>) {
      statuses.add(ToolStatus.fromJson(rawStatus));
    } else if (rawStatus is Map) {
      statuses.add(ToolStatus.fromJson(Map<String, dynamic>.from(rawStatus)));
    }

    return statuses;
  }

  static List<ChatSource> _parseSources(Map<String, dynamic> json) {
    final fromSources = ChatSource.listFromPayload(json['sources']);
    final fromCitations = ChatSource.listFromPayload(json['citations']);
    return ChatSource.merge(fromSources, fromCitations);
  }

  static List<ChatFile> _parseFiles(Map<String, dynamic> json) {
    final rawFiles = json['files'];
    if (rawFiles is! List) return <ChatFile>[];

    return rawFiles
        .whereType<Map>()
        .map((raw) => ChatFile.fromJson(Map<String, dynamic>.from(raw)))
        .where((file) => file.id.isNotEmpty || file.url.isNotEmpty)
        .toList();
  }
}
