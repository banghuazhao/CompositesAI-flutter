import 'package:domain/auth/entities/user.dart';
import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/chat/views/chat_screen.dart';
import 'package:swiftcomp/util/app_interactions.dart';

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
    show(_chatA);
  }

  final sent = <String>[];
  bool loading = false;
  bool uploading = false;
  @override
  bool get isUploadingFile => uploading;
  @override
  bool get isLoadingMessages => loading;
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

  void show(Chat? chat) {
    selectedChat = chat;
    messages = chat == null
        ? []
        : [Message(role: 'assistant', content: 'Carbon laminate response')];
    notifyListeners();
  }
}

final _chatA = Chat(id: 'a', title: 'Laminate A');
final _chatB = Chat(id: 'b', title: 'Laminate B');
Finder get _composer => find.byKey(const Key('chat-composer'));
Finder get _expanded => find.byKey(const Key('chat-expanded-composer'));
Finder get _search => find.byKey(const Key('chat-search-field'));
Finder get _expand => find.byKey(const Key('chat-expand-composer'));

Future<void> _pump(WidgetTester tester, _Model model,
    {Locale locale = const Locale('en'),
    double scale = 1,
    double width = 390}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 820);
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
      home: const ChatScreen(),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _find(WidgetTester tester,
    {LogicalKeyboardKey modifier = LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey? extra,
    bool settle = true}) async {
  await tester.sendKeyDownEvent(modifier);
  if (extra != null) await tester.sendKeyDownEvent(extra);
  try {
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
  } finally {
    if (extra != null) await tester.sendKeyUpEvent(extra);
    await tester.sendKeyUpEvent(modifier);
  }
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 350));
  }
}

Future<void> _openComposerMore(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('chat-composer-more')).last);
  await tester.pumpAndSettle();
}

void main() {
  late _Model model;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    model = _Model();
  });
  tearDown(() => model.dispose());

  Finder byKey(String key) => find.byKey(ValueKey(key));
  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(byKey(key));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'turn picker and quoted replies navigate distant messages in both directions',
      (tester) async {
    const source = 'Only the outermost ply was damaged.';
    model.messages = [
      Message(role: 'user', content: 'Where is the damage?'),
      Message(role: 'assistant', content: source),
      for (var i = 0; i < 60; i++) ...[
        Message(role: 'user', content: 'Question $i'),
        Message(role: 'assistant', content: 'Explanation $i. ' * (i % 10 + 1)),
      ],
      Message(role: 'user', content: '> $source\n\nHow can I check this?'),
      Message(role: 'assistant', content: 'Try an inspection.'),
    ];
    model.composerTextController.text = 'Draft';
    await _pump(tester, model);
    await tapKey(tester, 'chat-show-turns');
    final last = byKey('chat-turn-122');
    expect(
        find.descendant(of: last, matching: find.text('How can I check this?')),
        findsOneWidget);
    expect(find.descendant(of: last, matching: find.textContaining(source)),
        findsNothing);
    await tapKey(tester, 'chat-turn-122');
    expect(find.text('62 / 62'), findsOneWidget);
    expect(byKey('chat-turn-highlight-122'), findsOneWidget);
    await tapKey(tester, 'chat-turn-previous');
    expect(find.text('61 / 62'), findsOneWidget);
    expect(byKey('chat-turn-highlight-120'), findsOneWidget);
    await tapKey(tester, 'chat-turn-next');
    await tapKey(tester, 'chat-view-quote-source');
    expect(byKey('chat-turn-highlight-1'), findsOneWidget);
    expect(byKey('chat-turn-highlight-122'), findsNothing);
    expect(tester.getTopLeft(byKey('chat-turn-highlight-1')).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.byType(AppBar)).dy));
    await tapKey(tester, 'chat-back-to-reply');
    expect(byKey('chat-turn-highlight-122'), findsOneWidget);
    expect(byKey('chat-view-quote-source').hitTestable(), findsOneWidget);
    await tapKey(tester, 'chat-turn-exit');
    expect(byKey('chat-turn-highlight-122'), findsNothing);
    expect(byKey('chat-view-quote-source').hitTestable(), findsOneWidget);
    expect(model.composerTextController.text, 'Draft');
    expect(model.sent, isEmpty);
  });

  testWidgets(
      'view original expands a folded answer and changing chats retires return',
      (tester) async {
    const fragment = 'The original source is here.';
    final answer =
        Message(role: 'assistant', content: '$fragment\n${'Data\n' * 18}');
    model.messages = [
      Message(role: 'user', content: 'First?'),
      answer,
      Message(role: 'user', content: '> $fragment\n\nNext?'),
    ];
    await _pump(tester, model);
    model.scrollController.jumpTo(0);
    await tester.pumpAndSettle();
    final toggle = byKey('chat-answer-toggle-${answer.id}');
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await tapKey(tester, 'chat-view-quote-source');
    expect(byKey('chat-turn-highlight-1'), findsOneWidget);
    expect(find.textContaining('Data', findRichText: true), findsWidgets);
    model.show(_chatB);
    await tester.pumpAndSettle();
    expect(byKey('chat-back-to-reply'), findsNothing);
    expect(byKey('chat-turn-highlight-1'), findsNothing);
    expect(byKey('chat-show-turns'), findsNothing);
  });

  testWidgets(
      'each quoted source must resolve unambiguously on the live branch',
      (tester) async {
    model.messages = [
      Message(role: 'assistant', content: 'Duplicate'),
      Message(role: 'assistant', content: 'Unique source'),
      Message(role: 'assistant', content: 'Duplicate'),
      Message(
          role: 'user',
          content: '> Duplicate\n\n> Unique source\n\nWhat next?'),
    ];
    await _pump(tester, model);
    final source = byKey('chat-view-quote-source');
    expect(source, findsOneWidget);
    final jump = tester.widget<TextButton>(source).onPressed!;
    model.messages[1].content = 'Changed';
    jump();
    await tester.pumpAndSettle();
    expect(byKey('chat-back-to-reply'), findsNothing);
    model.notifyListeners();
    await tester.pumpAndSettle();
    expect(source, findsNothing);
  });

  testWidgets(
      'switching conversations closes the picker and prevents stale jumps',
      (tester) async {
    model.messages = [
      for (var i = 0; i < 3; i++) Message(role: 'user', content: 'Private $i')
    ];
    await _pump(tester, model);
    await tapKey(tester, 'chat-show-turns');
    final choose = tester.widget<ListTile>(byKey('chat-turn-1')).onTap!;
    model.show(_chatB);
    choose();
    await tester.pumpAndSettle();
    expect(byKey('chat-turns-list'), findsNothing);
    expect(byKey('chat-turn-position'), findsNothing);
    expect(find.textContaining('Private'), findsNothing);
  });

  for (final locale in [
    const Locale('en'),
    const Locale('zh'),
    const Locale('zh', 'HK')
  ]) {
    testWidgets(
        'turn navigation and earlier follow-ups at 320px / 2x in $locale',
        (tester) async {
      final answer = Message(role: 'assistant', content: 'The fatigue limit.');
      model.messages = [
        Message(role: 'user', content: 'Fatigue?'),
        answer,
        Message(role: 'user', content: '> The fatigue limit.\n\nWhy?'),
      ];
      await _pump(tester, model, locale: locale, width: 320, scale: 2);
      await tapKey(tester, 'chat-show-turns');
      await tapKey(tester, 'chat-turn-2');
      await tapKey(tester, 'chat-view-quote-source');
      await tapKey(tester, 'chat-back-to-reply');
      await tapKey(tester, 'chat-turn-previous');
      final follow = byKey('chat-follow-up-answer-${answer.id}');
      await tester.ensureVisible(follow);
      await tester.pumpAndSettle();
      await tester.tap(follow);
      await tester.pumpAndSettle();
      final custom = byKey('chat-custom-follow-up');
      await tester.ensureVisible(custom);
      await tester.pumpAndSettle();
      await tester.tap(custom);
      await tester.pumpAndSettle();
      expect(model.composerTextController.text, '> The fatigue limit.\n\n');
      expect(model.sent, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'submitting a search goes to the first hit and allows reading either side',
      (tester) async {
    model.messages = List.generate(
        24,
        (index) => Message(
              role: 'user',
              content:
                  '${index == 12 || index == 18 ? "Match" : "Message"} $index',
            ));
    await _pump(tester, model);
    await _find(tester);
    await tester.enterText(_search, 'absent');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(_search, findsOneWidget);
    await tester.enterText(_search, 'match');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(_search, findsNothing);
    expect(find.byKey(const Key('chat-search-highlight-12')), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);
    final scroll = model.scrollController;
    expect(scroll.position.minScrollExtent, lessThan(0));
    expect(scroll.position.maxScrollExtent, greaterThan(0));
    scroll.jumpTo(-230);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Message 11')).dy,
        lessThan(tester.getTopLeft(find.text('Match 12')).dy));
    expect(tester.getTopLeft(find.text('Message 11')).dy,
        greaterThan(tester.getBottomLeft(find.byType(AppBar)).dy));
    await tester.tap(find.byKey(const Key('chat-jump-to-latest')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chat-search-position')), findsNothing);
    expect(scroll.position.extentAfter, closeTo(0, 1));
    expect(find.text('Message 23'), findsOneWidget);
    expect(model.sent, isEmpty);
  });

  testWidgets(
      'search jumps both ways across variable height messages and preserves the draft',
      (tester) async {
    model.messages = List.generate(
        78,
        (i) => Message(
              role: i.isEven ? 'user' : 'assistant',
              content: '${[
                0,
                37,
                76
              ].contains(i) ? "Needle" : "Entry"} $i ${"variable length " * (i % 5)}',
            ));
    await _pump(tester, model);
    const draft = TextEditingValue(
        text: 'Keep my question',
        selection: TextSelection(baseOffset: 1, extentOffset: 4));
    model.composerTextController.value = draft;
    await _find(tester);
    await tester.enterText(_search, 'needle');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat-search-jump-0')));
    await tester.pumpAndSettle();

    void expectVisible(int index, String position) {
      final highlight = find.byKey(Key('chat-search-highlight-$index'));
      expect(find.text(position), findsOneWidget);
      expect(highlight, findsOneWidget);
      final y = tester.getTopLeft(highlight).dy;
      expect(y,
          greaterThanOrEqualTo(tester.getBottomLeft(find.byType(AppBar)).dy));
      expect(y, lessThan(tester.getTopLeft(_composer).dy));
    }

    expectVisible(0, '1 / 3');
    for (final (action, index, position) in [
      ('next', 37, '2 / 3'),
      ('next', 76, '3 / 3'),
      ('next', 0, '1 / 3'),
      ('previous', 76, '3 / 3'),
      ('previous', 37, '2 / 3'),
    ]) {
      await tester.tap(find.byKey(Key('chat-search-$action')));
      await tester.pumpAndSettle();
      expectVisible(index, position);
    }
    final offset = model.scrollController.offset;
    await tester.tap(find.byKey(const Key('chat-search-exit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chat-search-position')), findsNothing);
    expect(find.byKey(const Key('chat-search-highlight-37')), findsNothing);
    expect(model.scrollController.offset, closeTo(offset, 1));
    expect(model.composerTextController.value, draft);
    expect(model.sent, isEmpty);
  });

  testWidgets(
      'a match expands a collapsed answer and restores the filtered results',
      (tester) async {
    final longAnswer =
        Message(role: 'assistant', content: 'Carbon fiber. ' * 110);
    model.messages = [Message(role: 'user', content: 'Carbon?'), longAnswer];
    await _pump(tester, model);
    await tester.tap(find.byKey(Key('chat-answer-toggle-${longAnswer.id}')));
    await tester.pumpAndSettle();
    final preview = find.byKey(Key('chat-answer-preview-${longAnswer.id}'));
    expect(preview, findsOneWidget);

    await tester.tap(find.byKey(const Key('chat-find-in-chat')));
    await tester.pumpAndSettle();
    await tester.enterText(_search, 'Carbon');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat-search-filter-answers')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat-search-jump-1')));
    await tester.pumpAndSettle();
    expect(preview, findsNothing);
    expect(find.text('1 / 1'), findsOneWidget);
    expect(
        tester
            .widget<IconButton>(find.byKey(const Key('chat-search-next')))
            .onPressed,
        isNull);
    await tester.tap(find.byKey(const Key('chat-search-return')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(_search).controller!.text, 'Carbon');
    expect(find.byKey(const Key('chat-search-jump-0')), findsNothing);
    expect(find.byKey(const Key('chat-search-jump-1')), findsOneWidget);
    await tester.tap(find.byKey(const Key('chat-search-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chat-search-highlight-1')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chat-search-position')), findsNothing);
  });

  testWidgets(
      'large text search navigation retires on chat switch and rejects stale taps',
      (tester) async {
    model.messages = [
      Message(role: 'user', content: '碳纤维'),
      Message(role: 'assistant', content: '碳纤维复合材料')
    ];
    await _pump(tester, model, scale: 2, locale: const Locale('zh'));
    tester.view.physicalSize = const Size(320, 840);
    await tester.pumpAndSettle();
    await _find(tester);
    await tester.enterText(_search, '碳纤维');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat-search-jump-0')));
    await tester.pumpAndSettle();
    final next =
        tester.widget<IconButton>(find.byKey(const Key('chat-search-next')));
    expect(next.tooltip, '下一条匹配消息');
    model.show(_chatB);
    next.onPressed!();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chat-search-position')), findsNothing);
    expect(find.byKey(const Key('chat-search-highlight-0')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final modifier in [
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.metaLeft,
  ]) {
    testWidgets('$modifier opens focused chat search and keeps draft selection',
        (tester) async {
      await _pump(tester, model);
      await tester.enterText(_composer, '  Draft\n👩🏽‍🔬 carbon  ');
      const selection = TextSelection(baseOffset: 3, extentOffset: 6);
      model.composerTextController.selection = selection;
      await _find(tester, modifier: modifier);
      expect(_search, findsOneWidget);
      expect(
          tester.widget<TextField>(_search).focusNode?.hasFocus ??
              tester
                  .widget<EditableText>(find.descendant(
                      of: _search, matching: find.byType(EditableText)))
                  .focusNode
                  .hasFocus,
          isTrue);
      expect(model.composerTextController.text, '  Draft\n👩🏽‍🔬 carbon  ');
      expect(model.composerTextController.selection, selection);
      await _find(tester, modifier: modifier);
      expect(_search, findsOneWidget);
      await tester.tap(find.byKey(const Key('chat-search-close')));
      await tester.pumpAndSettle();
      expect(_search, findsNothing);
      await _find(tester, modifier: modifier);
      expect(_search, findsOneWidget);
      expect(model.sent, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
      'context keeps the selected occurrence and reveals it deep inside Markdown',
      (tester) async {
    final text = '## Stiffness\n\n**Needle** one.\n\n'
        '${'An intermediate paragraph about the outer plies.\n\n' * 40}'
        'Check **NEEDLE** two.\n\n${'After the result.\n\n' * 20}';
    model.messages = [
      Message(role: 'user', content: 'How do I compare these layups?'),
      Message(role: 'assistant', content: text),
      Message(role: 'user', content: 'How would you verify that?'),
    ];
    const draft = TextEditingValue(
        text: 'Private draft',
        selection: TextSelection(baseOffset: 3, extentOffset: 5));
    model.composerTextController.value = draft;
    await _pump(tester, model);
    model.scrollController.jumpTo(540);
    await tester.pumpAndSettle();
    final answer = byKey(model.messages[1].id);
    final before = tester.getTopLeft(answer).dy;
    await _find(tester);
    await tester.enterText(_search, 'needle');
    await tester.pumpAndSettle();
    await tapKey(tester, 'chat-search-context-1');
    await tapKey(tester, 'chat-search-next-hit');
    expect(find.text('2 / 2'), findsOneWidget);
    await tapKey(tester, 'chat-search-context-jump');
    final marker = byKey('chat-search-mark-1');
    expect(marker, findsOneWidget);
    expect(tester.getTopLeft(marker).dy,
        greaterThan(tester.getBottomLeft(find.byType(AppBar)).dy));
    expect(tester.getBottomRight(marker).dy,
        lessThan(tester.getTopLeft(_composer).dy));
    expect(model.scrollController.offset, greaterThan(1200));
    final scroll = model.scrollController;
    scroll.jumpTo(300);
    await tester.pumpAndSettle();
    expect(scroll.offset, closeTo(300, 1));
    await tapKey(tester, 'chat-search-return');
    await tapKey(tester, 'chat-search-context-1');
    expect(find.text('2 / 2'), findsOneWidget);
    await tapKey(tester, 'chat-search-context-back');
    await tapKey(tester, 'chat-search-close');
    await tapKey(tester, 'chat-search-restore');
    expect(tester.getTopLeft(answer).dy, closeTo(before, 1));
    expect(marker, findsNothing);
    expect(model.messages[1].content, text);
    expect(model.composerTextController.value, draft);
    expect(model.sent, isEmpty);
  });

  testWidgets(
      'search orders by newest, jumps to either edge and restores the active card',
      (tester) async {
    model.messages =
        List.generate(65, (i) => Message(role: 'user', content: 'Glass $i'));
    await _pump(tester, model);
    await _find(tester);
    await tester.enterText(_search, 'glass');
    await tester.pumpAndSettle();
    final stale = tester.widget<InkWell>(byKey('chat-search-jump-0')).onTap!;
    await tapKey(tester, 'chat-search-sort');
    stale();
    await tester.pumpAndSettle();
    expect(byKey('chat-search-jump-0'), findsNothing);
    await tapKey(tester, 'chat-search-jump-64');
    expect(byKey('chat-search-mark-64'), findsOneWidget);
    expect(find.text('1 / 65'), findsOneWidget);
    await tapKey(tester, 'chat-search-edges');
    await tester.tap(find.text('Last result'));
    await tester.pumpAndSettle();
    expect(byKey('chat-search-highlight-0'), findsOneWidget);
    expect(find.text('65 / 65'), findsOneWidget);
    await tapKey(tester, 'chat-search-return');
    expect(find.text('Newest first'), findsOneWidget);
    expect(find.text('Current result'), findsOneWidget);
    expect(byKey('chat-search-jump-0').hitTestable(), findsOneWidget);
    await tapKey(tester, 'chat-search-close');
    await tester.sendKeyEvent(LogicalKeyboardKey.f3);
    await tester.pumpAndSettle();
    expect(byKey('chat-search-highlight-64'), findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(byKey('chat-search-highlight-0'), findsOneWidget);
    await tapKey(tester, 'chat-search-edges');
    await tester.tap(find.text('First result'));
    await tester.pumpAndSettle();
    expect(byKey('chat-search-highlight-64'), findsOneWidget);
    expect(model.sent, isEmpty);
  });

  testWidgets('a deep result keeps the list position across a context visit',
      (tester) async {
    model.messages =
        List.generate(50, (i) => Message(role: 'user', content: 'Glass $i'));
    await _pump(tester, model);
    await _find(tester);
    await tester.enterText(_search, 'glass');
    await tester.pumpAndSettle();
    final context = byKey('chat-search-context-40');
    await tester.scrollUntilVisible(context, 600,
        scrollable: find
            .descendant(
                of: byKey('chat-search-results'),
                matching: find.byType(Scrollable))
            .first);
    await tester.pumpAndSettle();
    expect(_search.hitTestable(), findsOneWidget);
    final y = tester.getTopLeft(context).dy;
    await tester.tap(context);
    await tester.pumpAndSettle();
    expect(find.text('Glass 39'), findsOneWidget);
    expect(find.text('Glass 41'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(context).dy, closeTo(y, 1));
    expect(_search, findsOneWidget);
    await tester.enterText(_search, 'Glass 12');
    await tester.pumpAndSettle();
    expect(byKey('chat-search-jump-12').hitTestable(), findsOneWidget);
  });

  testWidgets('find works when the chat has keyboard focus outside composer',
      (tester) async {
    await _pump(tester, model);
    expect(tester.widget<TextField>(_composer).focusNode!.hasFocus, isFalse);
    await _find(tester);
    expect(_search, findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final extra in [
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.altLeft,
    LogicalKeyboardKey.metaLeft,
  ]) {
    testWidgets('find ignores additional modifier $extra', (tester) async {
      await _pump(tester, model);
      await tester.tap(_composer);
      await _find(tester, extra: extra);
      expect(_search, findsNothing);
      expect(model.sent, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('find leaves active IME composition alone', (tester) async {
    await _pump(tester, model);
    await tester.tap(_composer);
    const value = TextEditingValue(
      text: '复合材料',
      selection: TextSelection.collapsed(offset: 4),
      composing: TextRange(start: 0, end: 4),
    );
    tester.testTextInput.updateEditingValue(value);
    await tester.pump();
    await _find(tester);
    expect(_search, findsNothing);
    expect(model.composerTextController.value, value);
    expect(model.sent, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('search retires after a synchronous switch away and back',
      (tester) async {
    await _pump(tester, model);
    await _find(tester);
    expect(_search, findsOneWidget);
    model.selectedChat = _chatB;
    model.selectedChat = _chatA;
    model.notifyListeners();
    await tester.pumpAndSettle();
    expect(_search, findsNothing);
    expect(model.sent, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final unavailable in ['new', 'loading', 'empty', 'logout', 'covered']) {
    testWidgets('find ignores $unavailable chat context', (tester) async {
      await _pump(tester, model);
      final context = tester.element(_composer);
      switch (unavailable) {
        case 'new':
          model.show(null);
        case 'loading':
          model.loading = true;
          model.notifyListeners();
        case 'empty':
          model.messages = [];
          model.notifyListeners();
        case 'logout':
          model.isLoggedIn = false;
          model.notifyListeners();
        case 'covered':
          Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: TextField(autofocus: true)),
          ));
      }
      if (unavailable == 'loading') {
        await tester.pump();
      } else {
        await tester.pumpAndSettle();
      }
      await _find(tester, settle: unavailable != 'loading');
      expect(_search, findsNothing);
      expect(model.sent, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('expanded editor preserves exact draft and selected range',
      (tester) async {
    await _pump(tester, model);
    await tester.enterText(_composer, '  Carbon\n👩🏽‍🔬 question  ');
    const selection = TextSelection(baseOffset: 8, extentOffset: 3);
    model.composerTextController.selection = selection;
    final controller = model.composerTextController;
    await _openComposerMore(tester);
    await tester.tap(_expand);
    await tester.pumpAndSettle();
    expect(_expanded, findsOneWidget);
    expect(tester.widget<TextField>(_expanded).controller, same(controller));
    expect(controller.text, '  Carbon\n👩🏽‍🔬 question  ');
    expect(controller.selection, selection);
    final inline = tester.widget<TextField>(_composer);
    expect(inline.readOnly, isTrue);
    expect(inline.canRequestFocus, isFalse);
    await tester.enterText(_expanded, '  Edited\nquestion\n  ');
    const editedSelection = TextSelection.collapsed(offset: 5);
    controller.selection = editedSelection;
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(model.sent, isEmpty);
    await tester.tap(find.byKey(const Key('chat-expanded-composer-done')));
    await tester.pumpAndSettle();
    expect(_expanded, findsNothing);
    expect(controller.text, '  Edited\nquestion\n  ');
    expect(controller.selection, editedSelection);
    expect(tester.widget<TextField>(_composer).readOnly, isFalse);
    expect(tester.widget<TextField>(_composer).focusNode!.hasFocus, isTrue);
    expect(model.sent, isEmpty);
    // The shared controller is still live and regular sending remains intact.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(model.sent, ['Edited\nquestion']);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('switching chats retires editor without focusing the new draft',
      (tester) async {
    await _pump(tester, model);
    await tester.enterText(_composer, 'Private A');
    await _openComposerMore(tester);
    await tester.tap(_expand);
    await tester.pumpAndSettle();
    await tester.enterText(_expanded, 'Expanded A draft');
    model.show(_chatB);
    model.composerTextController.text = 'Private B';
    await tester.pumpAndSettle();
    expect(_expanded, findsNothing);
    expect(model.composerTextController.text, 'Private B');
    expect(tester.widget<TextField>(_composer).focusNode!.hasFocus, isFalse);
    model.show(_chatA);
    await tester.pumpAndSettle();
    expect(model.composerTextController.text, 'Expanded A draft');
    expect(model.sent, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'pending uploads keep Send disabled and a stale tap cannot send another draft',
      (tester) async {
    await _pump(tester, model);
    await tester.enterText(_composer, 'Draft A');
    await tester.pumpAndSettle();
    Pressable send() => tester.widget<Pressable>(find.descendant(
        of: find.byTooltip('Send message'), matching: find.byType(Pressable)));
    final original = send().onTap!;
    model.uploading = true;
    model.notifyListeners();
    // The indeterminate upload spinner keeps scheduling frames.
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(send().onTap, isNull);
    expect(find.byTooltip('Start voice input'), findsNothing);
    original();
    expect(model.sent, isEmpty);
    model.uploading = false;
    model.show(_chatB);
    model.composerTextController.text = 'Draft B';
    await tester.pumpAndSettle();
    original();
    expect(model.sent, isEmpty);
    expect(model.composerTextController.text, 'Draft B');
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();
    expect(model.sent, ['Draft B']);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('old inline Send cannot submit while the editor is closing',
      (tester) async {
    await _pump(tester, model);
    await tester.enterText(_composer, 'Keep this question as a draft');
    await tester.pump();
    final staleSend = tester
        .widget<Pressable>(find.descendant(
            of: find.byTooltip('Send message'),
            matching: find.byType(Pressable)))
        .onTap!;
    await _openComposerMore(tester);
    await tester.tap(_expand);
    await tester.pumpAndSettle();
    await tester.enterText(_expanded, 'Expanded draft to keep');
    staleSend();
    await tester.tap(find.byKey(const Key('chat-expanded-composer-done')));
    // The owner route is current again while the editor is still unmounting.
    staleSend();
    await tester.pumpAndSettle();
    expect(model.sent, isEmpty);
    expect(model.composerTextController.text, 'Expanded draft to keep');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('disposing the model while editing closes the shared editor',
      (tester) async {
    await _pump(tester, model);
    await tester.enterText(_composer, 'Draft before disposal');
    await _openComposerMore(tester);
    await tester.tap(_expand);
    await tester.pumpAndSettle();
    model.dispose();
    await tester.pumpAndSettle();
    expect(_expanded, findsNothing);
    expect(_composer, findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  for (final locale in [
    const Locale('en'),
    const Locale('zh'),
    const Locale('zh', 'HK')
  ]) {
    testWidgets('expanded controls are accessible at 2x text in $locale',
        (tester) async {
      await _pump(tester, model, locale: locale, scale: 2);
      await _openComposerMore(tester);
      final strings = S.of(tester.element(_expand));
      expect(find.text(strings.Chat_expand_composer), findsOneWidget);
      expect(tester.getSize(_expand).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(_expand).height, greaterThanOrEqualTo(48));
      await tester.tap(_expand);
      await tester.pumpAndSettle();
      expect(find.text(strings.Chat_expanded_composer), findsOneWidget);
      expect(find.text(strings.Chat_composer_done), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
