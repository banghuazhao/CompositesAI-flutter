import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

/// Shares generated files (Markdown, CSV, PDF) through the platform share
/// sheet. On the web this falls back to a download when sharing files is not
/// supported by the browser.
class FileShare {
  const FileShare._();

  static Future<ShareResult> shareText(
    BuildContext context, {
    required String text,
    required String fileName,
    required String mimeType,
    String? subject,
  }) {
    return shareBytes(
      context,
      bytes: Uint8List.fromList(utf8.encode(text)),
      fileName: fileName,
      mimeType: mimeType,
      subject: subject,
    );
  }

  static Future<ShareResult> shareBytes(
    BuildContext context, {
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
    String? subject,
  }) {
    return SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: mimeType, name: fileName)],
        fileNameOverrides: [fileName],
        subject: subject,
        sharePositionOrigin: shareOrigin(context),
        downloadFallbackEnabled: true,
      ),
    );
  }

  /// Turns free text (a chat title, a calculator name) into a safe file name.
  static String safeFileName(String name, String extension) {
    final cleaned = name
        .replaceAll(
          RegExp(
            r'[\\/:*?"<>|\x00-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069\ud800-\udfff]',
            unicode: true,
          ),
          '',
        )
        .replaceAll(RegExp(r'\.{2,}'), '.')
        .replaceFirst(RegExp(r'^[.\s]+'), '')
        .trimRight()
        .replaceAll(RegExp(r'\s+'), '_');
    // Keep complete grapheme clusters, allowing space for the extension on
    // filesystems that limit a single component to 255 UTF-8 bytes.
    final buffer = StringBuffer();
    var remaining = 240;
    for (final cluster in cleaned.characters.take(80)) {
      remaining -= utf8.encode(cluster).length;
      if (remaining < 0) break;
      buffer.write(cluster);
    }
    var base = buffer.toString().replaceFirst(RegExp(r'\.+$'), '');
    if (base.isEmpty) base = 'CompositesAI';
    final reserved = RegExp(
      r'^(con|prn|aux|nul|com[1-9¹²³]|lpt[1-9¹²³])(\.|$)',
      caseSensitive: false,
    );
    if (reserved.hasMatch(base)) base = '_$base';
    final suffix =
        RegExp(r'^[a-zA-Z0-9]{1,12}$').hasMatch(extension) ? extension : 'bin';
    return '$base.$suffix';
  }

  /// iPad requires an anchor rectangle for the share popover.
  static Rect? shareOrigin(BuildContext context) {
    final size = MediaQuery.maybeSizeOf(context);
    final box = context.findRenderObject();
    if (box is RenderBox && box.hasSize) {
      final rect = box.localToGlobal(Offset.zero) & box.size;
      final visible = size == null ? rect : rect.intersect(Offset.zero & size);
      if (visible.isFinite && !visible.isEmpty) return visible;
    }
    if (size == null || size.isEmpty) return null;
    return Rect.fromLTWH(0, 0, size.width, size.height / 2);
  }
}
