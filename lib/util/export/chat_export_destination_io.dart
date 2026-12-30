import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

Future<bool> saveFile({
  required Uint8List bytes,
  required String fileName,
  required bool Function() isCurrent,
}) async {
  final ios = defaultTargetPlatform == TargetPlatform.iOS;
  final mobile = ios || defaultTargetPlatform == TargetPlatform.android;
  final extension = fileName.split('.').last;
  final staging = ios ? await _reserveStagingFile(fileName, extension) : null;
  String? path;
  try {
    if (!isCurrent()) return false;
    path = await FilePicker.saveFile(
      fileName: staging?.uri.pathSegments.last ?? fileName,
      type: FileType.custom,
      allowedExtensions: [extension],
      lockParentWindow: true,
      // Mobile handles the write inside the native document picker. On
      // desktop request just the path so we can recheck the active account.
      bytes: mobile ? bytes : null,
    );
    if (path == null || path.isEmpty || !isCurrent()) return false;
    if (!mobile) await File(path).writeAsBytes(bytes, flush: true);
    return true;
  } finally {
    if (staging != null && staging.path != path) {
      await _clearStagingFile(staging, path, bytes);
    }
  }
}

// file_picker 11 on iOS replaces Documents/<fileName> before opening the
// export picker, and leaves that copy behind even if the user cancels.
Future<File> _reserveStagingFile(String fileName, String extension) async {
  final documents = await getApplicationDocumentsDirectory();
  try {
    return await File('${documents.path}/$fileName').create(exclusive: true);
  } on PathExistsException {
    final fallback = 'CompositesAI-${const Uuid().v4()}.$extension';
    return File('${documents.path}/$fallback').create(exclusive: true);
  }
}

Future<void> _clearStagingFile(
    File staging, String? path, Uint8List bytes) async {
  final type = await FileSystemEntity.type(staging.path, followLinks: false);
  if (type != FileSystemEntityType.file) return;
  if (path != null &&
      await File(path).exists() &&
      await FileSystemEntity.identical(staging.path, path)) {
    return;
  }
  // Leave a replacement file alone if the native picker or another writer
  // used the path for something other than our reservation or export.
  final stat = await staging.stat();
  if (stat.size != 0) {
    if (stat.size != bytes.length) return;
    var offset = 0;
    await for (final chunk in staging.openRead()) {
      final end = offset + chunk.length;
      if (end > bytes.length ||
          !listEquals(chunk, Uint8List.sublistView(bytes, offset, end))) {
        return;
      }
      offset = end;
    }
    if (offset != bytes.length) return;
  }
  if ((await staging.stat()).changed != stat.changed) return;
  await staging.delete();
}
