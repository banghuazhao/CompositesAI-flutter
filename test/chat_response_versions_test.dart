import 'dart:async';

import 'package:domain/auth/entities/user.dart';
import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_quota.dart';
import 'package:domain/chat/entities/chat_stream_event.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/chat/views/chat_message_timestamp.dart';
import 'package:swiftcomp/presentation/chat/views/chat_response_versions.dart';

class _UseCase extends Fake implements ChatUseCase {}

class _Model extends ChatViewModel {
  _Model()
      : super(
          chatUseCase: _UseCase(),
          authUseCase: MockAuthUseCase(),
          userUserCase: MockUserUseCase(),
        ) {
    isLoggedIn = true;
    user = User(id: 'one', email: 'one@example.test');
    selectedChat = Chat(id: 'a', title: 'Layup');
    load(2, 0);
  }

  final question = Message(role: 'user', content: 'Compare stiffness');
  late List<Message> variants;
  late Message displayed;
  bool streaming = false;
  bool switching = false;

  void load(int count, int selected) {
    variants = List.generate(
        count,
        (i) => Message(
              role: 'assistant',
              parentId: question.id,
              content:
                  '### Result $i\n**Carbon** `E_1` [details](https://example.test/$i)',
            )..timestamp = DateTime(2026, 1, 20, 14, i).millisecondsSinceEpoch);
    variants.first.statusHistory
        .add(const ToolStatus(action: 'response_stopped'));
    variants.last.statusHistory
        .add(const ToolStatus(action: 'response_interrupted'));
    displayed = variants[selected];
    messages = [question, displayed];
  }

  @override
  List<Message> responseVariants(Message message) => variants;
  @override
  bool get isSendingMessage => streaming;
  @override
  bool get isChangingBranch => switching;
}

Finder _row(Message item) =>
    find.byKey(ValueKey('chat-response-version-${item.id}'));

void main() {
  late _Model model;
  late List<Message?> results;
  late ValueNotifier<bool> owner;
  late GlobalKey<NavigatorState> navigator;

  setUp(() {
    model = _Model();
    results = [];
    owner = ValueNotifier(true);
    navigator = GlobalKey<NavigatorState>();
  });
  tearDown(() {
    owner.dispose();
    model.dispose();
  });

  Future<void> open(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double scale = 1,
    Size size = const Size(390, 844),
    List<Message>? versions,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigator,
      theme: ThemeData(
        brightness: scale == 1 ? Brightness.light : Brightness.dark,
        colorSchemeSeed: Colors.teal,
      ),
      locale: locale,
      supportedLocales: S.delegate.supportedLocales,
      localizationsDelegates: const [
        S.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        body: ValueListenableBuilder(
          valueListenable: owner,
          builder: (_, visible, __) => !visible
              ? const SizedBox.shrink()
              : Builder(
                  builder: (context) => TextButton(
                    onPressed: () async {
                      results.add(await showChatResponseVersions(
                        context,
                        model: model,
                        displayed: model.displayed,
                        versions: versions ?? model.variants,
                      ));
                    },
                    child: const Text('Open'),
                  ),
                ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('table excerpts omit separators and keep the cell order',
      (tester) async {
    model.variants.last.content =
        '| Type | Cost |\n| :--- | ---: |\n| Glass | Low |';
    await open(tester);
    expect(find.text('Type · Cost Glass · Low'), findsOneWidget);
    expect(model.variants.last.content, contains('---:'));
  });

  testWidgets('shows plain excerpts, local times and incomplete answer states',
      (tester) async {
    await open(tester);
    expect(find.text('Response versions'), findsOneWidget);
    expect(find.text('Result 0 Carbon E_1 details'), findsOneWidget);
    expect(find.textContaining('https:'), findsNothing);
    expect(find.text('1 of 2'), findsOneWidget);
    expect(find.text('2 of 2'), findsOneWidget);
    expect(find.byType(ChatMessageTimestamp), findsNWidgets(2));
    expect(find.text('Response stopped'), findsOneWidget);
    expect(find.text('Response interrupted'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    expect(tester.getTopLeft(_row(model.displayed)).dy,
        lessThan(tester.getTopLeft(_row(model.variants.last)).dy));
    await tester.tap(_row(model.variants.last));
    await tester.pumpAndSettle();
    expect(results.single, same(model.variants.last));
    expect(model.messages.last, same(model.displayed));
  });

  testWidgets('starts at the selected version in a long ordered history',
      (tester) async {
    model.load(60, 43);
    await open(tester);
    expect(_row(model.displayed).hitTestable(), findsOneWidget);
    expect(_row(model.variants.first), findsNothing);
    expect(tester.getTopLeft(_row(model.variants[44])).dy,
        greaterThan(tester.getTopLeft(_row(model.displayed)).dy));
    await tester.tap(_row(model.displayed));
    await tester.pumpAndSettle();
    expect(results, [null]);
  });

  testWidgets('partial replies show their quota state and remain selectable',
      (tester) async {
    model.variants.last.quotaError =
        ChatQuotaException(kind: ChatQuotaKind.tokens);
    await open(tester);
    expect(find.text('Daily token limit reached'), findsOneWidget);
    expect(find.text('Response interrupted'), findsNothing);
    await tester.tap(_row(model.variants.last));
    await tester.pumpAndSettle();
    expect(results.single, same(model.variants.last));
  });

  for (final locale in S.delegate.supportedLocales) {
    testWidgets(
        'dark 320px sheet at 2x exposes the current last reply in $locale',
        (tester) async {
      model.load(18, 17);
      model.displayed.content = 'Long 碳纖維模量 🌍 ' * 100;
      await open(tester, locale: locale, scale: 2, size: const Size(320, 640));
      final element = tester.element(_row(model.displayed));
      final s = S.of(element);
      expect(find.text(s.Chat_response_versions), findsOneWidget);
      expect(find.text(s.Chat_response_variant(18, 18)).hitTestable(),
          findsOneWidget);
      expect(find.text(s.Chat_response_interrupted), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(
          find.byTooltip(MaterialLocalizations.of(element).closeButtonTooltip));
      await tester.pumpAndSettle();
      expect(results, [null]);
    });
  }

  for (final change in [
    'account',
    'chat',
    'logout',
    'streaming',
    'branch',
    'displayed',
    'alternative',
    'edit',
    'reorder',
    'owner',
    'dispose',
  ]) {
    testWidgets('rejects retained actions and closes after $change',
        (tester) async {
      await open(tester);
      final stale = tester.widget<InkWell>(_row(model.variants.last)).onTap!;
      switch (change) {
        case 'account':
          final original = model.user;
          model.user = User(id: 'two', email: 'two@example.test');
          model.notifyListeners();
          model.user = original;
        case 'chat':
          final original = model.selectedChat;
          model.selectedChat = Chat(id: 'b', title: 'B');
          model.selectedChat = original;
        case 'logout':
          model.isLoggedIn = false;
        case 'streaming':
          model.streaming = true;
        case 'branch':
          model.switching = true;
        case 'displayed':
          model.messages = [
            model.question,
            Message.fromJson(model.displayed.toJson())
          ];
        case 'alternative':
          model.variants[1] = Message.fromJson(model.variants[1].toJson());
        case 'edit':
          model.variants.last.content = 'Updated';
        case 'reorder':
          model.variants = model.variants.reversed.toList();
        case 'owner':
          owner.value = false;
          await tester.pump();
        case 'dispose':
          model.dispose();
      }
      model.notifyListeners();
      stale();
      await tester.pumpAndSettle();
      expect(find.text('Response versions'), findsNothing);
      expect(results, [null]);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('invalidating a covered sheet does not pop the covering route',
      (tester) async {
    await open(tester);
    final stale = tester.widget<InkWell>(_row(model.variants.last)).onTap!;
    unawaited(navigator.currentState!.push(MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: Text('Cover')),
    )));
    await tester.pumpAndSettle();
    stale();
    model.isLoggedIn = false;
    model.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('Cover'), findsOneWidget);
    expect(results, [null]);
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
    expect(find.text('Response versions'), findsNothing);
  });

  testWidgets('an obsolete snapshot cannot open a version chooser',
      (tester) async {
    await open(tester, versions: model.variants.reversed.toList());
    expect(results, [null]);
    expect(find.text('Response versions'), findsNothing);
  });
}
