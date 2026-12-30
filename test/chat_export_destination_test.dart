import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:file_picker/src/platform/file_picker_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
// Use the installed plugins' test interfaces to avoid native dialogs.
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:share_plus/share_plus.dart';
// ignore: depend_on_referenced_packages
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart'
    show SharePlatform;
import 'package:swiftcomp/util/export/chat_export_destination.dart';
import 'package:swiftcomp/util/export/chat_export_destination_web.dart' as web;
import 'package:swiftcomp/util/export/file_share.dart';

class _Picker extends FilePickerPlatform {
  late Future<String?> Function(String, Uint8List?) save;

  @override
  Future<String?> saveFile({
    String? dialogTitle,
    String? fileName,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Uint8List? bytes,
    bool lockParentWindow = false,
  }) =>
      save(fileName!, bytes);
}

class _Documents extends PathProviderPlatform {
  _Documents(this.directory);
  final Directory directory;

  @override
  Future<String> getApplicationDocumentsPath() async => directory.path;
}

class _Share extends SharePlatform {
  late ShareParams params;
  ShareResultStatus status = ShareResultStatus.success;

  @override
  Future<ShareResult> share(ShareParams params) async {
    this.params = params;
    return ShareResult('', status);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const destination = ChatExportDestination();
  final bytes = Uint8List.fromList(utf8.encode('聊天记录'));
  const link = 'https://example.com/share/abc?lang=zh';
  final picker = _Picker();
  final share = _Share();
  final originalPicker = FilePickerPlatform.instance;
  final originalShare = SharePlatform.instance;
  final originalDocuments = PathProviderPlatform.instance;

  setUpAll(() {
    FilePickerPlatform.instance = picker;
    SharePlatform.instance = share;
  });

  tearDownAll(() {
    FilePickerPlatform.instance = originalPicker;
    SharePlatform.instance = originalShare;
  });

  test('filenames stay portable and preserve whole Unicode graphemes', () {
    expect(FileShare.safeFileName('../..\\a:b?\u202e', 'md'), 'ab.md');
    expect(FileShare.safeFileName('..', '../txt'), 'CompositesAI.bin');
    expect(FileShare.safeFileName('CON.old', 'pdf'), '_CON.old.pdf');
    final prefix = 'a' * 79;
    expect(
        FileShare.safeFileName('$prefix👩🏽‍💻x', 'md'), '$prefix👩🏽‍💻.md');
    final longName = FileShare.safeFileName('👨‍👩‍👧‍👧' * 81, 'json');
    expect(utf8.encode(longName).length, lessThanOrEqualTo(255));
    expect(longName, '👨‍👩‍👧‍👧' * 9 + '.json');
  });

  test('browser hands bytes to downloader despite a null path', () async {
    picker.save = (name, data) async {
      expect(name, '聊天.md');
      expect(data, bytes);
      return null;
    };
    expect(
        await web.saveFile(
          bytes: bytes,
          fileName: '聊天.md',
          isCurrent: () => true,
        ),
        isTrue);
  });

  group('native save', () {
    late Directory directory;
    var current = true;

    Future<ChatExportOutcome> save() => destination.save(
          bytes: bytes,
          fileName: '../聊天.md',
          mimeType: 'text/markdown',
          isCurrent: () => current,
        );

    setUp(() async {
      current = true;
      directory = await Directory.systemTemp.createTemp('chat-export-test-');
      PathProviderPlatform.instance = _Documents(directory);
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    });
    tearDown(() async {
      debugDefaultTargetPlatformOverride = null;
      PathProviderPlatform.instance = originalDocuments;
      await directory.delete(recursive: true);
    });

    test('only writes the explicit desktop path while the session is current',
        () async {
      final chosen = File('${directory.path}/chosen.md');
      picker.save = (name, data) async {
        expect(name, '聊天.md');
        expect(data, isNull);
        return chosen.path;
      };
      expect(await save(), ChatExportOutcome.success);
      expect(await chosen.readAsBytes(), bytes);
      await chosen.writeAsString('previous');
      picker.save = (_, __) async {
        current = false;
        return chosen.path;
      };
      expect(await save(), ChatExportOutcome.cancelled);
      expect(await chosen.readAsString(), 'previous');
      picker.save = (_, __) async => fail('stale export opened picker');
      expect(await save(), ChatExportOutcome.cancelled);
    });

    test('write errors propagate and dismissing a picker is a cancellation',
        () async {
      picker.save = (_, __) async => directory.path;
      await expectLater(save(), throwsA(isA<FileSystemException>()));
      picker.save = (_, __) async => null;
      expect(await save(), ChatExportOutcome.cancelled);
    });

    test('Android supplies bytes without attempting a second local write',
        () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      picker.save = (name, data) async {
        expect(data, bytes);
        return 'content://provider/document/123';
      };
      expect(await save(), ChatExportOutcome.success);
      picker.save = (_, __) async => null;
      expect(await save(), ChatExportOutcome.cancelled);
    });

    test('iOS protects existing files and removes staging on cancellation',
        () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final existing = File('${directory.path}/聊天.md');
      await existing.writeAsString('previous');
      picker.save = (name, data) async {
        expect(name, isNot('聊天.md'));
        await File('${directory.path}/$name').writeAsBytes(data!);
        return null;
      };
      expect(await save(), ChatExportOutcome.cancelled);
      expect(await existing.readAsString(), 'previous');
      expect(await directory.list().length, 1);
    });

    test('iOS keeps the chosen file even when the picker returns an alias',
        () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      picker.save = (name, data) async {
        await File('${directory.path}/$name').writeAsBytes(data!);
        return '${directory.path}/./$name';
      };
      expect(await save(), ChatExportOutcome.success);
      expect(await File('${directory.path}/聊天.md').readAsBytes(), bytes);
    });

    test('iOS preserves a replaced staging file even on a picker error',
        () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final replaced = File('${directory.path}/聊天.md');
      picker.save = (name, data) async {
        await replaced.writeAsBytes(data!.reversed.toList());
        throw PlatformException(code: 'write_error');
      };
      await expectLater(save(), throwsA(isA<PlatformException>()));
      expect(await replaced.readAsBytes(), bytes.reversed.toList());
    });
  }, skip: kIsWeb);

  testWidgets('file and link share preserve origin, payload and sheet outcome',
      (tester) async {
    await tester
        .pumpWidget(const Center(child: SizedBox(width: 70, height: 44)));
    final button = find.byType(SizedBox);
    final context = tester.element(button);
    final origin = tester.getRect(button);
    expect(
        await destination.share(
          context,
          bytes: bytes,
          fileName: '../聊天.md',
          mimeType: 'text/markdown',
        ),
        ChatExportOutcome.success);
    expect(share.params.sharePositionOrigin, origin);
    expect(share.params.fileNameOverrides, ['聊天.md']);
    expect(share.params.files!.single.mimeType, 'text/markdown');
    expect(
        await tester.runAsync(share.params.files!.single.readAsBytes), bytes);
    share.status = ShareResultStatus.dismissed;
    expect(await destination.shareLink(context, link),
        ChatExportOutcome.cancelled);
    expect(share.params.sharePositionOrigin, origin);
    expect(share.params.text, link);
    expect(share.params.files, isNull);
    share.status = ShareResultStatus.unavailable;
    expect(await destination.shareLink(context, link),
        ChatExportOutcome.unavailable);
  });

  test('copy writes just the supplied text to the clipboard', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() =>
        messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await destination.copy(link);
    expect(calls.single.method, 'Clipboard.setData');
    expect(calls.single.arguments, {'text': link});
  });
}
