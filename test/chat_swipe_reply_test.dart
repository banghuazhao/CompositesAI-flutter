import 'package:domain/auth/entities/user.dart';
import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_file.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/chat/views/ai_markdown_message.dart';
import 'package:swiftcomp/presentation/chat/views/chat_swipe_reply.dart';
import 'package:swiftcomp/presentation/chat/views/message_list.dart';

class _UseCase extends Fake implements ChatUseCase {}

class _Model extends ChatViewModel {
  _Model()
      : super(
          chatUseCase: _UseCase(),
          authUseCase: MockAuthUseCase(),
          userUserCase: MockUserUseCase(),
        ) {
    isLoggedIn = true;
    user = User(id: 'a', email: 'a@example.test');
    selectedChat = Chat(id: 'a', title: 'Research');
    messages = [question, answer];
  }

  final question = Message(role: 'user', content: 'Check 【1†source】  ');
  final answer = Message(
    role: 'assistant',
    content: 'See 【1†source】.\nTwo plies.',
  )..isDone = true;
  bool streaming = false;
  int applied = 0;

  @override
  bool get isSendingMessage => streaming;

  @override
  Future<void> sendInputMessage(String text,
          {VoidCallback? onMessageAccepted}) =>
      throw StateError('Quoting must not send');
}

Future<void> _mount(WidgetTester tester, _Model model) async {
  await tester.pumpWidget(ChangeNotifierProvider<ChatViewModel>.value(
    value: model,
    child: MaterialApp(
      localizationsDelegates: const [S.delegate],
      home: Scaffold(
        body: MessageList(
          bottomContentPadding: 16,
          onDraftApplied: () => model.applied++,
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

final _cue = find.byIcon(Icons.reply_rounded);
final _body = find.byType(AiMarkdownMessage);

void main() {
  late _Model model;
  setUp(() => model = _Model());
  tearDown(() => model.dispose());

  testWidgets('swipes on both text bodies quote into the existing draft',
      (tester) async {
    const file = ChatFile(id: 'file', name: 'Test.pdf', url: '');
    model.toggleKnowledgeFile(file);
    final controller = model.composerTextController
      ..value = const TextEditingValue(
        text: 'Why?',
        selection: TextSelection(baseOffset: 1, extentOffset: 3),
      );
    await _mount(tester, model);
    final original = tester.getTopLeft(_body);
    final swipe = await tester.startGesture(original + const Offset(40, 12));
    await swipe.moveBy(const Offset(74, 0));
    await tester.pump();
    expect(_cue, findsOneWidget);
    expect(controller.text, 'Why?');
    await swipe.up();
    await tester.pumpAndSettle();
    const answer = '> See [1].\n> Two plies.\n\n';
    expect(controller.text, '${answer}Why?');
    expect(tester.getTopLeft(_body), original);
    expect(_cue, findsNothing);

    await tester.drag(find.byType(SelectableText).first, const Offset(100, 0));
    await tester.pumpAndSettle();
    const both = '> Check 【1†source】  \n\n$answer';
    expect(controller.text, '${both}Why?');
    expect(
        controller.selection,
        TextSelection(
            baseOffset: both.length + 1, extentOffset: both.length + 3));
    expect(model.pendingFiles, [file]);
    expect(model.applied, 2);
    expect(model.messages, [model.question, model.answer]);
  }, variant: TargetPlatformVariant.mobile());

  testWidgets('user message menu offers a keyboard-accessible quote action',
      (tester) async {
    await _mount(tester, model);
    await tester
        .tap(find.byKey(ValueKey('chat-message-more-${model.question.id}')));
    await tester.pumpAndSettle();
    final item =
        find.byKey(ValueKey('chat-quote-message-${model.question.id}'));
    expect(find.text('Quote message'), findsOneWidget);
    expect(tester.getSize(item).height, greaterThanOrEqualTo(48));
    await tester.tap(item);
    await tester.pumpAndSettle();
    expect(model.composerTextController.text, '> Check 【1†source】  \n\n');
    expect(model.applied, 1);
    expect(item, findsNothing);
  });

  testWidgets('IME composing, a retired action and busy rows block insertion',
      (tester) async {
    await _mount(tester, model);
    final controller = model.composerTextController;
    const composing =
        TextEditingValue(text: 'ceng', composing: TextRange(start: 0, end: 4));
    controller.value = composing;
    await tester.drag(_body, const Offset(80, 0));
    await tester.pumpAndSettle();
    expect(controller.value, composing);
    controller.clearComposing();
    final during = await tester.startGesture(tester.getCenter(_body));
    await during.moveBy(const Offset(80, 0));
    controller.value = composing;
    await during.up();
    await tester.pumpAndSettle();
    expect(controller.value, composing);
    controller.clearComposing();
    final stale = await tester.startGesture(tester.getCenter(_body));
    await stale.moveBy(const Offset(80, 0));
    final original = model.selectedChat;
    model.selectedChat = Chat(id: 'b', title: 'Other');
    model.selectedChat = original;
    await tester.pump();
    await stale.up();
    await tester.pumpAndSettle();
    expect(controller.text, 'ceng');
    model.streaming = true;
    await _mount(tester, model);
    expect(
        tester
            .widgetList<ChatSwipeReply>(find.byType(ChatSwipeReply))
            .every((row) => row.onReply == null),
        isTrue);
    expect(model.applied, 0);
  });

  testWidgets('only one haptic per swipe, backtracking cancels and RTL mirrors',
      (tester) async {
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') calls.add(call);
      return null;
    });
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data:
            const MediaQueryData(size: Size(800, 600), disableAnimations: true),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: ChatSwipeReply(
            canStart: () => true,
            onReply: () => model.applied++,
            child: const SizedBox.expand(),
          ),
        ),
      ),
    ));
    final row = find.byType(ChatSwipeReply);
    final start = tester.getCenter(row);
    final drag = await tester.startGesture(start);
    for (final distance in [-85.0, -33.0, -70.0, -24.0]) {
      await drag.moveTo(start + Offset(distance, 0));
      await tester.pump();
      expect(_cue, findsOneWidget);
      expect(tester.getCenter(_cue).dx, greaterThan(start.dx));
    }
    await drag.up();
    await tester.pump();
    expect(_cue, findsNothing);
    expect(calls, hasLength(1));
    expect(model.applied, 0);
    await tester.drag(row, const Offset(-80, 0));
    await tester.pump();
    expect(model.applied, 1);
    expect(_cue, findsNothing);
  });

  testWidgets(
      'short, mouse, edge, vertical, cancelled and held drags do not quote',
      (tester) async {
    final list = ScrollController();
    addTearDown(list.dispose);
    await tester.pumpWidget(MaterialApp(
      home: ListView(
        controller: list,
        children: [
          ChatSwipeReply(
            canStart: () => true,
            onReply: () => model.applied++,
            child: const SizedBox(height: 1200),
          ),
        ],
      ),
    ));
    const start = Offset(260, 260);
    const right = Offset(88, 0);
    await tester.dragFrom(start, const Offset(38, 0));
    await tester.dragFrom(start, -right);
    await tester.dragFrom(start, right, kind: PointerDeviceKind.mouse);
    await tester.dragFrom(const Offset(12, 200), right);
    final cancel = await tester.startGesture(start);
    await cancel.moveBy(right);
    await cancel.cancel();
    final held = await tester.startGesture(start);
    await held.moveBy(right, timeStamp: const Duration(seconds: 1));
    await held.up();
    await tester.dragFrom(start, const Offset(90, -220));
    await tester.pumpAndSettle();
    expect(list.offset, greaterThan(0));
    expect(_cue, findsNothing);
    expect(model.applied, 0);
  });

  testWidgets('scrolling a wide code block never quotes the answer',
      (tester) async {
    model.answer.content = '```text\n${'word ' * 80}\n```';
    await _mount(tester, model);
    final scroll = find.descendant(
        of: _body,
        matching: find.byWidgetPredicate((widget) =>
            widget is Scrollable &&
            axisDirectionToAxis(widget.axisDirection) == Axis.horizontal));
    final code = tester.state<ScrollableState>(scroll).position;
    expect(code.maxScrollExtent, greaterThan(200));
    await tester.drag(scroll, const Offset(100, 0));
    await tester.pumpAndSettle();
    expect(model.applied, 0);
    code.jumpTo(200);
    await tester.pump();
    await tester.drag(scroll, const Offset(120, 0));
    await tester.pump();
    expect(_cue, findsNothing);
    expect(code.pixels, lessThan(200));
    expect(model.applied, 0);
  });
}
