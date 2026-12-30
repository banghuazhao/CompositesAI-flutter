import 'package:domain/chat/entities/chat_stream_event.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/views/chat_progress_indicator.dart';

final _dots = find.byKey(const Key('chat-response-dots'));
final _activity = find.byType(ChatResponseActivity);

Future<void> _render(
  WidgetTester tester,
  Message? message, {
  double width = 760,
  bool reduceMotion = false,
}) =>
    tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: child!,
      ),
      home: Scaffold(
        body: SizedBox(
          width: width,
          child: message == null
              ? const ChatResponseActivity.waiting()
              : ChatResponseActivity(message: message, isStreaming: true),
        ),
      ),
    ));

List<({Offset center, double radius, Color color})> _wave(WidgetTester tester) {
  final canvas = TestRecordingCanvas();
  final painter = tester.widget<CustomPaint>(_dots).painter!;
  painter.paint(canvas, tester.getSize(_dots));
  return [
    for (final call in canvas.invocations)
      if (call.invocation.memberName == #drawCircle)
        (
          center: call.invocation.positionalArguments[0] as Offset,
          radius: call.invocation.positionalArguments[1] as double,
          color: (call.invocation.positionalArguments[2] as Paint).color,
        ),
  ];
}

void main() {
  testWidgets('the initial wait continues into a real assistant message',
      (tester) async {
    await _render(tester, null);
    expect(tester.widget<ChatResponseActivity>(_activity).message, isNull);
    expect(find.bySemanticsLabel('Thinking…'), findsOneWidget);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 325));
    final frame = _wave(tester);
    final size = tester.getSize(_activity);
    final message = Message(role: 'assistant');
    await _render(tester, message);
    expect(_wave(tester), frame);
    expect(tester.getSize(_activity), size);
    message.content = 'Ready';
    await _render(tester, message);
    await tester.pumpAndSettle();
    expect(_dots, findsNothing);
    expect(find.text('Thinking…'), findsNothing);
  });

  testWidgets('Thinking paints a staggered wave without moving the status row',
      (tester) async {
    final message = Message(role: 'assistant');

    await _render(tester, message);
    await tester.pump();
    expect(find.text('Thinking…'), findsOneWidget);
    expect(find.bySemanticsLabel('Thinking…'), findsOneWidget);
    expect(_dots, findsOneWidget);
    final theme = Theme.of(tester.element(_dots));
    final row = tester.getRect(_activity);
    final first = _wave(tester);
    expect(first, hasLength(3));
    expect(first.first.color.toARGB32(), theme.colorScheme.primary.toARGB32());
    expect(first.first.radius, greaterThan(first.last.radius));
    expect(first.first.center.dy, lessThan(first.last.center.dy));
    expect(first.first.color.a, greaterThan(first.last.color.a));
    await tester.pump(const Duration(milliseconds: 216));
    final second = _wave(tester);
    expect(second[1].radius, greaterThan(second.first.radius));
    expect(second[1].radius, greaterThan(second.last.radius));
    await tester.pump(const Duration(milliseconds: 216));
    final third = _wave(tester);
    expect(third.last.radius, greaterThan(third[1].radius));
    expect(third.last.center.dy, lessThan(third.first.center.dy));
    expect(tester.getRect(_activity), row);
    expect(find.bySemanticsLabel('Thinking…'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('replaces thinking with knowledge search status', (tester) async {
    final message = Message(
      role: 'assistant',
      statusHistory: const [
        ToolStatus(
          action: 'knowledge_search',
          query: 'laminate failure',
          done: false,
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatResponseActivity(
            message: message,
            isStreaming: true,
          ),
        ),
      ),
    );

    expect(find.text('Thinking…'), findsNothing);
    expect(
      find.text('Searching Knowledge for “laminate failure”'),
      findsOneWidget,
    );
    expect(_dots, findsOneWidget);
    expect(_wave(tester), hasLength(3));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('tool changes keep the wave phase and first text retires it',
      (tester) async {
    final message = Message(role: 'assistant');
    await _render(tester, message);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));
    final initial = _wave(tester);
    final row = tester.getRect(_activity);
    message.statusHistory.addAll(const [
      ToolStatus(action: 'web_search', query: 'laminate', done: false),
      ToolStatus(description: 'Confidential', hidden: true),
    ]);
    await _render(tester, message);
    expect(_wave(tester), initial);
    expect(find.text('Thinking…'), findsNothing);
    expect(find.text('Confidential'), findsNothing);
    expect(find.bySemanticsLabel('Searching “laminate”'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    message.statusHistory.add(const ToolStatus(
      action: 'sources_found',
      urls: ['a', 'b'],
      done: true,
    ));
    await _render(tester, message);
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.getRect(_activity), row);
    expect(_dots, findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline_rounded), findsOneWidget);
    expect(find.bySemanticsLabel('Thinking…\nFound 2 relevant sources'),
        findsOneWidget);
    message.content = 'The first token';
    await _render(tester, message);
    await tester.pumpAndSettle();
    expect(_dots, findsNothing);
    expect(find.text('Thinking…'), findsNothing);
    expect(find.textContaining('relevant sources'), findsNothing);
    expect(tester.getSize(_activity).height, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a longer step grows smoothly and keeps its full accessible text',
      (tester) async {
    final message = Message(role: 'assistant');
    await _render(tester, message, width: 260);
    await tester.pump(const Duration(milliseconds: 240));
    final before = tester.getSize(_activity).height;
    const label = 'Comparing laminate stiffness across several load cases';
    message.statusHistory.add(const ToolStatus(
      action: 'custom',
      description: label,
      done: false,
    ));
    await _render(tester, message, width: 260);
    expect(tester.getSize(_activity).height, before);
    expect(find.bySemanticsLabel(label), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 60));
    final during = tester.getSize(_activity).height;
    await tester.pump(const Duration(milliseconds: 140));
    final after = tester.getSize(_activity).height;
    expect(during, greaterThan(before));
    expect(during, lessThan(after));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'partial text only animates for active tools until a terminal event',
      (tester) async {
    final message = Message(role: 'assistant', content: 'Partial');
    await _render(tester, message);
    await tester.pumpAndSettle();
    expect(_dots, findsNothing);
    message.statusHistory
        .add(const ToolStatus(action: 'web_search', done: false));
    await _render(tester, message);
    expect(_dots, findsOneWidget);
    await _render(tester, message, reduceMotion: true);
    await tester.pumpAndSettle();
    expect(_dots, findsNothing);
    expect(find.byIcon(Icons.hourglass_top_rounded), findsOneWidget);
    await _render(tester, message);
    expect(_dots, findsOneWidget);
    message.statusHistory.addAll(const [
      ToolStatus(action: 'response_interrupted', done: true),
      ToolStatus(action: 'web_search', hidden: true, done: false),
    ]);
    await _render(tester, message);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
    expect(find.bySemanticsLabel('Response interrupted'), findsOneWidget);
    expect(_dots, findsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('hides activity once answer content arrives', (tester) async {
    final message = Message(
      role: 'assistant',
      content: 'Answer ready.',
      statusHistory: const [
        ToolStatus(
          action: 'knowledge_search',
          query: 'laminate failure',
          done: true,
        ),
      ],
    )..isDone = true;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatResponseActivity(
            message: message,
            isStreaming: false,
          ),
        ),
      ),
    );

    expect(find.text('Thinking…'), findsNothing);
    expect(find.textContaining('Searching Knowledge'), findsNothing);
  });

  testWidgets('legacy progress card still expands activity history',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ChatProgressIndicator(
            isStreaming: true,
            statuses: [
              ToolStatus(
                action: 'knowledge_search',
                query: 'laminate failure',
                done: true,
              ),
              ToolStatus(
                action: 'sources_found',
                description: 'Found {{count}} relevant sources',
                urls: ['https://example.com/one', 'https://example.com/two'],
                done: false,
              ),
              ToolStatus(
                description: 'Internal event',
                hidden: true,
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Working'), findsOneWidget);
    expect(find.text('Found 2 relevant sources'), findsWidgets);
    expect(find.text('Internal event'), findsNothing);
    expect(find.byIcon(Icons.expand_more_rounded), findsOneWidget);

    await tester.tap(find.byIcon(Icons.expand_more_rounded));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byIcon(Icons.expand_less_rounded), findsOneWidget);
    expect(find.text('Activity'), findsOneWidget);
    expect(
      find.text('Searching Knowledge for “laminate failure”'),
      findsOneWidget,
    );
  });

  for (final (locale, thinking, search, stopped, interrupted) in const [
    (Locale('zh'), '正在思考…', '正在知识库中搜索“纤维 α”', '已停止生成回答', '回复已中断'),
    (Locale('zh', 'HK'), '正在思考…', '正在知識庫中搜尋「纤维 α」', '已停止產生回覆', '回覆已中斷'),
  ]) {
    testWidgets(
        '$locale progress updates without motion or duplicate announcements',
        (tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(320, 640);
      addTearDown(tester.view.reset);
      final message = Message(role: 'assistant');
      Future<void> render() async {
        await tester.pumpWidget(MaterialApp(
          locale: locale,
          supportedLocales: S.delegate.supportedLocales,
          localizationsDelegates: const [
            S.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: TextScaler.linear(2),
            ),
            child: child!,
          ),
          home: Scaffold(
            body: ChatResponseActivity(message: message, isStreaming: true),
          ),
        ));
        await tester.pumpAndSettle();
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(_dots, findsNothing);
        expect(tester.takeException(), isNull);
      }

      await render();
      expect(find.text(thinking), findsOneWidget);
      expect(find.byIcon(Icons.hourglass_top_rounded), findsOneWidget);
      message.statusHistory.addAll(const [
        ToolStatus(action: 'knowledge_search', query: '纤维 α', done: false),
        ToolStatus(description: 'Internal event', hidden: true),
      ]);
      await render();
      expect(find.text(thinking), findsNothing);
      expect(find.text(search), findsOneWidget);
      expect(find.bySemanticsLabel(search), findsOneWidget);
      expect(find.text('Internal event'), findsNothing);

      message.statusHistory
          .add(const ToolStatus(action: 'response_stopped', done: true));
      await render();
      expect(find.text(thinking), findsNothing);
      expect(find.text(stopped), findsOneWidget);
      expect(find.byIcon(Icons.stop_circle_outlined), findsOneWidget);

      message.statusHistory
          .add(const ToolStatus(action: 'response_interrupted', done: true));
      await render();
      expect(find.text(interrupted), findsOneWidget);
      expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
      expect(find.byIcon(Icons.hourglass_top_rounded), findsNothing);
    });
  }

  testWidgets(
      'known templates localize while custom backend wording stays intact',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      locale: Locale('zh'),
      supportedLocales: [Locale('zh')],
      localizationsDelegates: [
        S.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(
        body: ChatProgressIndicator(
          isStreaming: false,
          statuses: [
            ToolStatus(
                action: 'web_search', description: 'Generating search query'),
            ToolStatus(action: 'web_search', query: 'GPa'),
            ToolStatus(
                action: 'knowledge_search',
                description: 'My library {{searchQuery}}',
                query: 'A{{count}}'),
            ToolStatus(
                action: 'sources_found',
                description: 'Found {{count}} relevant sources',
                urls: ['a', 'b']),
            ToolStatus(
                action: 'web_search',
                description: 'Custom {{count}} results',
                urls: ['c']),
          ],
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('处理完成'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.expand_more_rounded));
    await tester.pumpAndSettle();
    expect(find.text('处理记录'), findsOneWidget);
    expect(find.text('正在生成搜索词'), findsOneWidget);
    expect(find.text('正在搜索网页中的“GPa”'), findsOneWidget);
    expect(find.text('My library A{{count}}'), findsOneWidget);
    expect(find.text('找到 2 条相关来源'), findsOneWidget);
    expect(find.text('Custom 1 results'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
