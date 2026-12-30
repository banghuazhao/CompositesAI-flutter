import 'package:domain/auth/entities/user.dart';
import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/model/chat_answer_document.dart';
import 'package:swiftcomp/presentation/chat/views/chat_code_block.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/chat/views/ai_markdown_message.dart';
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
    user = User(id: 'account-a', email: 'a@example.test');
  }

  bool streaming = false;

  @override
  bool get isSendingMessage => streaming;
  @override
  bool get isLoadingMessages => false;
  @override
  bool get canRegenerate => false;

  void show(Chat? chat, List<Message> history) {
    selectedChat = chat;
    messages = List.of(history);
    notifyListeners();
  }

  void changed() => notifyListeners();
}

final _chatA = Chat(id: 'a', title: 'A');
final _chatB = Chat(id: 'b', title: 'B');

Message _answer(String text) => Message(
      role: 'assistant',
      content: text,
    );

Future<void> _pump(WidgetTester tester, ChatViewModel model,
    {Locale locale = const Locale('en'),
    Size size = const Size(600, 700),
    double scale = 1}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider<ChatViewModel>.value(
    value: model,
    child: MaterialApp(
      locale: locale,
      supportedLocales: S.delegate.supportedLocales,
      localizationsDelegates: const [
        S.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: const Scaffold(body: MessageList(bottomContentPadding: 20)),
    ),
  ));
  await tester.pumpAndSettle();
}

final _reader = find.byKey(const Key('chat-answer-reader'));
final _outline = find.byKey(const Key('chat-reader-outline'));
final _progress = find.byKey(const Key('chat-reader-progress'));
Finder _open(Message answer) => find.byKey(ValueKey('chat-read-${answer.id}'));

void main() {
  test('mixed math notation preserves prices and inline code', () {
    const raw = r'`$a $b` costs $10 to $20. \(x\) and $E_1$ or \$5.';
    final block = ChatAnswerDocument.parse(raw).blocks.single;
    expect(block.text, raw);
    expect(block.displayMarkdown,
        r'`$a $b` costs $10 to $20. \(x\) and \(E_1\) or $5.');
    expect(ChatAnswerDocument.parse(r'$$\alpha^2$$').blocks.single.text,
        r'\alpha^2');
  });

  test('navigation ignores code and quoted headings and respects fence length',
      () {
    const markdown = r'''
# **Alpha** ###
> ## Quoted
>
> Context
````shell
# Comment
echo "$a $b"
```
````
## [Alpha](https://example.org)
\[
 \frac{1}{2}
\]
~~~dart
# Unfinished
''';
    final doc = ChatAnswerDocument.parse(markdown.replaceAll('\n', '\r\n'));
    expect(doc.blocks.map((b) => b.kind), [
      ChatBlockKind.heading,
      ChatBlockKind.quotation,
      ChatBlockKind.code,
      ChatBlockKind.heading,
      ChatBlockKind.formula,
      ChatBlockKind.code,
    ]);
    expect(doc.blocks.first.title, 'Alpha');
    expect(doc.blocks[1].text, '## Quoted\n\nContext');
    expect(doc.blocks[2].text, '# Comment\necho "\$a \$b"\n```\n');
    expect(doc.blocks[3].title, 'Alpha');
    expect(doc.blocks[3].level, 2);
    expect(doc.blocks[4].text, r'\frac{1}{2}');
    expect(doc.blocks.last.closed, isFalse);
  });

  testWidgets(
      'headings, paragraphs, lists, quotes and shell code remain readable',
      (tester) async {
    const content = r'''
# Results
## Details
Compare **weight** and `E_1`.

- One ply
- Two plies

> **Note** first
>
> Then compare.

```sh
echo "$alpha $beta"
```
''';
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: AiMarkdownMessage(markdown: content)))));
    final styles = tester
        .widgetList<GptMarkdown>(find.byType(GptMarkdown))
        .map((w) => w.style!)
        .toList();
    expect(styles[0].fontSize, greaterThan(styles[1].fontSize!));
    expect(styles[1].fontSize, greaterThan(styles[2].fontSize!));
    expect(find.text('•'), findsNWidgets(2));
    expect(
        find.textContaining('Then compare.', findRichText: true), findsWidgets);
    expect(tester.widget<ChatCodeBlock>(find.byType(ChatCodeBlock)).code,
        r'echo "$alpha $beta"' '\n');
    expect(tester.takeException(), isNull);
  });

  late _Model model;
  late Message answer;
  setUp(() {
    model = _Model();
    answer = _answer('# Overview\n${'Consider the loading. ' * 50}\n\n'
        '## Details\n${'Check each ply. ' * 60}\n\n'
        '## Details\n${'The final value. ' * 65}');
    model.show(_chatA, [answer]);
  });
  tearDown(() => model.dispose());

  testWidgets(
      'outline distinguishes duplicate headings, anchors size changes and preserves chat offset',
      (tester) async {
    await _pump(tester, model);
    model.scrollController.jumpTo(8);
    await tester.pumpAndSettle();
    final before = model.scrollController.offset;
    await tester.tap(_open(answer));
    await tester.pumpAndSettle();
    expect(_reader, findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(_progress).value, 0);
    await tester.tap(_outline);
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('chat-reader-section-4')));
    await tester.pumpAndSettle();
    expect(tester.widget<LinearProgressIndicator>(_progress).value,
        greaterThan(.5));
    final target = find
        .byWidgetPredicate((w) => w is GptMarkdown && w.data == 'Details')
        .last;
    final y = tester.getTopLeft(target).dy;
    expect(y, inInclusiveRange(48, 112));
    final height = tester.getSize(target).height;
    await tester.tap(find.byTooltip('Increase text size'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(target).dy, closeTo(y, 2));
    expect(tester.getSize(target).height, greaterThan(height));
    await tester.tap(_outline);
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<ListTile>(
                find.byKey(const ValueKey('chat-reader-section-4')))
            .selected,
        isTrue);
    await tester.tap(find.descendant(
        of: find.byType(Drawer), matching: find.text('Back to top')));
    await tester.pumpAndSettle();
    expect(tester.widget<LinearProgressIndicator>(_progress).value, 0);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(_reader, findsNothing);
    expect(model.scrollController.offset, before);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'reading a collapsed response and quoting text keeps it collapsed',
      (tester) async {
    model.composerTextController.text = 'My question';
    await _pump(tester, model);
    await tester.tap(find.byKey(ValueKey('chat-answer-toggle-${answer.id}')));
    await tester.pumpAndSettle();
    await tester.tap(_open(answer));
    await tester.pumpAndSettle();
    final reader =
        tester.widget<AiMarkdownMessage>(find.byType(AiMarkdownMessage));
    expect(reader.markdown, answer.content);
    reader.onQuoteReply!('Check each ply.');
    await tester.pumpAndSettle();
    expect(_reader, findsNothing);
    expect(find.text('Expand answer'), findsOneWidget);
    expect(
        model.composerTextController.text, '> Check each ply.\n\nMy question');
    expect(model.messages, [answer]);
  });

  testWidgets(
      'short answers open from More, with no unnecessary outline or progress',
      (tester) async {
    answer.content = 'Just one line.';
    await _pump(tester, model);
    await tester.tap(find.byKey(ValueKey('chat-message-more-${answer.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('chat-read-menu-${answer.id}')));
    await tester.pumpAndSettle();
    expect(_reader, findsOneWidget);
    expect(_outline, findsNothing);
    expect(_progress, findsNothing);
    expect(find.text('Back to top'), findsNothing);
  });

  testWidgets('returning from the reader never overwrites an active IME range',
      (tester) async {
    await _pump(tester, model);
    await tester.tap(_open(answer));
    await tester.pumpAndSettle();
    final reader =
        tester.widget<AiMarkdownMessage>(find.byType(AiMarkdownMessage));
    const editing = TextEditingValue(
      text: 'ceng',
      selection: TextSelection.collapsed(offset: 4),
      composing: TextRange(start: 0, end: 4),
    );
    model.composerTextController.value = editing;
    reader.onQuoteReply!('Check each ply.');
    await tester.pumpAndSettle();
    expect(model.composerTextController.value, editing);
  });

  for (final reason in ['switch', 'stream', 'edit', 'logout', 'dispose']) {
    testWidgets('reader closes and blocks stale selection on $reason',
        (tester) async {
      await _pump(tester, model);
      final button = tester.widget<IconButton>(_open(answer));
      button.onPressed!();
      await tester.pumpAndSettle();
      final quote = tester
          .widget<AiMarkdownMessage>(find.byType(AiMarkdownMessage))
          .onQuoteReply!;
      await tester.tap(_outline);
      await tester.pumpAndSettle();
      switch (reason) {
        case 'switch':
          model.show(_chatB, [_answer('New')]);
          model.show(_chatA, [answer]);
        case 'stream':
          model.streaming = true;
          model.changed();
        case 'edit':
          answer.content = 'Changed';
          model.changed();
        case 'logout':
          model.isLoggedIn = false;
          model.changed();
        case 'dispose':
          model.dispose();
      }
      await tester.pumpAndSettle();
      button.onPressed!();
      quote('Old selection');
      await tester.pumpAndSettle();
      expect(_reader, findsNothing);
      expect(find.byType(Drawer), findsNothing);
      if (!model.isDisposed) expect(model.composerTextController.text, isEmpty);
      if (model.streaming) expect(_open(answer), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final locale in [
    const Locale('en'),
    const Locale('zh'),
    const Locale('zh', 'HK')
  ]) {
    testWidgets(
        '$locale, 320px and double text scale keep reader controls usable',
        (tester) async {
      answer.content = '# 纤维与树脂\n> 先比较纤维含量。\n\n'
          '- 第一项\n- 第二项\n\n## 结论\n${'See table. ' * 10}';
      await _pump(tester, model,
          locale: locale, size: const Size(320, 680), scale: 2);
      await tester.tap(_open(answer));
      await tester.pumpAndSettle();
      expect(_outline.hitTestable(), findsOneWidget);
      final strings = S.of(tester.element(_reader));
      await tester.tap(find.byTooltip(strings.Chat_reader_larger));
      await tester.pumpAndSettle();
      await tester.tap(_outline);
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
