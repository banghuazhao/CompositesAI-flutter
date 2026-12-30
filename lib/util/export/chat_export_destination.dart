import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

import 'chat_export_destination_io.dart'
    if (dart.library.js_interop) 'chat_export_destination_web.dart' as platform;
import 'file_share.dart';

/// Share sheets can close without reporting which action was taken.
enum ChatExportOutcome { success, cancelled, unavailable }

class ChatExportDestination {
  const ChatExportDestination();

  /// On the web, success means a browser download has been requested.
  Future<ChatExportOutcome> save({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
    required bool Function() isCurrent,
  }) async {
    if (!isCurrent()) return ChatExportOutcome.cancelled;
    if (bytes.isEmpty) throw ArgumentError('Empty export');
    final saved = await platform.saveFile(
      bytes: bytes,
      fileName: _safeName(fileName),
      isCurrent: isCurrent,
    );
    return saved ? ChatExportOutcome.success : ChatExportOutcome.cancelled;
  }

  Future<ChatExportOutcome> share(
    BuildContext context, {
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
  }) async {
    if (bytes.isEmpty) throw ArgumentError('Empty export');
    return _share(() => FileShare.shareBytes(
          context,
          bytes: bytes,
          fileName: _safeName(fileName),
          mimeType: mimeType,
        ));
  }

  Future<ChatExportOutcome> shareLink(BuildContext context, String link) {
    return _share(() => SharePlus.instance.share(ShareParams(
          text: link,
          sharePositionOrigin: FileShare.shareOrigin(context),
        )));
  }

  Future<void> copy(String text) =>
      Clipboard.setData(ClipboardData(text: text));

  static Future<ChatExportOutcome> _share(
    Future<ShareResult> Function() open,
  ) async {
    try {
      final result = await open();
      return switch (result.status) {
        ShareResultStatus.success => ChatExportOutcome.success,
        ShareResultStatus.dismissed => ChatExportOutcome.cancelled,
        ShareResultStatus.unavailable => ChatExportOutcome.unavailable,
      };
    } on UnimplementedError {
      // File sharing is unsupported on Linux and older Windows versions.
      return ChatExportOutcome.unavailable;
    }
  }

  static String _safeName(String fileName) {
    final dot = fileName.lastIndexOf('.');
    if (dot < 0) return FileShare.safeFileName(fileName, 'bin');
    return FileShare.safeFileName(
      fileName.substring(0, dot),
      fileName.substring(dot + 1),
    );
  }
}
