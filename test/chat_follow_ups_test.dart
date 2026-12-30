import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/model/chat_follow_ups.dart';
import 'package:swiftcomp/presentation/chat/views/chat_follow_up_questions.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late S strings;
  setUp(() async => strings = await S.load(const Locale('en')));

  test('ranks the shared topic ahead of an aside and uses available sources',
      () {
    const answer = 'Stiffness is one concern. Fatigue life varies with load.';
    expect(
        ChatFollowUps.suggest(
          strings: strings,
          question: 'How do I estimate fatigue life?',
          answer: answer,
          hasSources: true,
        ),
        [strings.Chat_follow_up_fatigue, strings.Chat_follow_up_sources]);
    expect(ChatFollowUps.suggest(strings: strings, answer: answer),
        [strings.Chat_follow_up_stiffness, strings.Chat_follow_up_fatigue]);
  });

  test('drops recent follow-ups without carrying over their topics', () {
    final suggestions = ChatFollowUps.suggest(
      strings: strings,
      question: strings.Chat_follow_up_delamination.toUpperCase(),
      previousQuestions: [
        'What is a cure cycle?',
        '> An earlier answer.\n\n${strings.Chat_follow_up_sources}',
      ],
      answer: 'When we assume a perfect bond, delamination is excluded.',
      hasSources: true,
    );
    expect(suggestions,
        [strings.Chat_follow_up_assumptions, strings.Chat_follow_up_example]);
  });

  test(
      'reads questions beyond long leading quotes for ranking and deduplication',
      () {
    final prefix = '> ${'Delamination ' * 900}\n>\n> More.\n\n> Second.\n\n';
    final suggestions = ChatFollowUps.suggest(
      strings: strings,
      question: '${prefix}How can I predict fatigue life?',
      previousQuestions: [
        '$prefix${strings.Chat_follow_up_sources.toUpperCase()}',
      ],
      answer: 'Stiffness matters. Fatigue depends on loading.',
      hasSources: true,
    );
    expect(suggestions,
        [strings.Chat_follow_up_fatigue, strings.Chat_follow_up_stiffness]);
  });

  test('the full local pool keeps the default ranking and drops prior prompts',
      () {
    const answer = 'Fatigue and delamination can both affect stiffness.';
    final pool = ChatFollowUps.suggest(
      strings: strings,
      answer: answer,
      previousQuestions: [
        strings.Chat_follow_up_verify.replaceAll('?', '!'),
        strings.Chat_follow_up_example.toUpperCase(),
      ],
      limit: null,
    );
    expect(
        pool.take(2), ChatFollowUps.suggest(strings: strings, answer: answer));
    expect(pool.length, greaterThan(2));
    expect(pool.toSet(), hasLength(pool.length));
    expect(pool, isNot(contains(strings.Chat_follow_up_verify)));
    expect(pool, isNot(contains(strings.Chat_follow_up_example)));
  });

  test('uses emphasized terms but ignores numbers, code, quotes and links', () {
    final suggestions = ChatFollowUps.suggest(
      strings: strings,
      answer: '> Delamination\n```\nfatigue\n```\n'
          '**Results**\n**12** samples show **fiber bridging**.\n'
          'https://example.test/porosity',
    );
    expect(suggestions.first, strings.Chat_follow_up_topic('fiber bridging'));
    expect(suggestions.toSet(), hasLength(2));
  });

  test('reuses a subject found in both turns without a predefined topic', () {
    final suggestions = ChatFollowUps.suggest(
      strings: strings,
      question: 'What is tow steering?',
      answer: 'Tow steering guides individual bundles along curved paths.',
    );
    expect(suggestions.first, strings.Chat_follow_up_topic('tow steering'));
  });

  test('offers a question about the inspection introduced in the answer', () {
    final suggestions = ChatFollowUps.suggest(
      strings: strings,
      question: 'What is delamination?',
      answer: 'Delamination separates layers. An ultrasonic scan can map it.',
    );
    expect(suggestions, [
      strings.Chat_follow_up_delamination,
      strings.Chat_follow_up_inspection,
    ]);
  });

  test('skips empty replies, acknowledgements and tool output', () {
    for (final text in [
      '  ',
      'You’re welcome!',
      '不客氣。',
      '<details type="tool_calls">Curing</details>',
    ]) {
      expect(ChatFollowUps.suggest(strings: strings, answer: text), isEmpty);
    }
  });

  test('uses the active language for English and Chinese comparisons',
      () async {
    for (final (locale, question, answer, phrase) in [
      (const Locale('en'), 'Compare CFRP and GFRP', 'CFRP is lighter.', 'cost'),
      (const Locale('zh'), '比较碳纤维和玻璃纤维', '碳纤维较轻。', '选材'),
      (const Locale('zh', 'HK'), '比較碳纖維和玻璃纖維', '碳纖維較輕。', '選材'),
    ]) {
      final local = await S.load(locale);
      final suggestions = ChatFollowUps.suggest(
        strings: local,
        question: question,
        answer: answer,
      );
      expect(suggestions.first, contains(phrase));
      expect(suggestions.last, local.Chat_follow_up_compare);
    }
  });

  testWidgets('large type keeps questions accessible in a narrow view',
      (tester) async {
    final selected = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
          body: MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: SizedBox(
            width: 280,
            child: SingleChildScrollView(
              child: ChatFollowUpQuestions(
                messageId: 'answer',
                question: 'Why do voids form?',
                previousQuestions: const [],
                answer: 'Voids can form during curing.',
                hasSources: false,
                onSelected: selected.add,
              ),
            )),
      )),
    ));
    final first = find.text(strings.Chat_follow_up_voids);
    expect(first, findsNothing);
    expect(find.byTooltip(strings.Chat_other_follow_ups), findsNothing);
    await tester.tap(find.text(strings.Chat_follow_ups));
    await tester.pumpAndSettle();
    expect(find.byTooltip(strings.Chat_other_follow_ups), findsOneWidget);
    await tester.tap(first);
    expect(selected, [strings.Chat_follow_up_voids]);
    expect(tester.takeException(), isNull);
  });

  final first = find.byKey(const Key('chat-follow-up-a-0'));
  final second = find.byKey(const Key('chat-follow-up-a-1'));
  final other = find.byKey(const Key('chat-follow-up-other-a'));

  Future<void> mount(
    WidgetTester tester,
    List<String> selected, {
    bool inSheet = false,
    double scale = 1,
    String answer = 'Fatigue depends on load.',
    List<String> previous = const [],
  }) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: SizedBox(
            width: 320,
            child: SingleChildScrollView(
              child: ChatFollowUpQuestions(
                messageId: 'a',
                question: '',
                previousQuestions: previous,
                answer: answer,
                hasSources: false,
                inSheet: inSheet,
                onSelected: selected.add,
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  String label(WidgetTester tester, Finder row) => tester
      .widget<Text>(find.descendant(of: row, matching: find.byType(Text)))
      .data!;

  testWidgets('changing suggestions keeps the header, height and current draft',
      (tester) async {
    final selected = <String>[];
    await mount(tester, selected);
    expect(label(tester, first), strings.Chat_follow_up_fatigue);
    expect(label(tester, second), strings.Chat_follow_up_example);
    final stale = tester.widget<TextButton>(first).onPressed!;
    final button = tester.getRect(other);
    final height = tester.getSize(find.byType(ChatFollowUpQuestions)).height;
    await tester.tap(other);
    await tester.pumpAndSettle();
    stale();
    expect(selected, isEmpty);
    expect(label(tester, first), strings.Chat_follow_up_limits);
    expect(label(tester, second), strings.Chat_follow_up_verify);
    expect(tester.getRect(other), button);
    expect(tester.getSize(find.byType(ChatFollowUpQuestions)).height, height);
    await mount(tester, selected);
    expect(label(tester, first), strings.Chat_follow_up_limits);
    await tester.tap(find.text(strings.Chat_follow_ups));
    await tester.pumpAndSettle();
    expect(other, findsNothing);
    await tester.tap(find.text(strings.Chat_follow_ups));
    await tester.pumpAndSettle();
    expect(label(tester, first), strings.Chat_follow_up_limits);
    await tester.tap(first);
    expect(selected, [strings.Chat_follow_up_limits]);
    await mount(tester, selected, answer: 'Voids form during curing.');
    expect(label(tester, first), strings.Chat_follow_up_voids);
  });

  testWidgets(
      'sheet shows a flat pair at 2x and cycles only after each candidate',
      (tester) async {
    final selected = <String>[];
    await mount(tester, selected,
        answer: 'Check the results.', inSheet: true, scale: 2);
    expect(find.byType(ExpansionTile), findsNothing);
    expect(find.text(strings.Chat_follow_ups), findsOneWidget);
    expect(tester.getSize(other).shortestSide, greaterThanOrEqualTo(48));
    expect(label(tester, first), strings.Chat_follow_up_example);
    expect(label(tester, second), strings.Chat_follow_up_limits);
    await tester.tap(find.byTooltip(strings.Chat_other_follow_ups));
    await tester.pumpAndSettle();
    expect(label(tester, first), strings.Chat_follow_up_verify);
    expect(label(tester, second), strings.Chat_follow_up_example);
    await tester.tap(first);
    expect(selected, [strings.Chat_follow_up_verify]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no shuffle or empty section when earlier turns exhaust options',
      (tester) async {
    final selected = <String>[];
    final asked = [
      strings.Chat_follow_up_limits,
      strings.Chat_follow_up_verify
    ];
    await mount(tester, selected, previous: asked);
    expect(other, findsNothing);
    expect(first, findsOneWidget);
    expect(second, findsOneWidget);
    await mount(tester, selected, previous: [
      ...asked,
      strings.Chat_follow_up_example,
      strings.Chat_follow_up_fatigue
    ]);
    expect(find.text(strings.Chat_follow_ups), findsNothing);
    expect(first, findsNothing);
    expect(second, findsNothing);
    expect(other, findsNothing);
  });
}
