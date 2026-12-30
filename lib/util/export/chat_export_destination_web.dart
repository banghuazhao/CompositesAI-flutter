import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

Future<bool> saveFile({
  required Uint8List bytes,
  required String fileName,
  required bool Function() isCurrent,
}) async {
  if (!isCurrent()) return false;
  // file_picker uses a Blob download on the web and always returns null.
  await FilePicker.saveFile(fileName: fileName, bytes: bytes);
  return true;
}
