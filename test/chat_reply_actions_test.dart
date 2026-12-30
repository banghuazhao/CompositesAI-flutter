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
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/model/chat_quote.dart';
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
final _removeQuote = find.byKey(const Key('chat-remove-quote'));
final _undo = find.byKey(const Key('chat-undo-clear-draft'));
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

  test('only complete leading draft quotations can be removed', () {
    for (final text in [
      '',
      'a > b',
      '>0.5 mm\n\nWhy?',
      'Notes\n\n> Source\n\nWhy?',
      '> Incomplete',
      '> Quoted\nMy own line\n\nWhy?',
    ]) {
      expect(chatDraftQuoteLength(text), 0, reason: text);
    }
    const prefix = '> First\n>\n> Paragraph\n\n> Second\r\n\r\n';
    for (final reply in ['', '  Why?\n', '> 5 mm', '> One\nTwo\n\n']) {
      expect(chatDraftQuoteLength('$prefix$reply'), prefix.length);
    }
    expect(splitChatReply('> Source\n\n'), isNull);
  });

  test('quote removal shifts reversed selections and clamps a partial range',
      () {
    const prefix = '> 第一段\n>\n> 第二段\n\n> Last\n\n';
    const reply = '  碳纤维 🧪\n';
    final controller = model.composerTextController;
    final draft = TextEditingValue(
      text: '$prefix$reply',
      selection: TextSelection(
        baseOffset: prefix.length + 5,
        extentOffset: 2,
        affinity: TextAffinity.upstream,
        isDirectional: true,
      ),
    );
    controller.value = draft;
    final request = model.prepareQuoteRemoval()!;
    final undo = model.removeComposerQuote(request)!;
    expect(controller.text, reply);
    expect(controller.selection,
        draft.selection.copyWith(baseOffset: 5, extentOffset: 0));
    expect(model.undoClearComposerDraft(undo), isTrue);
    expect(controller.value, draft);
    expect(model.removeComposerQuote(request), isNull);
    expect(model.sent, isEmpty);
  });

  test('quote removal rejects stale drafts, chats and active IME composing',
      () {
    const text = '> Quoted\n\n草稿';
    final controller = model.composerTextController..text = text;
    final stale = model.prepareQuoteRemoval()!;
    controller.text = '$text edited';
    controller.text = text;
    expect(model.removeComposerQuote(stale), isNull);
    final switched = model.prepareQuoteRemoval()!;
    final chat = model.selectedChat;
    model.selectedChat = Chat(id: 'b', title: 'Other');
    model.selectedChat = chat;
    expect(model.removeComposerQuote(switched), isNull);
    final pending = model.prepareQuoteRemoval()!;
    controller.value = controller.value.copyWith(
      composing: TextRange(start: text.length - 2, end: text.length),
    );
    expect(model.prepareQuoteRemoval(), isNull);
    expect(model.removeComposerQuote(pending), isNull);
    expect(controller.text, text);
    controller.clearComposing();
    final undo = model.removeComposerQuote(model.prepareQuoteRemoval()!)!;
    controller.value = controller.value.copyWith(
      composing: const TextRange(start: 0, end: 2),
    );
    expect(model.undoClearComposerDraft(undo), isFalse);
    controller.clearComposing();
    expect(model.undoClearComposerDraft(undo), isFalse);
    expect(controller.text, '草稿');
    expect(model.sent, isEmpty);
  });

  testWidgets('remove quote keeps the reply, selection, file and local Undo',
      (tester) async {
    const file = ChatFile(id: 'file', name: 'Test.pdf', url: '');
    const reply = TextEditingValue(
      text: '  Why?\n',
      selection: TextSelection(baseOffset: 5, extentOffset: 2),
    );
    model.toggleKnowledgeFile(file);
    model.composerTextController.value = reply;
    await _mount(tester, model, width: 320);
    expect(_removeQuote, findsNothing);
    await tester
        .tap(find.byKey(ValueKey('chat-inline-quote-${model.answer.id}')));
    await tester.pumpAndSettle();
    final original = model.composerTextController.value;
    expect(find.byTooltip('Remove quote'), findsOneWidget);
    expect(tester.getSize(_removeQuote).height, greaterThanOrEqualTo(48));
    await tester.tap(_removeQuote);
    await tester.pumpAndSettle();
    expect(_removeQuote, findsNothing);
    expect(find.text('Quote removed.'), findsOneWidget);
    expect(model.composerTextController.value, reply);
    expect(model.pendingFiles, [file]);
    expect(tester.widget<TextField>(_composer).focusNode!.hasFocus, isTrue);
    await tester.tap(_undo);
    await tester.pumpAndSettle();
    expect(model.composerTextController.value, original);
    expect(model.pendingFiles, [file]);
    expect(_removeQuote, findsOneWidget);
    await tester.tap(_removeQuote);
    await tester.pumpAndSettle();
    final undo = tester.widget<TextButton>(_undo).onPressed!;
    await tester.enterText(_composer, 'New reply');
    await tester.pumpAndSettle();
    expect(_undo, findsNothing);
    undo();
    expect(model.composerTextController.text, 'New reply');
    expect(model.sent, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('quote-only draft supports removal and Undo at 320px and 2x',
      (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    model.quoteAnswer('Quoted');
    final controller = model.composerTextController;
    final draft = controller.value;
    await _mount(tester, model, width: 320);
    await tester.tap(_removeQuote);
    await tester.pumpAndSettle();
    expect(controller.text, isEmpty);
    await tester.tap(_undo);
    await tester.pumpAndSettle();
    expect(controller.value, draft);
    await tester.tap(find.byKey(const Key('chat-inline-expand')));
    await tester.pumpAndSettle();
    await tester.tap(_removeQuote.hitTestable());
    await tester.pumpAndSettle();
    expect(controller.text, isEmpty);
    await tester.tap(_undo.hitTestable());
    await tester.pumpAndSettle();
    expect(controller.value, draft);
    expect(model.sent, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'a folded answer keeps a live reply, IME range, file and an exact send',
      (tester) async {
    final source = 'Carbon α and glass 👩🏽‍🔬. ' * 20;
    final prefix = '${chatBlockquote(source)}\n\n';
    const file = ChatFile(id: 'a1', name: 'Report.pdf', url: '');
    model.toggleKnowledgeFile(file);
    final draft = model.composerTextController..text = '已有回复';
    draft.selection = const TextSelection(baseOffset: 2, extentOffset: 1);
    expect(model.quoteAnswer(source), isTrue);
    await _mount(tester, model, width: 375);
    final field = tester.widget<TextField>(_composer);
    final reply = field.controller!;
    expect(find.byKey(const Key('chat-quote-banner')), findsOneWidget);
    expect(reply.text, '已有回复');
    expect(
        reply.selection, const TextSelection(baseOffset: 2, extentOffset: 1));
    expect(tester.getSize(_composer).height, lessThan(90));
    await tester.tap(_composer);
    await tester.pumpAndSettle();
    const composing = TextEditingValue(
      text: '比较 ti',
      selection: TextSelection.collapsed(offset: 5),
      composing: TextRange(start: 3, end: 5),
    );
    tester.testTextInput.updateEditingValue(composing);
    await tester.pumpAndSettle();
    expect(draft.text, '$prefix${composing.text}');
    expect(draft.value.composing,
        TextRange(start: prefix.length + 3, end: prefix.length + 5));
    expect(find.byKey(const Key('chat-remove-quote')), findsNothing);
    expect(
        tester
            .widget<InkWell>(find.byKey(const Key('chat-quote-toggle')))
            .onTap,
        isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(model.sent, isEmpty);
    const answer = '比较体积分数';
    final expected = '$prefix$answer';
    await tester.enterText(_composer, answer);
    await tester.pumpAndSettle();
    expect(draft.text, expected);
    expect(model.pendingFiles, [file]);
    await tester.tap(find.byKey(const Key('chat-quote-toggle')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(_composer).controller, same(draft));
    expect(draft.text, expected);
    await tester.tap(find.byKey(const Key('chat-quote-toggle')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(_composer).controller!.text, answer);
    expect(field.focusNode!.hasFocus, isTrue);
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();
    expect(model.sent, [expected]);
    expect(draft.text, isEmpty);
    expect(find.byKey(const Key('chat-quote-banner')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'a collapsed quote survives full-screen editing, removal, undo and chat changes',
      (tester) async {
    final source = 'Lamina analysis\n' * 10;
    final draft = model.composerTextController;
    model.quoteAnswer(source);
    final prefix = draft.text;
    await _mount(tester, model, width: 320);
    await tester.enterText(_composer, 'Why?');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat-inline-expand')));
    await tester.pumpAndSettle();
    final expanded = find.byKey(const Key('chat-expanded-composer'));
    expect(
        tester.widget<TextField>(expanded).controller!.text, '${prefix}Why?');
    await tester.enterText(expanded, '${prefix}Which?');
    await tester.tap(find.byKey(const Key('chat-expanded-composer-done')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(_composer).controller!.text, 'Which?');
    await tester.tap(_removeQuote);
    await tester.pumpAndSettle();
    expect(draft.text, 'Which?');
    await tester.tap(_undo);
    await tester.pumpAndSettle();
    expect(draft.text, '${prefix}Which?');
    expect(tester.widget<TextField>(_composer).controller!.text, 'Which?');
    final first = model.selectedChat;
    model.selectedChat = Chat(id: 'fresh', title: 'Fresh');
    model.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chat-quote-banner')), findsNothing);
    await tester.enterText(_composer, 'A separate draft');
    model.selectedChat = first;
    model.notifyListeners();
    await tester.pumpAndSettle();
    expect(model.composerTextController.text, '${prefix}Which?');
    expect(tester.widget<TextField>(_composer).controller!.text, 'Which?');
    expect(model.sent, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'short keyboard viewport keeps the reply field and send action reachable',
      (tester) async {
    model.toggleKnowledgeFile(
        const ChatFile(id: 'doc', name: 'Report.pdf', url: ''));
    model.quoteAnswer('A long source. ' * 26);
    final quote = model.composerTextController.text;
    await _mount(tester, model, width: 600);
    tester.view.physicalSize = const Size(600, 375);
    tester.view.viewInsets = const FakeViewPadding(bottom: 155);
    await tester.pumpAndSettle();
    await tester.enterText(_composer, 'What changes?');
    await tester.pumpAndSettle();
    final send = find.byTooltip('Send message');
    expect(tester.getCenter(send).dy, lessThan(220));
    expect(_composer.hitTestable(), findsOneWidget);
    expect(send.hitTestable(), findsOneWidget);
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(model.sent, ['${quote}What changes?']);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'wrapped Chinese quotes keep the question visible on narrow screens',
      (tester) async {
    const quote = '碳纤维复合材料适合轻量化应用，玻璃纤维则具有良好的电绝缘性能。\n\n可先比较两者的弯曲刚度。';
    final draft = model.composerTextController..text = '怎么测？';
    model.quoteAnswer(quote);
    await _mount(tester, model, width: 320);
    expect(tester.widget<TextField>(_composer).controller!.text, '怎么测？');
    await tester.tap(find.byKey(const Key('chat-quote-toggle')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(_composer).controller, draft);
    expect(draft.text, '${chatBlockquote(quote)}\n\n怎么测？');
  });

  testWidgets(
      'sent quote-only messages link known sources but leave comparisons alone',
      (tester) async {
    model.messages = [
      model.answer,
      Message(role: 'user', content: chatBlockquote(model.answer.content)),
      Message(role: 'user', content: '> 0.5 mm'),
    ];
    await _mount(tester, model);
    expect(find.byKey(const Key('chat-view-quote-source')), findsOneWidget);
    expect(find.text('> 0.5 mm'), findsOneWidget);
    expect(model.messages[1].content, chatBlockquote(model.answer.content));
  });

  testWidgets('sent long quotations collapse independently of the question',
      (tester) async {
    final source = 'Stacking sequence. ' * 18;
    final raw = '${chatBlockquote(source)}\n\nWhy?';
    model.messages = [Message(role: 'user', content: raw)];
    await _mount(tester, model, width: 320);
    final toggle = find.byKey(const Key('chat-sent-quote-toggle'));
    expect(tester.widget<Text>(find.text(source)).maxLines, 3);
    expect(find.text('Why?'), findsOneWidget);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.text(source)).maxLines, isNull);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.text(source)).maxLines, 3);
    expect(model.messages.single.content, raw);
  });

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

  test('draft edits skip earlier quotes and suggestions and respect IME', () {
    final controller = model.composerTextController;
    expect(model.quoteAnswer('Check the edges?'), isTrue);
    expect(model.draftFollowUp('Check the edges?', source: 'First'), isTrue);
    expect(model.draftFollowUp('Another question?'), isTrue);
    controller.selection = const TextSelection(baseOffset: 9, extentOffset: 5);
    final before = controller.value;
    final revision = model.composerReplacementRevision;
    expect(model.quoteAnswer('Check the edges?'), isTrue);
    expect(model.draftFollowUp('Check the edges?', source: 'First'), isTrue);
    expect(controller.value, before);
    expect(controller.text,
        '> First\n\n> Check the edges?\n\nCheck the edges?\n\nAnother question?');
    expect(model.composerReplacementRevision, revision);
    const composing =
        TextEditingValue(text: 'ceng', composing: TextRange(start: 0, end: 4));
    controller.value = composing;
    expect(model.draftFollowUp('Why?'), isFalse);
    expect(model.draftFollowUp('Why?', source: 'First'), isFalse);
    expect(controller.value, composing);
  });

  void addLaterTurn() {
    model.answer.parentId = model.question.id;
    model.messages = [
      model.question,
      model.answer,
      Message(role: 'user', content: 'What is stiffness?'),
      Message(role: 'assistant', content: 'See the elastic modulus.')
        ..isDone = true,
    ];
  }

  Finder earlier() =>
      find.byKey(ValueKey('chat-follow-up-answer-${model.answer.id}'));

  testWidgets(
      'follow up on an earlier answer adds source and question in one edit',
      (tester) async {
    addLaterTurn();
    const file = ChatFile(id: 'file', name: 'Test.pdf', url: '');
    model.toggleKnowledgeFile(file);
    final controller = model.composerTextController
      ..text = '> Notes\n\nMy draft';
    await _mount(tester, model, width: 390);
    await tester.tap(earlier());
    await tester.pumpAndSettle();
    final sheet = find.byKey(const Key('chat-follow-up-sheet'));
    expect(
        find.descendant(of: sheet, matching: find.text(model.question.content)),
        findsOneWidget);
    final question = S.of(tester.element(sheet)).Chat_follow_up_delamination;
    final button = _followUp(model.answer, 0);
    expect(find.descendant(of: button, matching: find.text(question)),
        findsOneWidget);
    final before = model.composerReplacementRevision;
    await tester.tap(button);
    await tester.pumpAndSettle();
    final draft =
        '${chatBlockquote(model.answer.content)}\n\n> Notes\n\nMy draft\n\n$question';
    expect(sheet, findsNothing);
    expect(model.composerReplacementRevision, before + 1);
    expect(controller.text, draft);
    expect(model.pendingFiles, [file]);
    expect(tester.widget<TextField>(_composer).focusNode!.hasFocus, isTrue);
    expect(model.sent, isEmpty);
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();
    expect(model.sent, [draft]);
  });

  testWidgets(
      'cancelling does nothing, custom follow-up only quotes the source',
      (tester) async {
    addLaterTurn();
    final controller = model.composerTextController..text = 'Why?';
    await _mount(tester, model);
    await tester.tap(earlier());
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CloseButton).last);
    await tester.pumpAndSettle();
    expect(controller.text, 'Why?');
    await tester.tap(earlier());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat-custom-follow-up')));
    await tester.pumpAndSettle();
    expect(controller.text, '${chatBlockquote(model.answer.content)}\n\nWhy?');
    expect(model.sent, isEmpty);
  });

  for (final change in ['parent', 'answer', 'chat ABA']) {
    testWidgets('earlier follow-up selection retires after $change changes',
        (tester) async {
      addLaterTurn();
      await _mount(tester, model);
      await tester.tap(earlier());
      await tester.pumpAndSettle();
      final tap =
          tester.widget<TextButton>(_followUp(model.answer, 0)).onPressed!;
      switch (change) {
        case 'parent':
          model.question.content = 'Changed';
        case 'answer':
          model.messages[1] = Message.fromJson(model.answer.toJson());
        case 'chat ABA':
          final chat = model.selectedChat;
          model.selectedChat = Chat(id: 'b', title: 'Other');
          model.selectedChat = chat;
      }
      model.notifyListeners();
      model.composerTextController.text = 'Keep this';
      tap();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chat-follow-up-sheet')), findsNothing);
      expect(model.composerTextController.text, 'Keep this');
      expect(model.sent, isEmpty);
    });
  }

  testWidgets('a follow-up quotes only the next question, without nesting',
      (tester) async {
    model.question.content = '> Original reply\n\nFollow-up?';
    await _mount(tester, model);
    await tester
        .tap(find.byKey(ValueKey('chat-message-more-${model.question.id}')));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(ValueKey('chat-quote-message-${model.question.id}')));
    await tester.pumpAndSettle();
    expect(model.composerTextController.text, '> Follow-up?\n\n');
    expect(model.question.content, '> Original reply\n\nFollow-up?');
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
