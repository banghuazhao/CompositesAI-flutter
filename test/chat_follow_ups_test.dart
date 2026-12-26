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
    await tester.tap(find.text(strings.Chat_follow_ups));
    await tester.pumpAndSettle();
    await tester.tap(first);
    expect(selected, [strings.Chat_follow_up_voids]);
    expect(tester.takeException(), isNull);
  });
}
