import 'dart:async';

import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat_file.dart';
import 'package:domain/common/domain_exceptions.dart';
import 'package:file_picker/src/platform/file_picker_method_channel.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:swiftcomp/presentation/chat/controllers/chat_attachment_controller.dart';
import 'package:swiftcomp/presentation/chat/model/chat_error.dart';

class _Uploads extends Fake implements ChatUseCase {
  final calls = <({String name, String? path, List<int>? bytes})>[];
  late Future<ChatFile> Function() perform;

  @override
  Future<ChatFile> uploadChatFile({
    required String name,
    required int size,
    String? path,
    List<int>? bytes,
  }) {
    calls.add((name: name, path: path, bytes: bytes));
    return perform();
  }
}

class _ImagePicker extends ImagePickerPlatform {
  _ImagePicker(this.images);

  final List<XFile> images;
  int calls = 0;

  @override
  Future<List<XFile>> getMultiImageWithOptions({
    MultiImagePickerOptions options = const MultiImagePickerOptions(),
  }) async {
    calls++;
    return images;
  }
}

class _SelectedImage extends XFile {
  _SelectedImage(this.name, this.bytes) : super('');

  @override
  final String name;
  final List<int> bytes;
  bool readable = true;

  @override
  Future<Uint8List> readAsBytes() async {
    if (!readable) throw StateError('Cannot read the selected image.');
    return Uint8List.fromList(bytes);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pickerChannel = MethodChannel('miguelruivo.flutter.plugins.filepicker');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late ChatAttachmentController controller;
  late _Uploads uploads;
  late List<ChatFailure> notices;
  late int pickerCalls;

  void setPickedFiles(List<String> paths) {
    messenger.setMockMethodCallHandler(pickerChannel, (_) async {
      pickerCalls++;
      return [
        for (final path in paths)
          {'path': path, 'name': path.split('/').last, 'size': 10},
      ];
    });
  }

  setUp(() {
    MethodChannelFilePicker.registerWith();
    pickerCalls = 0;
    notices = [];
    uploads = _Uploads();
    controller = ChatAttachmentController(
      chatUseCase: uploads,
      canUseChat: () => true,
      onError: (failure, {retry}) => notices.add(failure),
    );
  });

  tearDown(() {
    controller.dispose();
    messenger.setMockMethodCallHandler(pickerChannel, null);
  });

  test('failed items reserve space and two retries cannot race', () async {
    setPickedFiles([
      '/one/report.txt',
      '/two/report.txt',
      for (var index = 2; index <= 10; index++) '/report-$index.txt',
    ]);
    uploads.perform = () async => throw TimeoutException('Network timeout');
    await controller.pickAndUploadFiles();

    expect(uploads.calls, hasLength(10));
    expect(controller.failedUploads, hasLength(10));
    expect(notices.single.technicalCode, 'CHAT_ATTACHMENT_LIMIT');
    final failed = controller.failedUploads.first;
    final sameName = controller.failedUploads[1];
    expect(failed.name, sameName.name);

    final response = Completer<ChatFile>();
    uploads.perform = () => response.future;
    final retry = controller.retryUpload(failed);
    await controller.retryUpload(failed);
    await controller.pickAndUploadFiles();
    expect(controller.uploadingFileNames, ['report.txt']);
    expect(pickerCalls, 1);
    expect(uploads.calls.last.path, '/one/report.txt');
    expect(uploads.calls, hasLength(11));
    response.complete(
      const ChatFile(id: 'retried', name: 'report.txt', url: '', size: 10),
    );
    await retry;

    expect(controller.pendingFiles.single.id, 'retried');
    expect(controller.failedUploads, hasLength(9));
    expect(controller.failedUploads.first, same(sameName));
    await controller.retryUpload(failed);
    expect(uploads.calls, hasLength(11));

    uploads.perform = () async =>
        const ChatFile(id: 'other', name: 'report.txt', url: '', size: 10);
    await controller.retryUpload(sameName);
    expect(uploads.calls.last.path, '/two/report.txt');
    expect(
        controller.pendingFiles.map((file) => file.id), ['retried', 'other']);
  });

  test('reset during retry drops the result and invalidates the row', () async {
    setPickedFiles(['/private.txt']);
    uploads.perform = () async => throw TimeoutException('Network timeout');
    await controller.pickAndUploadFiles();
    final failed = controller.failedUploads.single;

    final started = Completer<void>();
    final response = Completer<ChatFile>();
    uploads.perform = () {
      started.complete();
      return response.future;
    };
    final retry = controller.retryUpload(failed);
    await started.future;
    controller.reset();
    response.complete(
      const ChatFile(id: 'old-upload', name: 'private.txt', url: ''),
    );
    await retry;
    await controller.retryUpload(failed);

    expect(uploads.calls, hasLength(2));
    expect(controller.pendingFiles, isEmpty);
    expect(controller.failedUploads, isEmpty);
    expect(controller.uploadingFileNames, isEmpty);
    expect(controller.isUploadingFile, isFalse);
  });

  test('clear stops the remaining queue and discards the in-flight result',
      () async {
    setPickedFiles(['/first.txt', '/second.txt']);
    final started = Completer<void>();
    final response = Completer<ChatFile>();
    uploads.perform = () {
      started.complete();
      return response.future;
    };
    final upload = controller.pickAndUploadFiles();
    await started.future;
    controller.clearPendingFiles();
    response.complete(
      const ChatFile(id: 'cleared', name: 'first.txt', url: ''),
    );
    await upload;

    expect(uploads.calls.single.name, 'first.txt');
    expect(controller.pendingFiles, isEmpty);
    expect(controller.failedUploads, isEmpty);
    expect(controller.uploadingFileNames, isEmpty);
    expect(controller.isUploadingFile, isFalse);
  });

  test('removing a row or sending a draft invalidates that retry', () async {
    setPickedFiles(['/first.txt', '/second.txt']);
    uploads.perform = () async => throw TimeoutException('Network timeout');
    await controller.pickAndUploadFiles();
    final [first, second] = controller.failedUploads;

    controller.removeFailedUpload(first);
    await controller.retryUpload(first);
    expect(controller.failedUploads.single, same(second));
    controller.markPendingFilesSent();
    await controller.retryUpload(second);

    expect(controller.failedUploads, isEmpty);
    expect(uploads.calls, hasLength(2));
    expect(pickerCalls, 1);
  });

  test('an expired session stops the queue', () async {
    setPickedFiles(['/first.txt', '/second.txt']);
    uploads.perform = () async => throw UnauthorizedException();
    await controller.pickAndUploadFiles();

    expect(uploads.calls.single.name, 'first.txt');
    expect(controller.failedUploads, isEmpty);
    expect(notices.single.type, ChatErrorType.unauthorized);
  });

  test('image retry reads only that image and preserves its preview', () async {
    final failedImage = _SelectedImage('first.png', [1, 2])..readable = false;
    final secondImage = _SelectedImage('second.png', [3, 4]);
    final previousPicker = ImagePickerPlatform.instance;
    final picker = _ImagePicker([failedImage, secondImage]);
    ImagePickerPlatform.instance = picker;
    addTearDown(() => ImagePickerPlatform.instance = previousPicker);
    uploads.perform = () async {
      final call = uploads.calls.last;
      return ChatFile(id: call.name, name: call.name, url: '');
    };

    await controller.pickAndUploadImages(ImageSource.gallery);
    expect(uploads.calls.single.bytes, [3, 4]);
    expect(controller.pendingFiles.single.name, secondImage.name);
    final failed = controller.failedUploads.single;
    expect(failed.name, failedImage.name);
    await controller.retryUpload(failed);
    expect(controller.failedUploads.single, same(failed));
    expect(uploads.calls, hasLength(1));

    failedImage.readable = true;
    await controller.retryUpload(failed);

    expect(picker.calls, 1);
    expect(uploads.calls.map((call) => call.bytes), [
      [3, 4],
      [1, 2],
    ]);
    expect(controller.failedUploads, isEmpty);
    expect(controller.imagePreviewBytes[failedImage.name], [1, 2]);
    expect(controller.imagePreviewBytes[secondImage.name], [3, 4]);
  });
}
