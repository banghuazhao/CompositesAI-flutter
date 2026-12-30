import 'dart:convert';

import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_history.dart';
import 'package:flutter/foundation.dart';

import 'chat_export.dart';

export 'chat_export.dart' show ChatExportFontUnavailable;

enum ChatExportFormat {
  markdown('md', 'text/markdown'),
  text('txt', 'text/plain'),
  pdf('pdf', 'application/pdf'),
  json('json', 'application/json');

  const ChatExportFormat(this.extension, this.mimeType);

  final String extension;
  final String mimeType;
}

class ChatExportEntry {
  const ChatExportEntry({
    required this.chat,
    required this.history,
    this.folder,
    this.labels = const [],
    this.pinned = false,
    this.favorite = false,
    this.archived = false,
  });

  final Chat chat;
  final ChatHistory history;
  final String? folder;
  final List<String> labels;
  final bool pinned;
  final bool favorite;
  final bool archived;

  int get activeCount =>
      history.activeMessages.where(ChatExport.isVisible).length;
  int get backupCount =>
      history.messagesById.values.where(ChatExport.isVisible).length;

  // Keep metadata and turn fields explicit. The wire models also contain
  // private feedback, processing details, file URLs and upload payloads.
  Map<String, Object?> _backup() {
    final messages = history.messagesById;
    final visible = {
      for (final message in messages.values)
        if (ChatExport.isVisible(message)) message.id: message,
    };

    // A tool turn can sit between two public turns. Reconnect the latter,
    // without leaking references to the omitted nodes or changing live data.
    String? nearest(String? id, String? Function(String) next) {
      final visited = <String>{};
      while (id != null && visited.add(id)) {
        if (visible.containsKey(id)) return id;
        if (!messages.containsKey(id)) break;
        id = next(id);
      }
      return null;
    }

    final parentOf = <String, String?>{};
    final children = <String, Set<String>>{};
    for (final message in visible.values) {
      final parent = nearest(message.parentId, (id) => messages[id]?.parentId);
      parentOf[message.id] = parent;
      if (parent != null) (children[parent] ??= {}).add(message.id);
    }
    final preferred = <String, String>{};
    for (final parent in children.keys) {
      final child = nearest(
        history.preferredChildren[parent],
        (id) => history.preferredChildren[id],
      );
      if (child != null && parentOf[child] == parent) preferred[parent] = child;
    }
    final activePath = [
      for (final message in history.activeMessages)
        if (visible.containsKey(message.id)) message.id,
    ];
    return {
      'id': chat.id,
      'title': chat.title,
      'createdAt': chat.createdAt,
      'updatedAt': chat.updatedAt,
      'folderId': chat.folderId,
      'folder': folder,
      'labels': labels,
      'pinned': pinned,
      'favorite': favorite,
      'archived': archived,
      'history': {
        'currentId': activePath.lastOrNull,
        'activePath': activePath,
        'preferredChildren': preferred,
        'messages': {
          for (final message in visible.values)
            message.id: {
              'id': message.id,
              'role': message.role,
              if (message.role == 'assistant' &&
                  message.modelName.trim().isNotEmpty)
                'modelName': message.modelName,
              'content': ChatExport.content(message),
              'timestamp': message.timestamp,
              'parentId': parentOf[message.id],
              'childrenIds': {
                for (final child in message.childrenIds)
                  if (parentOf[child] == message.id) child,
                ...?children[message.id],
              }.toList(),
              'attachments': ChatExport.attachmentNames(message),
            },
        },
      },
    };
  }
}

enum ChatBackupScope { selection, activeHistory, historyWithArchive }

/// One portable file per export, even for a multi-selection.
class ChatExportBundle {
  ChatExportBundle(
    List<ChatExportEntry> entries, {
    DateTime? exportedAt,
    this.language = 'en',
    this.scope = ChatBackupScope.selection,
    this.skippedChats = 0,
  })  : entries = List.unmodifiable(entries),
        exportedAt = exportedAt ?? DateTime.now();

  final List<ChatExportEntry> entries;
  final DateTime exportedAt;
  final String language;
  final ChatBackupScope scope;
  final int skippedChats;

  // Keep large transcript and graph encoding off the UI isolate on native
  // platforms. Small selections avoid the startup and transfer overhead.
  bool get _large {
    if (entries.length >= 20) return true;
    var length = 0;
    for (final entry in entries) {
      for (final turn in entry.history.messagesById.values) {
        length += turn.content.length;
        if (length >= 128 * 1024) return true;
      }
    }
    return false;
  }

  static Uint8List _encode((ChatExportBundle, ChatExportFormat) input) =>
      utf8.encode(input.$1.text(input.$2));

  Future<Uint8List> build(ChatExportFormat format) async {
    if (format != ChatExportFormat.pdf) {
      final input = (this, format);
      if (_large) return compute(_encode, input, debugLabel: 'chat-export');
      return _encode(input);
    }
    return ChatExport.toPdfDocuments(
      conversations: [
        for (final entry in entries)
          (title: entry.chat.title, messages: entry.history.activeMessages),
      ],
      exportedAt: exportedAt,
      language: language,
    );
  }

  String text(ChatExportFormat format) {
    if (format == ChatExportFormat.pdf) {
      throw ArgumentError.value(format, 'format', 'Use build for PDF files');
    }
    if (format == ChatExportFormat.json) {
      return const JsonEncoder.withIndent('  ').convert({
        'format': 'compositesai.chat-history',
        'version': 1,
        'exportedAt': exportedAt.toUtc().toIso8601String(),
        'scope': scope.name,
        'exportedChats': entries.length,
        'skippedChats': skippedChats,
        'chats': [for (final entry in entries) entry._backup()],
      });
    }
    final markdown = format == ChatExportFormat.markdown;
    return entries
        .map((entry) => ChatExport.toText(
              title: entry.chat.title,
              messages: entry.history.activeMessages,
              exportedAt: exportedAt,
              language: language,
              markdown: markdown,
            ))
        .join(markdown ? '\n---\n\n' : '\n────────────────────\n\n');
  }
}
