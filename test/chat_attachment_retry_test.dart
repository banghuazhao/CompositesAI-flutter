import 'dart:async';

import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat_file.dart';
import 'package:file_picker/src/platform/file_picker_method_channel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/chat/views/chat_screen.dart';

class _UploadBackend extends Fake implements ChatUseCase {
  final uploadPaths = <String?>[];
  final retryResult = Completer<ChatFile>();
  var middleFileAttempts = 0;

  @override
  Future<ChatFile> uploadChatFile({
    required String name,
    required int size,
    String? path,
    List<int>? bytes,
  }) async {
    uploadPaths.add(path);
    if (name == 'middle.pdf') {
      if (++middleFileAttempts == 1) throw TimeoutException('Upload timed out');
      return retryResult.future;
    }
    return ChatFile(id: name, name: name, url: '/files/$name', size: size);
  }
}

class _Model extends ChatViewModel {
  _Model(ChatUseCase backend)
      : super(
          chatUseCase: backend,
          authUseCase: MockAuthUseCase(),
          userUserCase: MockUserUseCase(),
        ) {
    isLoggedIn = true;
  }

  @override
  Future<void> fetchAuthSessionNew() async {}

  @override
  Future<void> fetchChats() async {}

  @override
  Future<void> fetchTools() async {}
}

void main() {
  testWidgets('the composer retries only the failed file without a repick',
      (tester) async {
    MethodChannelFilePicker.registerWith();
    final messenger = tester.binding.defaultBinaryMessenger;
    const picker = MethodChannel('miguelruivo.flutter.plugins.filepicker');
    var pickerCalls = 0;
    final selected = ['first.pdf', 'middle.pdf', 'last.pdf'];
    messenger.setMockMethodCallHandler(picker, (_) async {
      pickerCalls++;
      return [
        for (final name in selected)
          {'path': '/uploads/$name', 'name': name, 'size': 16},
      ];
    });
    addTearDown(() => messenger.setMockMethodCallHandler(picker, null));
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final backend = _UploadBackend();
    final model = _Model(backend);
    addTearDown(model.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<ChatViewModel>.value(
        value: model,
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: S.delegate.supportedLocales,
          localizationsDelegates: const [
            S.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(2),
            ),
            child: child!,
          ),
          home: const ChatScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add attachment'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Files'));
    await tester.pumpAndSettle();

    final paths = selected.map((name) => '/uploads/$name').toList();
    expect(backend.uploadPaths, paths);
    expect(
        model.pendingFiles.map((file) => file.id), ['first.pdf', 'last.pdf']);
    expect(model.failedUploads.single.name, 'middle.pdf');
    expect(find.text('Upload failed'), findsOneWidget);

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    final retry = find.byWidgetPredicate(
      (widget) =>
          widget is IconButton &&
          widget.tooltip == 'Retry upload for middle.pdf',
    );
    expect(retry.hitTestable(), findsOneWidget);
    expect(tester.getSize(retry), const Size(48, 48));
    final retryAgain = tester.widget<IconButton>(retry).onPressed!;
    await tester.tap(retry);
    retryAgain();
    await tester.pump();
    expect(backend.uploadPaths, [...paths, '/uploads/middle.pdf']);
    expect(pickerCalls, 1);
    expect(model.isUploadingFile, isTrue);
    expect(
        find.byKey(const Key('chat-composer')).hitTestable(), findsOneWidget);

    backend.retryResult.complete(const ChatFile(
      id: 'uploaded-middle',
      name: 'middle.pdf',
      url: '/files/uploaded-middle',
      size: 16,
    ));
    await tester.pumpAndSettle();
    expect(retry, findsNothing);
    expect(model.failedUploads, isEmpty);
    expect(model.pendingFiles.map((file) => file.id),
        ['first.pdf', 'last.pdf', 'uploaded-middle']);
    expect(tester.takeException(), isNull);
  });
}
