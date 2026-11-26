import 'dart:collection';

import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat_file.dart';
import 'package:domain/chat/entities/chat_knowledge.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../model/chat_error.dart';
import '../../../util/platform_support.dart';

typedef ChatAccessCallback = bool Function();
typedef AttachmentErrorCallback = void Function(
  ChatFailure failure, {
  AsyncCallback? retry,
});

/// A failed item in the composer. Its retry source stays in the controller.
class FailedChatAttachment {
  FailedChatAttachment._(this.name, this._failure);

  final String name;
  ChatFailure _failure;
  ChatFailure get failure => _failure;
}

typedef _UploadData = ({int size, String? path, Uint8List? bytes});

class _PickedAttachment {
  _PickedAttachment.file(PlatformFile file)
      : name = file.name,
        read = (() async => (
              size: file.size,
              path: kIsWeb ? null : file.path,
              bytes: file.bytes,
            ));

  _PickedAttachment.image(XFile image)
      : name = image.name,
        read = (() async {
          final bytes = await image.readAsBytes();
          return (size: bytes.length, path: null, bytes: bytes);
        });

  final String name;
  final Future<_UploadData> Function() read;
}

enum _UploadOutcome { complete, empty, stop }

/// Owns attachment upload, preview, and knowledge-selection state.
class ChatAttachmentController extends ChangeNotifier {
  ChatAttachmentController({
    required ChatUseCase chatUseCase,
    required ChatAccessCallback canUseChat,
    required AttachmentErrorCallback onError,
  })  : _chatUseCase = chatUseCase,
        _canUseChat = canUseChat,
        _onError = onError;

  static const int maxPendingAttachments = 10;
  static const int maxCachedImagePreviews = 24;

  final ChatUseCase _chatUseCase;
  final ChatAccessCallback _canUseChat;
  final AttachmentErrorCallback _onError;

  final List<ChatKnowledge> _knowledgeBases = <ChatKnowledge>[];
  final List<ChatFile> _pendingFiles = <ChatFile>[];
  final List<String> _uploadingFileNames = <String>[];
  final _failedUploads = <FailedChatAttachment, _PickedAttachment>{};
  final Map<String, Uint8List> _imagePreviewBytes = <String, Uint8List>{};
  late final List<ChatKnowledge> _knowledgeBasesView =
      UnmodifiableListView<ChatKnowledge>(_knowledgeBases);
  late final List<ChatFile> _pendingFilesView =
      UnmodifiableListView<ChatFile>(_pendingFiles);
  late final List<String> _uploadingFileNamesView =
      UnmodifiableListView<String>(_uploadingFileNames);
  late final Map<String, Uint8List> _imagePreviewBytesView =
      UnmodifiableMapView<String, Uint8List>(_imagePreviewBytes);

  bool isLoadingKnowledge = false;
  bool isUploadingFile = false;
  bool _isPicking = false;
  bool _isDisposed = false;
  int _sessionGeneration = 0;
  int _uploadRevision = 0;

  bool _isCurrentSession(int generation) =>
      !_isDisposed && generation == _sessionGeneration && _canUseChat();

  bool _isCurrentUpload(int generation, int revision) =>
      _isCurrentSession(generation) && revision == _uploadRevision;

  bool get _canStartUpload =>
      !_isDisposed && _canUseChat() && !_isPicking && !isUploadingFile;

  bool get _atAttachmentLimit =>
      _pendingFiles.length +
          _failedUploads.length +
          _uploadingFileNames.length >=
      maxPendingAttachments;

  List<ChatKnowledge> get knowledgeBases => _knowledgeBasesView;
  List<ChatFile> get pendingFiles => _pendingFilesView;
  List<FailedChatAttachment> get failedUploads => _failedUploads.isEmpty
      ? const []
      : List<FailedChatAttachment>.unmodifiable(_failedUploads.keys);
  List<String> get uploadingFileNames => _uploadingFileNamesView;
  Map<String, Uint8List> get imagePreviewBytes => _imagePreviewBytesView;

  Future<void> fetchKnowledgeBases() async {
    if (_isDisposed || !_canUseChat()) return;
    final generation = _sessionGeneration;

    isLoadingKnowledge = true;
    _notifyListenersIfActive();
    try {
      final knowledge = await _chatUseCase.fetchKnowledgeBases();
      if (!_isCurrentSession(generation)) return;
      _knowledgeBases
        ..clear()
        ..addAll(knowledge);
      final currentFiles = <String, ChatFile>{
        for (final base in knowledge)
          for (final file in base.files) file.id: file,
      };
      for (var index = _pendingFiles.length - 1; index >= 0; index--) {
        final pending = _pendingFiles[index];
        if (!pending.isKnowledgeFile) continue;
        final updated = currentFiles[pending.id];
        if (updated == null || !updated.isSelectableKnowledgeFile) {
          _pendingFiles.removeAt(index);
        } else {
          _pendingFiles[index] = updated;
        }
      }
    } catch (error) {
      if (!_isCurrentSession(generation)) return;
      if (kDebugMode) debugPrint('fetchKnowledgeBases error: $error');
      _knowledgeBases.clear();
      _onError(
        ChatErrorMapper.from(
          error,
          operation: ChatOperation.loadKnowledge,
        ),
        retry: fetchKnowledgeBases,
      );
    } finally {
      if (_isCurrentSession(generation)) {
        isLoadingKnowledge = false;
        _notifyListenersIfActive();
      }
    }
  }

  Future<void> pickAndUploadFiles() => _pickAndUpload(
        ChatOperation.uploadFile,
        () async {
          final result = await FilePicker.pickFiles(
            allowMultiple: true,
            withData: kIsWeb,
          );
          return result?.files.map(_PickedAttachment.file) ?? const [];
        },
      );

  Future<void> pickAndUploadImages(ImageSource source) async {
    if (!_canStartUpload) return;
    if (source == ImageSource.camera && !PlatformSupport.cameraCapture) {
      _onError(ChatFailure.validation(
        operation: ChatOperation.uploadImage,
        title: 'Camera unavailable',
        message: 'Choose an image or file instead of taking a photo.',
        technicalCode: 'CHAT_CAMERA_UNAVAILABLE',
      ));
      return;
    }
    await _pickAndUpload(ChatOperation.uploadImage, () async {
      final picker = ImagePicker();
      final images = source == ImageSource.camera
          ? await _pickCameraImage(picker)
          : await picker.pickMultiImage(imageQuality: 85);
      return images.map(_PickedAttachment.image);
    });
  }

  Future<List<XFile>> _pickCameraImage(ImagePicker picker) async {
    final image = await picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 85,
    );
    return image == null ? <XFile>[] : <XFile>[image];
  }

  Future<void> _pickAndUpload(
    ChatOperation operation,
    Future<Iterable<_PickedAttachment>> Function() pick,
  ) async {
    if (!_canStartUpload) return;
    if (_atAttachmentLimit) {
      _reportAttachmentLimit();
      return;
    }

    final generation = _sessionGeneration;
    final revision = _uploadRevision;
    final Iterable<_PickedAttachment> picked;
    _isPicking = true;
    try {
      picked = await pick();
    } catch (error) {
      if (_isCurrentUpload(generation, revision)) {
        _onError(
          ChatErrorMapper.from(error, operation: operation),
          retry: () async {
            if (_isCurrentUpload(generation, revision)) {
              await _pickAndUpload(operation, pick);
            }
          },
        );
      }
      return;
    } finally {
      if (_isCurrentSession(generation)) _isPicking = false;
    }

    if (!_isCurrentUpload(generation, revision) || picked.isEmpty) return;
    await _uploadPicked(picked, operation, generation, revision);
  }

  Future<void> retryUpload(FailedChatAttachment failure) async {
    if (!_canStartUpload || !failure.failure.retryable) return;
    final picked = _failedUploads.remove(failure);
    if (picked == null) return;
    await _uploadPicked(
      [picked],
      failure.failure.operation,
      _sessionGeneration,
      _uploadRevision,
      retry: failure,
    );
  }

  void removeFailedUpload(FailedChatAttachment failure) {
    if (_isDisposed || _failedUploads.remove(failure) == null) return;
    _notifyListenersIfActive();
  }

  Future<void> _uploadPicked(
    Iterable<_PickedAttachment> picked,
    ChatOperation operation,
    int generation,
    int revision, {
    FailedChatAttachment? retry,
  }) async {
    isUploadingFile = true;
    var skippedEmpty = false;
    try {
      for (final item in picked) {
        if (!_isCurrentUpload(generation, revision)) return;
        if (_atAttachmentLimit) {
          _reportAttachmentLimit();
          return;
        }
        final outcome = await _uploadItem(
          item,
          operation,
          generation,
          revision,
          retry: retry,
        );
        if (outcome == _UploadOutcome.stop) return;
        if (outcome == _UploadOutcome.empty) skippedEmpty = true;
      }
      if (skippedEmpty && _isCurrentUpload(generation, revision)) {
        final type =
            operation == ChatOperation.uploadImage ? 'images' : 'files';
        _onError(
          ChatFailure.validation(
            operation: operation,
            title: 'Some attachments were skipped',
            message: 'Some empty $type were skipped.',
            technicalCode: 'CHAT_EMPTY_ATTACHMENT',
          ),
        );
      }
    } finally {
      if (_isCurrentSession(generation)) {
        isUploadingFile = false;
        _notifyListenersIfActive();
      }
    }
  }

  Future<_UploadOutcome> _uploadItem(
    _PickedAttachment item,
    ChatOperation operation,
    int generation,
    int revision, {
    FailedChatAttachment? retry,
  }) async {
    _uploadingFileNames.add(item.name);
    _notifyListenersIfActive();
    try {
      if (!_isCurrentUpload(generation, revision)) return _UploadOutcome.stop;
      final data = await item.read();
      if (!_isCurrentUpload(generation, revision)) return _UploadOutcome.stop;
      if (data.size <= 0) return _UploadOutcome.empty;
      final uploaded = await _chatUseCase.uploadChatFile(
        name: item.name,
        size: data.size,
        path: data.path,
        bytes: data.bytes,
      );
      if (!_isCurrentUpload(generation, revision)) return _UploadOutcome.stop;
      _addPendingAttachment(uploaded);
      final bytes = data.bytes;
      if (operation == ChatOperation.uploadImage && bytes != null) {
        _cacheImagePreview(uploaded.id, bytes);
      }
      return _UploadOutcome.complete;
    } catch (error) {
      if (!_isCurrentUpload(generation, revision)) return _UploadOutcome.stop;
      final failure = ChatErrorMapper.from(error, operation: operation);
      if (failure.type == ChatErrorType.unauthorized) {
        _onError(failure);
        return _UploadOutcome.stop;
      }
      final failed = retry ?? FailedChatAttachment._(item.name, failure);
      failed._failure = failure;
      _failedUploads[failed] = item;
      return _UploadOutcome.complete;
    } finally {
      if (_isCurrentSession(generation)) {
        _uploadingFileNames.clear();
        _notifyListenersIfActive();
      }
    }
  }

  void _reportAttachmentLimit() {
    _onError(
      ChatFailure.validation(
        operation: ChatOperation.uploadFile,
        title: 'Attachment limit reached',
        message: 'Attachment limit reached ($maxPendingAttachments).',
        technicalCode: 'CHAT_ATTACHMENT_LIMIT',
      ),
    );
  }

  void _cacheImagePreview(String id, Uint8List bytes) {
    if (id.isEmpty) return;
    _imagePreviewBytes.remove(id);
    _imagePreviewBytes[id] = bytes;
    while (_imagePreviewBytes.length > maxCachedImagePreviews) {
      _imagePreviewBytes.remove(_imagePreviewBytes.keys.first);
    }
  }

  void _addPendingAttachment(ChatFile attachment) {
    final key = _attachmentKey(attachment);
    final existingIndex =
        _pendingFiles.indexWhere((file) => _attachmentKey(file) == key);
    if (existingIndex >= 0) {
      _imagePreviewBytes.remove(_pendingFiles[existingIndex].id);
      _pendingFiles[existingIndex] = attachment;
      return;
    }
    _pendingFiles.add(attachment);
  }

  String _attachmentKey(ChatFile file) {
    if (file.isKnowledgeCollection) return 'collection:${file.id}';
    if (file.isKnowledgeFile) return 'knowledge-file:${file.id}';
    if (file.id.isNotEmpty) return 'upload:${file.id}';
    return 'upload-by-name:${file.name}:${file.size}';
  }

  void clearPendingFiles() {
    if (_isDisposed) return;
    _uploadRevision++;
    _failedUploads.clear();
    final pendingIds = _pendingFiles.map((file) => file.id).toSet();
    _pendingFiles.clear();
    _imagePreviewBytes.removeWhere((id, _) => pendingIds.contains(id));
    _notifyListenersIfActive();
  }

  void markPendingFilesSent() {
    if (_isDisposed) return;
    _uploadRevision++;
    _failedUploads.clear();
    _pendingFiles.clear();
    _notifyListenersIfActive();
  }

  void removePendingFile(ChatFile file) {
    if (_isDisposed) return;
    _pendingFiles.removeWhere((item) => item.id == file.id);
    _imagePreviewBytes.remove(file.id);
    _notifyListenersIfActive();
  }

  void toggleKnowledgeCollection(ChatKnowledge knowledge) {
    if (_isDisposed) return;
    _togglePendingAttachment(knowledge.toCollectionAttachment());
  }

  void toggleKnowledgeFile(ChatFile file) {
    if (_isDisposed) return;
    if (!file.isSelectableKnowledgeFile) return;
    _togglePendingAttachment(file);
  }

  bool isKnowledgeSelected(String id) {
    return _pendingFiles.any((file) => file.id == id);
  }

  void _togglePendingAttachment(ChatFile attachment) {
    final key = _attachmentKey(attachment);
    final index =
        _pendingFiles.indexWhere((file) => _attachmentKey(file) == key);
    if (index >= 0) {
      final removed = _pendingFiles.removeAt(index);
      _imagePreviewBytes.remove(removed.id);
    } else {
      if (_atAttachmentLimit) {
        _reportAttachmentLimit();
        return;
      }
      _addPendingAttachment(attachment);
    }
    _notifyListenersIfActive();
  }

  void reset() {
    if (_isDisposed) return;
    _sessionGeneration++;
    _knowledgeBases.clear();
    _pendingFiles.clear();
    _failedUploads.clear();
    _uploadingFileNames.clear();
    _imagePreviewBytes.clear();
    isLoadingKnowledge = false;
    isUploadingFile = false;
    _isPicking = false;
    _notifyListenersIfActive();
  }

  void _notifyListenersIfActive() {
    if (!_isDisposed) notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _failedUploads.clear();
    super.dispose();
  }
}
