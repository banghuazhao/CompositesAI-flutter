import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/views/ai_markdown_message.dart';
import 'package:swiftcomp/presentation/chat/views/chat_markdown_math.dart';
import 'package:swiftcomp/presentation/chat/views/chat_swipe_reply.dart';

const _tex = r'\frac{F_1}{A}';
const _wide = r'W+W+W+W+W+W+W+W+W+W+W+W';
final _math = find.byType(Math);
final _horizontal = find.byWidgetPredicate((widget) =>
    widget is Scrollable &&
    axisDirectionToAxis(widget.axisDirection) == Axis.horizontal);

Future<void> _mount(
  WidgetTester tester, {
  String tex = _tex,
  bool inline = false,
  bool embedded = false,
  double scale = 1,
  Brightness brightness = Brightness.light,
  Locale locale = const Locale('en'),
  VoidCallback? onSwipe,
  ValueChanged<String>? onQuote,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 640);
  addTearDown(tester.view.reset);
  final markdown = inline ? 'Load \\($tex\\).' : '\\[$tex\\]';
  await tester.pumpWidget(MaterialApp(
    theme: ThemeData(brightness: brightness),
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
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          ChatSwipeReply(
            canStart: () => true,
            onReply: onSwipe,
            child: embedded
                ? SelectionArea(
                    child: GptMarkdown(
                      markdown,
                      latexBuilder: buildChatMarkdownMath,
                      style: const TextStyle(fontSize: 16),
                    ),
                  )
                : AiMarkdownMessage(markdown: markdown, onQuoteReply: onQuote),
          ),
        ],
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('inline fractions keep the true math baseline', (tester) async {
    const style = TextStyle(fontSize: 16);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Math.tex(_tex, textStyle: style, mathStyle: MathStyle.text),
              buildChatMarkdownMath(context, _tex, style, true,
                  standalone: true),
            ],
          ),
        ),
      ),
    ));
    expect(_math, findsNWidgets(2));
    expect(tester.getRect(_math.last).top,
        closeTo(tester.getRect(_math.first).top, .1));
    expect(find.byTooltip('Copy formula'), findsNothing);
  });

  for (final (inline, embedded) in [
    (true, false),
    (false, false),
    (false, true)
  ]) {
    testWidgets(
        'scales once in 320px at 2x (inline $inline, embedded $embedded)',
        (tester) async {
      await _mount(tester, inline: inline, embedded: embedded);
      final width = tester.getRect(_math).width;
      expect(width, greaterThan(0));
      await _mount(tester,
          inline: inline,
          embedded: embedded,
          scale: 2,
          brightness: Brightness.dark);
      final formula = tester.getRect(_math);
      expect(formula.width / width, closeTo(2, .1));
      final style = tester.widget<Math>(_math).textStyle!;
      expect(
          style.color, Theme.of(tester.element(_math)).colorScheme.onSurface);
      final action = find.byTooltip('Copy formula');
      if (inline) {
        expect(action, findsNothing);
      } else {
        expect(formula.center.dx, closeTo(160, 1));
        expect(tester.getRect(action).height, greaterThanOrEqualTo(48));
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final inline in [true, false]) {
    testWidgets('wide math scrolls without swipe-to-quote (inline $inline)',
        (tester) async {
      var replies = 0;
      await _mount(tester,
          tex: _wide, inline: inline, scale: 2, onSwipe: () => replies++);
      final position = tester.state<ScrollableState>(_horizontal).position;
      expect(position.maxScrollExtent, greaterThan(140));
      if (!inline) {
        // Long equations may occupy all of the line except the copy target.
        expect(position.viewportDimension, closeTo(320 - 40 - 48, 1));
      }
      position.jumpTo(140);
      await tester.pump();
      await tester.drag(_horizontal, const Offset(94, 0));
      await tester.pumpAndSettle();
      expect(position.pixels, lessThan(140));
      expect(replies, 0);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('malformed TeX falls back to the source, preserving selection',
      (tester) async {
    const bad = r'\frac{A';
    await _mount(tester, tex: bad, scale: 2);
    expect(find.text(bad), findsOneWidget);
    expect(find.textContaining('ParseException'), findsNothing);
    expect(find.byTooltip('Copy formula'), findsOneWidget);
    final quotes = <String>[];
    await _mount(tester, onQuote: quotes.add);
    await tester.longPressAt(tester.getCenter(_math));
    await tester.pumpAndSettle();
    final toolbar = tester.widget<AdaptiveTextSelectionToolbar>(
        find.byType(AdaptiveTextSelectionToolbar));
    toolbar.buttonItems!
        .singleWhere((item) => item.label == 'Quote and reply')
        .onPressed!();
    await tester.pumpAndSettle();
    expect(quotes, [_tex]);
  });

  testWidgets('copy reports failure, retries exact TeX and clears feedback',
      (tester) async {
    final copied = <String>[];
    var fail = true;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        if (fail) throw PlatformException(code: 'clipboard-denied');
        copied.add(call.arguments['text'] as String);
      }
      return null;
    });
    await _mount(tester, scale: 2, locale: const Locale('zh'));
    await tester.tap(find.byTooltip('复制公式'));
    await tester.pumpAndSettle();
    expect(find.text('公式复制失败。'), findsOneWidget);
    fail = false;
    await tester.tap(find.byTooltip('复制公式'));
    await tester.pumpAndSettle();
    expect(copied, [_tex]);
    expect(find.text('公式复制失败。'), findsNothing);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.byTooltip('复制公式'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a late clipboard result cannot mark a replacement as copied',
      (tester) async {
    final pending = Completer<void>();
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') await pending.future;
      return null;
    });
    await _mount(tester);
    await tester.tap(find.byTooltip('Copy formula'));
    await tester.pump();
    await _mount(tester, tex: 'a+b');
    pending.complete();
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_rounded), findsNothing);
    expect(find.byTooltip('Copy formula'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
