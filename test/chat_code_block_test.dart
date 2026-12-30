import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/views/chat_code_block.dart';

final _code =
    '\tfinal α = "\$price\\n 碳纖維 🧪 ${'value ' * 14}";  \n  print(α);\n';
final _left = find.byKey(const Key('chat-code-left-edge'));
final _right = find.byKey(const Key('chat-code-right-edge'));
final _wrap = find.byKey(const Key('chat-code-wrap'));

Future<void> _mount(
  WidgetTester tester, {
  required String code,
  bool answer = false,
  bool streaming = false,
  Locale locale = const Locale('en'),
  double scale = 1,
  double width = 320,
}) async {
  await tester.pumpWidget(MaterialApp(
    locale: locale,
    supportedLocales: S.delegate.supportedLocales,
    localizationsDelegates: const [
      S.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    builder: (context, child) => MediaQuery(
      data:
          MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: Scaffold(
      body: SingleChildScrollView(
        child: SizedBox(
          width: width,
          child: SelectionArea(
            child: ChatCodeBlock(
              language: 'dart',
              code: code,
              isStreaming: streaming,
              useAnswerSelection: answer,
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

ScrollPosition _position(WidgetTester tester) {
  final view = tester.widget<SingleChildScrollView>(
    find.byWidgetPredicate((widget) =>
        widget is SingleChildScrollView &&
        widget.scrollDirection == Axis.horizontal),
  );
  return view.controller!.position;
}

void main() {
  testWidgets('overflow hints follow the hidden ends and disappear on resize',
      (tester) async {
    const sample = 'final modulus = (fiber * vf + matrix * (1 - vf));';
    await _mount(tester, code: sample, width: 220);
    final bar = tester.widget<Scrollbar>(find.byType(Scrollbar));
    expect(bar.thumbVisibility, isTrue);
    expect(bar.interactive, isTrue);
    final position = _position(tester);
    expect(position.maxScrollExtent, greaterThan(0));
    expect(_left, findsNothing);
    expect(_right, findsOneWidget);
    position.jumpTo(position.maxScrollExtent / 2);
    await tester.pumpAndSettle();
    expect(_left, findsOneWidget);
    expect(_right, findsOneWidget);
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(_left, findsOneWidget);
    expect(_right, findsNothing);
    await _mount(tester, code: sample, width: 780);
    expect(_position(tester).maxScrollExtent, 0);
    expect(_left, findsNothing);
    expect(_right, findsNothing);
  });

  testWidgets('wrap preserves raw selectable code and clipboard bytes',
      (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    final copied = <String>[];
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(() =>
        messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await _mount(tester, code: _code);
    final source = find.byType(SelectableText);
    final state = tester.state(source);
    final originalHeight = tester.getSize(source).height;
    _position(tester).jumpTo(120);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Wrap lines'));
    await tester.pumpAndSettle();
    expect(tester.state(source), same(state));
    expect(tester.widget<SelectableText>(source).data, _code);
    expect(tester.getSize(source).height, greaterThan(originalHeight));
    expect(_position(tester).maxScrollExtent, 0);
    expect(_position(tester).pixels, 0);
    expect(_right, findsNothing);
    expect(_left, findsNothing);
    await tester.tap(find.byTooltip('Copy code'));
    await tester.pumpAndSettle();
    expect(copied, [_code]);
    await tester.tap(find.byTooltip('Turn off line wrapping'));
    await tester.pumpAndSettle();
    expect(_position(tester).maxScrollExtent, greaterThan(0));
    expect(tester.getSize(source).height, originalHeight);
    expect(tester.widget<SelectableText>(source).data, _code);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('answer selection and wrap survive streamed source updates',
      (tester) async {
    await _mount(tester, code: 'final', answer: true, streaming: true);
    await tester.tap(_wrap);
    await tester.pumpAndSettle();
    await _mount(tester, code: _code, answer: true);
    expect(find.byType(SelectableText), findsNothing);
    expect(find.text(_code), findsOneWidget);
    expect(find.byTooltip('Turn off line wrapping'), findsOneWidget);
    expect(_position(tester).maxScrollExtent, 0);
    expect(tester.takeException(), isNull);
  });

  for (final locale in S.delegate.supportedLocales) {
    testWidgets('narrow 2x controls in $locale stay readable and tappable',
        (tester) async {
      await _mount(tester,
          code: _code, locale: locale, streaming: true, width: 180, scale: 2);
      final strings = S.of(tester.element(_wrap));
      expect(find.text(strings.Chat_code_streaming('dart')), findsOneWidget);
      expect(tester.getSize(_wrap).shortestSide, greaterThanOrEqualTo(48));
      expect(
          find.byTooltip(strings.Chat_copy_code).hitTestable(), findsOneWidget);
      await tester.tap(find.byTooltip(strings.Chat_wrap_code));
      await tester.pumpAndSettle();
      expect(find.byTooltip(strings.Chat_unwrap_code), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
