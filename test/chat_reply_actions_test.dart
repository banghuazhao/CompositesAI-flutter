import 'package:domain/auth/entities/user.dart';
import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_file.dart';
import 'package:domain/chat/entities/chat_quota.dart';
import 'package:domain/chat/entities/chat_stream_event.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/chat/views/ai_markdown_message.dart';
import 'package:swiftcomp/presentation/chat/views/chat_screen.dart';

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

  final question = Message(role: 'user', content: 'What is delamination?');
  final answer = Message(
    role: 'assistant',
    content: 'Delamination separates adjacent layers.\nIt can spread.',
  )..isDone = true;
  final sent = <String>[];
  bool streaming = false;

  @override
  bool get isSendingMessage => streaming;
  @override
  Future<void> fetchAuthSessionNew() async {}
  @override
  Future<void> fetchChats() async {}
  @override
  Future<void> fetchTools() async {}
  @override
  Future<void> sendInputMessage(String text,
      {VoidCallback? onMessageAccepted}) async {
    sent.add(text);
    onMessageAccepted?.call();
  }
}

final _composer = find.byKey(const Key('chat-composer'));
Finder _followUp(Message answer, int index) =>
    find.byKey(ValueKey('chat-follow-up-${answer.id}-$index'));

Future<void> _mount(WidgetTester tester, _Model model,
    {double width = 600}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 1100);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider<ChatViewModel>.value(
    value: model,
    child: const MaterialApp(
      localizationsDelegates: [S.delegate],
      home: ChatScreen(),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  late _Model model;
  setUp(() => model = _Model());
  tearDown(() => model.dispose());

  testWidgets('typing short drafts does not rebuild the answer',
      (tester) async {
    // Leave space for Flutter's wide fixed-width test font.
    await _mount(tester, model, width: 430);
    await tester.tap(_composer);
    await tester.pumpAndSettle();
    final markdown = find.byType(AiMarkdownMessage);
    final before = tester.widget(markdown);
    final field = tester.widget<TextField>(_composer);
    final controller = field.controller!;
    final more = find.byKey(const Key('chat-composer-more'));
    final expand = find.byKey(const Key('chat-inline-expand'));
    expect(
        tester.getCenter(more).dy, closeTo(tester.getCenter(_composer).dy, 1));
    await tester.enterText(_composer, 'What next?');
    await tester.pumpAndSettle();
    expect(tester.widget(markdown), same(before));
    expect(expand, findsNothing);
    expect(find.byTooltip('Send message'), findsOneWidget);

    const draft = 'What next?\nCan you give an example?';
    const selection = TextSelection(baseOffset: 12, extentOffset: 15);
    controller.value =
        const TextEditingValue(text: draft, selection: selection);
    await tester.pumpAndSettle();
    expect(
        tester.widget<TextField>(_composer).focusNode, same(field.focusNode));
    expect(field.focusNode!.hasFocus, isTrue);
    expect(tester.getRect(more).top,
        greaterThanOrEqualTo(tester.getRect(_composer).bottom));
    await tester.tap(expand);
    await tester.pumpAndSettle();
    final full = tester
        .widget<TextField>(find.byKey(const Key('chat-expanded-composer')));
    expect(full.controller, same(controller));
    expect(controller.selection, selection);
    await tester.tap(find.byKey(const Key('chat-expanded-composer-done')));
    await tester.pumpAndSettle();
    expect(controller.text, draft);
    await tester.enterText(_composer, '');
    await tester.pumpAndSettle();
    expect(
        tester.getCenter(more).dy, closeTo(tester.getCenter(_composer).dy, 1));
    expect(find.byTooltip('Start voice input'), findsOneWidget);
    expect(model.sent, isEmpty);
  });

  testWidgets('inline quote adds the answer to a draft without sending it',
      (tester) async {
    await _mount(tester, model, width: 430);
    final id = model.answer.id;
    final quote = find.byKey(ValueKey('chat-inline-quote-$id'));
    final time = find.byKey(ValueKey('chat-message-time-$id'));
    expect(tester.getCenter(quote).dy, closeTo(tester.getCenter(time).dy, 1));
    expect(tester.getSize(quote).height, greaterThanOrEqualTo(48));
    await tester.enterText(_composer, 'Why?');
    await tester.pumpAndSettle();
    await tester.tap(quote);
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(_composer);
    expect(field.focusNode!.hasFocus, isTrue);
    expect(field.controller!.text,
        '> Delamination separates adjacent layers.\n> It can spread.\n\nWhy?');
    expect(model.sent, isEmpty);
  });

  testWidgets('follow-ups can be hidden and reopened without modifying a draft',
      (tester) async {
    await _mount(tester, model, width: 320);
    final questions = find.text('Follow-up questions');
    final first = _followUp(model.answer, 0);
    expect(first, findsOneWidget);
    await tester.tap(questions);
    await tester.pumpAndSettle();
    expect(first, findsNothing);
    await tester.enterText(_composer, 'More details about the inspection.');
    await tester.pumpAndSettle();
    expect(first, findsNothing);
    await tester.tap(questions);
    await tester.pumpAndSettle();
    expect(first, findsOneWidget);
    expect(model.composerTextController.text,
        'More details about the inspection.');
    expect(model.sent, isEmpty);
  });

  testWidgets('follow-ups preserve the draft and file until explicit send',
      (tester) async {
    const file = ChatFile(id: 'file', name: 'Test.pdf', url: '');
    model.toggleKnowledgeFile(file);
    model.composerTextController.text = 'Keep my notes.';
    await _mount(tester, model, width: 320);
    final first = _followUp(model.answer, 0);
    final second = _followUp(model.answer, 1);
    String label(Finder button) => tester
        .widget<Text>(find.descendant(of: button, matching: find.byType(Text)))
        .data!;
    final suggestion = label(first);
    expect(suggestion, isNotEmpty);
    expect(label(second), isNot(suggestion));
    await tester.tap(first);
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(_composer);
    expect(field.focusNode!.hasFocus, isTrue);
    expect(field.controller!.text, 'Keep my notes.\n\n$suggestion');
    expect(model.pendingFiles, [file]);
    expect(model.sent, isEmpty);
    await tester.enterText(_composer, '$suggestion Please give details.');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();
    expect(model.sent, ['$suggestion Please give details.']);
  });

  testWidgets('an earlier answer can be quoted while only the latest suggests',
      (tester) async {
    final latest = Message(role: 'assistant', content: 'Check the edges.')
      ..isDone = true;
    model.messages = [
      ...model.messages,
      Message(role: 'user', content: 'Where should I look?'),
      latest,
    ];
    await _mount(tester, model);
    expect(_followUp(model.answer, 0), findsNothing);
    expect(_followUp(latest, 0), findsOneWidget);
    model.composerTextController.text = 'Why?';
    tester
        .widget<AiMarkdownMessage>(find.byType(AiMarkdownMessage).first)
        .onQuoteReply!('adjacent layers.\nIt can spread.');
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(_composer);
    expect(field.focusNode!.hasFocus, isTrue);
    expect(
        field.controller!.text, '> adjacent layers.\n> It can spread.\n\nWhy?');
    expect(model.sent, isEmpty);
    expect(model.answer.content, startsWith('Delamination'));
  });

  testWidgets('full answer quote and a follow-up form one editable reply',
      (tester) async {
    model.answer.content = 'First line.\r\n\r\nA second paragraph.';
    await _mount(tester, model);
    await tester
        .tap(find.byKey(ValueKey('chat-message-more-${model.answer.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quote full answer'));
    await tester.pumpAndSettle();

    const quote = '> First line.\n>\n> A second paragraph.\n\n';
    final field = tester.widget<TextField>(_composer);
    expect(field.focusNode!.hasFocus, isTrue);
    expect(field.controller!.text, quote);
    expect(field.controller!.selection,
        TextSelection.collapsed(offset: quote.length));
    final button = _followUp(model.answer, 0);
    for (var tap = 0; tap < 2; tap++) {
      await tester.tap(button);
      await tester.pumpAndSettle();
    }
    final question =
        S.of(tester.element(_composer)).Chat_follow_up_delamination;
    expect(field.controller!.text, '$quote$question');
    expect(model.sent, isEmpty);
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();
    expect(model.sent, ['$quote$question']);
    expect(field.controller!.text, isEmpty);
  });

  testWidgets('sent replies distinguish quoted text without rewriting history',
      (tester) async {
    const raw = '> Quoted line.\n>\n> Another paragraph.\n\nWhy?';
    final reply = Message(role: 'user', content: raw);
    model.messages = [reply];
    await _mount(tester, model);
    expect(find.text('Quoted line.\n\nAnother paragraph.'), findsOneWidget);
    expect(find.text('Why?'), findsOneWidget);
    expect(model.messages.single.content, raw);
  });

  for (final change in ['chat ABA', 'account', 'answer edit', 'new variant']) {
    testWidgets('old reply actions cannot edit the draft after $change',
        (tester) async {
      await _mount(tester, model);
      final suggest =
          tester.widget<TextButton>(_followUp(model.answer, 0)).onPressed!;
      final quote = tester
          .widget<AiMarkdownMessage>(find.byType(AiMarkdownMessage))
          .onQuoteReply!;
      switch (change) {
        case 'chat ABA':
          final original = model.selectedChat;
          model.selectedChat = Chat(id: 'b', title: 'Other');
          model.selectedChat = original;
        case 'account':
          model.user = User(id: 'b', email: 'b@example.test');
        case 'answer edit':
          model.answer.content = 'Changed';
        case 'new variant':
          model.messages = [
            model.question,
            Message(role: 'assistant', content: model.answer.content),
          ];
      }
      model.composerTextController.text = 'Keep this';
      suggest();
      quote('adjacent layers');
      await tester.pumpAndSettle();
      expect(model.composerTextController.text, 'Keep this');
      expect(model.sent, isEmpty);
    });
  }

  testWidgets('no follow-ups for unfinished, stopped or quota-limited answers',
      (tester) async {
    await _mount(tester, model);
    final button = _followUp(model.answer, 0);
    expect(button, findsOneWidget);
    Future<void> checkHidden() async {
      model.notifyListeners();
      await tester.pump();
      expect(button, findsNothing);
    }

    model.streaming = true;
    await checkHidden();
    model.streaming = false;
    for (final action in ['response_stopped', 'response_interrupted']) {
      model.answer.statusHistory = [ToolStatus(action: action, done: true)];
      await checkHidden();
    }
    model.answer.statusHistory = [];
    model.answer.quotaError = ChatQuotaException(kind: ChatQuotaKind.queries);
    await checkHidden();
    model.answer.quotaError = null;
    model.answer.content = '';
    await checkHidden();
  });
}
