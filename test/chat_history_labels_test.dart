import 'package:domain/auth/entities/user.dart';
import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_folder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/controllers/chat_collections.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/chat/views/chat_history_labels.dart';
import 'package:swiftcomp/util/app_theme.dart';

class _History extends Fake implements ChatUseCase {}

Finder _action(String name) => find.byKey(ValueKey('chat-label-$name'));

Future<void> _tap(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(target, 160,
        scrollable: find
            .descendant(
                of: find.byType(BottomSheet), matching: find.byType(Scrollable))
            .first);
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String name) async {
  await tester.enterText(_action('name'), name);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ChatViewModel model;
  late ChatCollections store;
  late Chat first;
  late Chat second;
  late Chat third;
  late List<ChatCategory> changes;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    changes = [];
    first = Chat(id: 'a', title: 'Carbon');
    second = Chat(id: 'b', title: 'Glass');
    third = Chat(id: 'c', title: 'Resin', folderId: 'another');
    model = ChatViewModel(
      chatUseCase: _History(),
      authUseCase: MockAuthUseCase(),
      userUserCase: MockUserUseCase(),
    )
      ..user = User(id: 'owner', email: 'owner@example.test')
      ..isLoggedIn = true
      ..chats = [first, second, third]
      ..pinnedChats = [first]
      ..chatFolders = [
        ChatFolder(id: 'lab', name: 'Lab', chats: [second])
      ];
    store = model.chatCollections;
    await store.setFavorites(['a'], true);
  });
  tearDown(() => model.dispose());

  Future<S> open(WidgetTester tester,
      {List<Chat> targets = const [],
      ChatCategory active = ChatCategory.all,
      Locale? compact}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize =
        compact == null ? const Size(390, 900) : const Size(320, 640);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: compact == null ? AppTheme.light() : AppTheme.dark(),
      locale: compact ?? const Locale('en'),
      localizationsDelegates: const [
        S.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: S.delegate.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(compact == null ? 1 : 2)),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showChatLabels(context, model,
                targets: targets, active: active, onFilter: changes.add),
            child: const Text('Open'),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Open'));
    return S.of(tester.element(find.byType(BottomSheet)));
  }

  testWidgets(
      'new labels attach to every target and preserve mixed memberships',
      (tester) async {
    await store.setLabel(['a', 'c'], 'Lab', true);
    await store.setLabel(['b'], 'Study', true);
    await open(tester, targets: [first, second, second]);
    bool? checked(String name) =>
        tester.widget<CheckboxListTile>(_action('assign-$name')).value;
    expect(checked('Lab'), isNull);
    expect(checked('Study'), isNull);
    await _tap(tester, _action('assign-Lab'));
    expect(checked('Lab'), isTrue);
    await _tap(tester, _action('create'));
    await _enter(tester, '  New label  ');
    await _tap(tester, _action('save'));
    expect(checked('New label'), isTrue);
    await _tap(tester, _action('assign-Lab'));
    expect(checked('Lab'), isFalse);
    await _tap(tester, find.byKey(const Key('chat-labels-done')));
    expect(find.byType(BottomSheet), findsNothing);
    expect(store.labelsFor('a'), ['New label']);
    expect(store.labelsFor('b'), ['New label', 'Study']);
    expect(store.labelsFor('c'), ['Lab']);
    expect(changes, isEmpty);
  });

  testWidgets('blank and case-insensitive duplicate names cannot submit',
      (tester) async {
    await store.setLabel(['a'], 'Wing', true);
    final s = await open(tester);
    await _tap(tester, _action('create'));
    await _enter(tester, '  ');
    expect(tester.widget<FilledButton>(_action('save')).onPressed, isNull);
    await _enter(tester, ' wing ');
    expect(find.text(s.Chat_history_label_duplicate), findsOneWidget);
    expect(tester.widget<FilledButton>(_action('save')).onPressed, isNull);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(_action('name'), findsOneWidget);
    await _enter(tester, 'Other');
    await _tap(tester, _action('save'));
    expect(store.labels, ['Other', 'Wing']);
    expect(store.labelsFor('a'), ['Wing']);
    await _tap(tester, _action('options-Other'));
    await _tap(tester, find.text(s.Chat_rename));
    await _enter(tester, 'WING');
    expect(find.text(s.Chat_history_label_duplicate), findsOneWidget);
    await _tap(tester, find.text(s.Chat_cancel));
    expect(store.labels, ['Other', 'Wing']);
  });

  testWidgets('renaming and deleting follow the active filter and retain chats',
      (tester) async {
    model.selectedChat = first;
    model.composerTextController.text = 'Private follow-up';
    await store.setLabel(['a', 'b'], 'Wing', true);
    await store.setLabel(['b'], 'Other', true);
    final s = await open(tester, active: const ChatCategory.label('Wing'));
    await _tap(tester, _action('options-Wing'));
    await _tap(tester, find.text(s.Chat_rename));
    await _enter(tester, '  Skin  ');
    await _tap(tester, _action('save'));
    expect(store.labelsFor('a'), ['Skin']);
    expect(changes.single.name, 'Skin');
    expect(tester.widget<ListTile>(_action('filter-Skin')).selected, isTrue);
    await _tap(tester, _action('options-Skin'));
    await _tap(tester, find.text(s.Chat_delete));
    expect(find.text(s.Chat_history_label_delete_help), findsOneWidget);
    await _tap(tester, find.text(s.Chat_cancel));
    expect(store.labelsFor('a'), ['Skin']);
    await _tap(tester, _action('options-Skin'));
    await _tap(tester, find.text(s.Chat_delete));
    await _tap(tester, _action('save'));
    expect(changes.last, ChatCategory.all);
    expect(store.labelsFor('a'), isEmpty);
    expect(store.labelsFor('b'), ['Other']);
    expect(store.isFavorite('a'), isTrue);
    expect(model.chats, [first, second, third]);
    expect(model.chatFolders.single.chats, [second]);
    expect(model.pinnedChats, [first]);
    expect(model.selectedChat, same(first));
    expect(model.composerTextController.text, 'Private follow-up');
  });

  testWidgets(
      'category counts deduplicate pinned rows and infer folder membership',
      (tester) async {
    await store.setLabel(['a', 'b'], 'Research', true);
    final s = await open(tester);
    Finder count(String title, int expected) => find.descendant(
        of: find.widgetWithText(ListTile, title),
        matching: find.text('$expected'));
    expect(count(s.Chat_history_all_labels, 3), findsOneWidget);
    expect(count(s.Chat_history_unlabeled, 1), findsOneWidget);
    expect(count(s.Chat_history_unfiled, 1), findsOneWidget);
    expect(count('Research', 2), findsOneWidget);
    await _tap(tester, find.text(s.Chat_history_unfiled));
    expect(changes.single, ChatCategory.unfiled);
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('label search handles reordered terms and literal punctuation',
      (tester) async {
    for (var i = 0; i < 8; i++) {
      await store.setLabel([], 'Label $i', true);
    }
    await store.setLabel(['b'], 'Wing [A] panel', true);
    final s = await open(tester);
    await tester.enterText(_action('search'), 'absent');
    await tester.pumpAndSettle();
    await _tap(tester, _action('create'));
    expect(
        tester.widget<TextField>(_action('name')).controller!.text, 'absent');
    await _tap(tester, find.text(s.Chat_cancel));
    await _tap(tester, find.byTooltip(s.Chat_clear_search));
    expect(_action('filter-Label 0'), findsOneWidget);
    await tester.enterText(_action('search'), '[a] WING');
    await tester.pumpAndSettle();
    expect(_action('filter-Label 0'), findsNothing);
    await _tap(tester, _action('filter-Wing [A] panel'));
    expect(changes.single.name, 'Wing [A] panel');
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('logout closes the editor and rejects stale submit callbacks',
      (tester) async {
    await open(tester, targets: [first]);
    await _tap(tester, _action('create'));
    await _enter(tester, 'Private label');
    final submit = tester.widget<TextField>(_action('name')).onSubmitted!;
    await model.clearChatStateOnLogout();
    model
      ..user = User(id: 'second', email: 'second@example.test')
      ..isLoggedIn = true;
    await model.chatCollections.setFavorites(['a'], true);
    submit('Private label');
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(store.labels, isEmpty);
    expect(store.labelsFor('a'), isEmpty);
    expect(changes, isEmpty);
  });

  testWidgets('a label named all does not select the built-in all category',
      (tester) async {
    await store.setLabel(['a'], 'all', true);
    await open(tester);
    expect(_action('scope-all'), findsOneWidget);
    await _tap(tester, _action('filter-all'));
    expect(changes.single.name, 'all');
    expect(changes.single.includes(first, model.historyIndex, store), isTrue);
    expect(changes.single.includes(second, model.historyIndex, store), isFalse);
  });

  for (final locale in S.delegate.supportedLocales) {
    testWidgets('320px at double scale can assign a long label in $locale',
        (tester) async {
      const name = 'Composites specification and stress analysis';
      await open(tester, targets: [first], compact: locale);
      await _tap(tester, _action('create'));
      await _enter(tester, name);
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pumpAndSettle();
      await _tap(tester, _action('save'));
      expect(store.labelsFor('a'), [name]);
      tester.view.viewInsets = const FakeViewPadding();
      await tester.pumpAndSettle();
      await _tap(tester, _action('assign-$name'));
      expect(store.labelsFor('a'), isEmpty);
      expect(store.labels, [name]);
      expect(tester.takeException(), isNull);
    });
  }
}
