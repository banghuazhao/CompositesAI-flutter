import 'dart:async';

import 'package:domain/auth/entities/user.dart';
import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/model/chat_input_check.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/chat/views/chat_screen.dart';

const _ambiguous = 'Calculate laminate failure using a thickness of 2 mm.';
const _basisQuestion =
    'Is this thickness for each ply or for the whole laminate?';
const _clear =
    'Calculate laminate failure with ply thickness 0.2 mm under axial load of 2 kN.';
const _attachment = ChatFile(id: 'file-1', name: 'material.pdf', url: '');
const _otherAttachment = ChatFile(id: 'file-2', name: 'loads.pdf', url: '');
final _composer = find.byKey(const Key('chat-composer'));
final _send = find.byTooltip('Send message');
final _sendAnyway = find.widgetWithText(TextButton, 'Send anyway');

class _UseCase extends Fake implements ChatUseCase {}

class _Model extends ChatViewModel {
  _Model()
      : super(
          chatUseCase: _UseCase(),
          authUseCase: MockAuthUseCase(),
          userUserCase: MockUserUseCase(),
        ) {
    isLoggedIn = true;
    user = User(id: 'engineer', email: 'engineer@example.test');
  }

  final attachments = <ChatFile>[];
  final sent = <(String, List<ChatFile>)>[];
  Future<void>? pendingAdmission;

  @override
  List<ChatFile> get pendingFiles => attachments;

  @override
  Future<void> fetchAuthSessionNew() async {}

  @override
  Future<void> fetchChats() async {}

  @override
  Future<void> fetchTools() async {}

  @override
  Future<void> sendInputMessage(
    String text, {
    VoidCallback? onMessageAccepted,
  }) async {
    sent.add((text, List.of(pendingFiles)));
    if (pendingAdmission case final admission?) await admission;
    onMessageAccepted?.call();
  }
}

Future<void> _mount(WidgetTester tester, _Model model) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(430, 880);
  addTearDown(tester.view.reset);
  addTearDown(model.dispose);
  await tester.pumpWidget(ChangeNotifierProvider<ChatViewModel>.value(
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
      home: const ChatScreen(),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String text) async {
  await tester.enterText(_composer, text);
  await tester.pumpAndSettle();
}

void main() {
  group('input check detector', () {
    test('asks one question for an ambiguous thickness basis', () {
      expect(checkChatInputs(_ambiguous), ChatInputIssue.thicknessBasis);
      expect(checkChatInputs('Check [0/90]s failure using 2 mm thickness.'),
          ChatInputIssue.thicknessBasis);
      expect(
          checkChatInputs('分析铺层失效，厚度为 2 mm。'), ChatInputIssue.thicknessBasis);
      expect(
          checkChatInputs('Calculate laminate failure with thickness 0.125 mm '
              'per ply and overall thickness 0.04 inch.'),
          isNull);
    });

    test('asks for a missing unit while allowing stated mixed units', () {
      expect(
          checkChatInputs(
              'Calculate laminate failure with ply thickness 0.125.'),
          ChatInputIssue.thicknessUnit);
      expect(
          checkChatInputs('計算層合板失效，每層厚度 0.125。'), ChatInputIssue.thicknessUnit);
      expect(
          checkChatInputs('Calculate laminate failure with 5 mil ply thickness '
              'and total thickness of 2 mm.'),
          isNull);
      expect(
          checkChatInputs(
              'Calculate laminate failure with ply thickness 0.125. '
              'All dimensions are in mm.'),
          isNull);
    });

    test('distinguishes thickness qualifiers and inch abbreviations', () {
      for (final prompt in [
        'Calculate laminate failure with ply-thickness of 0.2 mm.',
        'Calculate laminate failure with thickness 0.2 mm/ply.',
        'Calculate laminate failure with 0.2-mm ply thickness.',
        'Calculate laminate failure with thickness per ply of 0.2 mm.',
        'Calculate laminate failure with ply thickness of 1/8 in.',
        '计算层合板失效，厚度0.2毫米/层。',
      ]) {
        expect(checkChatInputs(prompt), isNull, reason: prompt);
      }
      expect(
          checkChatInputs(
              'Please, calculate laminate failure with a thickness of 1/8 in.'),
          ChatInputIssue.thicknessBasis);
      expect(
          checkChatInputs(
              'Calculate laminate failure with ply thickness 0.2 in this panel.'),
          ChatInputIssue.thicknessUnit);
      expect(
          checkChatInputs(
              'Calculate laminate failure with thickness 2 in total.'),
          ChatInputIssue.thicknessUnit);
    });

    test('asks about an otherwise unqualified scalar load', () {
      const prompt = 'Evaluate laminate failure under a load of 1500 N.';
      expect(checkChatInputs(prompt), ChatInputIssue.loadDirection);
      expect(checkChatInputs('Evaluate laminate failure under a 2 kN load.'),
          ChatInputIssue.loadDirection);
      expect(checkChatInputs('Evaluate laminate failure under 1500 N.'),
          ChatInputIssue.loadDirection);
      expect(checkChatInputs(prompt, hasOtherContext: true), isNull);
      expect(checkChatInputs(_clear), isNull);
      for (final component in [
        'N11',
        'N22',
        'N12',
        'M11',
        'M22',
        'M12',
        'N₁₁',
        'M₁₂',
        'N_{22}',
      ]) {
        expect(
            checkChatInputs(
                'Calculate laminate failure under a 1500 N load in the $component component.'),
            isNull,
            reason: component);
      }
      expect(
          checkChatInputs('Calculate laminate failure under a load of 1200 N '
              'along x.'),
          isNull);
      expect(
          checkChatInputs('Calculate laminate failure under 2 N/mm.'), isNull);
      expect(
          checkChatInputs(
              'Calculate laminate failure under 500 N applied vertically.'),
          isNull);
      expect(
          checkChatInputs(
              'Calculate laminate failure under 500 N applied at 45°.'),
          isNull);
      expect(checkChatInputs('Calculate laminate shear stress under 500 N.'),
          ChatInputIssue.loadDirection);
      expect(
          checkChatInputs('计算层合板剪切应力，载荷为500 N。'), ChatInputIssue.loadDirection);
      expect(checkChatInputs('計算層合板失效，載荷為500 N，垂直施加。'), isNull);
    });

    test('ignores informational, retrospective and quoted material', () {
      const sharedInputs =
          'Calculate laminate failure with ply thickness 0.125, same units.';
      expect(checkChatInputs(sharedInputs), ChatInputIssue.thicknessUnit);
      expect(checkChatInputs(sharedInputs, hasOtherContext: true), isNull);
      for (final prompt in [
        'How do I calculate laminate failure using thickness 2 mm?',
        'Explain the previous laminate calculation with thickness 2.',
        'Verify the earlier laminate analysis with thickness 2 mm.',
        'Laminate Failure\n\nExplain this calculation.\n\nPly thickness: 2',
        'Check my laminate argument against the source.\n\n'
            'Source: Testing Manual\n\n> Calculate laminate stress using '
            'thickness 2 and a load of 1500 N.',
        'Check the laminate summary.\n\n~~~\nThickness 2 mm\n~~~',
        'Check the laminate summary in the line “thickness of 2 mm”.',
      ]) {
        expect(checkChatInputs(prompt), isNull, reason: prompt);
      }
    });
  });

  testWidgets('Edit keeps the exact draft and attachments for a clarified send',
      (tester) async {
    final model = _Model()..attachments.add(_attachment);
    await _mount(tester, model);
    const raw = '  $_ambiguous  ';
    await _enter(tester, raw);
    await tester.tap(_send);
    await tester.pumpAndSettle();

    expect(find.text(_basisQuestion), findsOneWidget);
    expect(model.sent, isEmpty);
    await tester.tap(find.text('Edit message'));
    await tester.pumpAndSettle();
    expect(find.text(_basisQuestion), findsNothing);
    expect(model.composerTextController.text, raw);
    expect(model.pendingFiles, [_attachment]);

    await _enter(tester, _clear);
    await tester.tap(_send);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(model.sent.single.$1, _clear);
    expect(model.sent.single.$2, [_attachment]);
  });

  testWidgets('Enter opens the same check and repeated confirmation sends once',
      (tester) async {
    final model = _Model();
    await _mount(tester, model);
    await _enter(tester, _ambiguous);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text(_basisQuestion), findsOneWidget);
    expect(model.sent, isEmpty);

    final confirm = tester.widget<TextButton>(_sendAnyway).onPressed!;
    confirm();
    confirm();
    await tester.pumpAndSettle();

    expect(model.sent.map((entry) => entry.$1), [_ambiguous]);
    expect(model.composerTextController.text, isEmpty);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('an attachment change retires the check and blocks a stale send',
      (tester) async {
    final model = _Model()..attachments.add(_attachment);
    await _mount(tester, model);
    await _enter(tester, _ambiguous);
    await tester.tap(_send);
    await tester.pumpAndSettle();

    final confirm = tester.widget<TextButton>(_sendAnyway).onPressed!;
    model.attachments
      ..clear()
      ..add(_otherAttachment);
    model.notifyListeners();
    confirm();
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(model.sent, isEmpty);
    expect(model.composerTextController.text, _ambiguous);
    expect(model.pendingFiles, [_otherAttachment]);
  });

  testWidgets('send admission cannot reopen a check for the same draft',
      (tester) async {
    final admit = Completer<void>();
    final model = _Model()..pendingAdmission = admit.future;
    await _mount(tester, model);
    await _enter(tester, _ambiguous);
    await tester.tap(_send);
    await tester.pumpAndSettle();
    await tester.tap(_sendAnyway);
    await tester.pumpAndSettle();
    expect(model.sent, hasLength(1));
    expect(model.composerTextController.text, _ambiguous);

    await tester.tap(_send);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(model.sent, hasLength(1));
    expect(find.byType(AlertDialog), findsNothing);

    admit.complete();
    await tester.pumpAndSettle();
    expect(model.composerTextController.text, isEmpty);
  });

  testWidgets('switching away and back invalidates an open check',
      (tester) async {
    final model = _Model();
    await _mount(tester, model);
    await _enter(tester, _ambiguous);
    await tester.tap(_send);
    await tester.pumpAndSettle();

    final confirm = tester.widget<TextButton>(_sendAnyway).onPressed!;
    model.selectedChat = Chat(id: 'other', title: 'Other chat');
    model.notifyListeners();
    model.selectedChat = null;
    model.notifyListeners();
    confirm();
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(model.sent, isEmpty);
    expect(model.composerTextController.text, _ambiguous);
  });
}
