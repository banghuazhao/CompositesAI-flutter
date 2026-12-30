import 'package:domain/chat/entities/message.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/model/chat_message_search.dart';
import 'package:swiftcomp/presentation/chat/views/chat_search_context.dart';

Finder _key(String key) => find.byKey(Key(key));
final _text = _key('chat-search-context-text');
final _scroll = _key('chat-search-context-scroll');
final _previous = _key('chat-search-prev-hit');
final _next = _key('chat-search-next-hit');
final _copy = _key('chat-search-context-copy');
final _jump = _key('chat-search-context-jump');

TextSpan _active(WidgetTester tester) {
  final span = tester.widget<RichText>(_text).text as TextSpan;
  return span.children!
      .whereType<TextSpan>()
      .singleWhere((child) => child.style?.backgroundColor != null);
}

Future<void> _pump(
  WidgetTester tester,
  List<Message> messages,
  String query, {
  Size size = const Size(390, 690),
  double scale = 1,
  Brightness brightness = Brightness.light,
  Locale locale = const Locale('en'),
  VoidCallback? onBack,
  ValueChanged<ChatMessageSearchMatch>? onJump,
  ValueChanged<ChatMessageSearchMatch>? onCopy,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(MaterialApp(
    locale: locale,
    localizationsDelegates: const [
      S.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: S.delegate.supportedLocales,
    theme: ThemeData(brightness: brightness),
    home: Scaffold(
      body: ChatSearchContext(
        messages: messages,
        match: ChatMessageSearch.find(messages, query).single,
        onBack: onBack ?? () {},
        onJump: onJump ?? (_) {},
        onCopy: onCopy ?? (_) {},
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows adjacent messages and acts on the selected occurrence',
      (tester) async {
    final messages = [
      Message(role: 'assistant', content: 'Too early'),
      Message(role: 'user', content: 'Which reinforcement?'),
      Message(
          role: 'assistant',
          content:
              'Carbon / <details type="tool_calls">secret</details>CARBON'),
      Message(role: 'user', content: 'How thick?'),
      Message(role: 'assistant', content: 'Too late'),
    ];
    final copied = <ChatMessageSearchMatch>[];
    final jumps = <ChatMessageSearchMatch>[];
    var back = false;
    await _pump(tester, messages, 'carbon',
        onBack: () => back = true, onCopy: copied.add, onJump: jumps.add);
    expect(find.text('Which reinforcement?'), findsOneWidget);
    expect(find.text('How thick?'), findsOneWidget);
    expect(find.textContaining('Too'), findsNothing);
    final paragraph = tester.widget<RichText>(_text);
    expect(paragraph.selectionRegistrar, isNotNull);
    expect(paragraph.text.toPlainText(), 'Carbon / CARBON');
    expect(_active(tester).text, 'Carbon');
    expect(find.text('1 / 2'), findsOneWidget);
    final oldCopy = tester.widget<IconButton>(_copy).onPressed!;
    await tester.tap(_next);
    await tester.pumpAndSettle();
    expect(_active(tester).text, 'CARBON');
    expect(find.text('2 / 2'), findsOneWidget);
    oldCopy();
    expect(copied, isEmpty);
    await tester.tap(_copy);
    await tester.tap(_jump);
    expect(copied.single.occurrenceIndex, 1);
    expect(copied.single.excerpt, isNot(contains('secret')));
    expect(jumps.single, same(copied.single));
    expect(jumps.single.messageIndex, 2);
    await tester.tap(_previous);
    await tester.pumpAndSettle();
    expect(_active(tester).text, 'Carbon');
    await tester.tap(_key('chat-search-context-back'));
    expect(back, isTrue);
  });

  testWidgets('window and highlight preserve whole emoji and combining marks',
      (tester) async {
    const family = '👨‍👩‍👧‍👦';
    const accent = 'e\u0301';
    final text = '${accent * 330}$family${'🧪' * 330}';
    final messages = [Message(role: 'user', content: text)];
    await _pump(tester, messages, '👧');
    expect(_active(tester).text, family);
    expect(tester.widget<RichText>(_text).text.toPlainText(),
        '…${accent * 300}$family${'🧪' * 300}…');
    expect(_previous, findsNothing);
    expect(_next, findsNothing);
    expect(messages.single.content, text);
  });

  for (final height in [540.0, 176.0]) {
    testWidgets('keeps the active line visible at 320 × $height and 2x',
        (tester) async {
      final text = 'Target\n${'测量弯曲刚度。\n' * 100}TARGET\n${'继续\n' * 100}';
      final messages = [Message(role: 'assistant', content: text)];
      await _pump(tester, messages, 'target',
          size: Size(320, height),
          locale: const Locale('zh'),
          scale: 2,
          brightness: Brightness.dark);
      expect(tester.getSize(_next).height, greaterThanOrEqualTo(48));
      await tester.tap(_next);
      await tester.pumpAndSettle();
      final box = tester.renderObject<RenderParagraph>(_text);
      final start = box.text.toPlainText().indexOf('TARGET');
      final line = box
          .getBoxesForSelection(
            TextSelection(baseOffset: start, extentOffset: start + 6),
          )
          .first
          .toRect();
      expect(_active(tester).text, 'TARGET');
      expect(tester.getRect(_scroll).contains(box.localToGlobal(line.center)),
          isTrue);
      expect(_copy.hitTestable(), findsOneWidget);
      expect(_jump.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('covered routes and modified messages reject retained actions',
      (tester) async {
    final messages = [Message(role: 'user', content: 'A + A')];
    final actions = <ChatMessageSearchMatch>[];
    await _pump(tester, messages, 'A',
        onJump: actions.add, onCopy: actions.add);
    final jump = tester.widget<FilledButton>(_jump).onPressed!;
    final copy = tester.widget<IconButton>(_copy).onPressed!;
    final next = tester.widget<IconButton>(_next).onPressed!;
    showDialog<void>(
      context: tester.element(_text),
      builder: (_) => const AlertDialog(title: Text('Covered')),
    );
    await tester.pumpAndSettle();
    jump();
    copy();
    next();
    Navigator.of(tester.element(find.text('Covered'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('1 / 2'), findsOneWidget);
    messages.single.content = 'Updated';
    copy();
    jump();
    expect(actions, isEmpty);
  });
}
