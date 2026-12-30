import 'package:domain/auth/entities/user.dart';
import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/chat/views/chat_history_confirmation.dart';
import 'package:swiftcomp/util/app_theme.dart';

class _History extends Fake implements ChatUseCase {}

class _Model extends ChatViewModel {
  _Model()
      : super(
          chatUseCase: _History(),
          authUseCase: MockAuthUseCase(),
          userUserCase: MockUserUseCase(),
        );

  bool streaming = false;
  @override
  bool get isSendingMessage => streaming;
}

Finder _button(String name) => find.byKey(Key('chat-history-$name'));

Future<void> _tap(WidgetTester tester, String name) async {
  final target = _button(name);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Model model;
  late Chat chat;
  late List<ChatHistoryAction?> confirmed;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    confirmed = [];
    chat = Chat(id: 'a', title: 'Wing sizing');
    model = _Model()
      ..isLoggedIn = true
      ..user = User(id: 'owner', email: 'owner@example.test')
      ..chats = [chat, Chat(id: 'b', title: 'Rib spacing')]
      ..selectedChat = chat;
    await model.chatCollections.setFavorites([chat.id], true);
  });
  tearDown(() => model.dispose());

  Future<S> open(WidgetTester tester,
      {ChatHistoryAction action = ChatHistoryAction.delete,
      List<Chat>? targets,
      bool single = false,
      Locale? compact,
      bool landscape = false}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = compact == null
        ? const Size(390, 900)
        : landscape
            ? const Size(640, 320)
            : const Size(320, 640);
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
          onPressed: () async {
            final result = await confirmChatHistoryChange(
                context, model, targets ?? model.chats, action,
                single: single);
            confirmed.add(result);
          },
          child: const Text('Open'),
        ),
      )),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    return S.of(tester.element(find.byType(BottomSheet)));
  }

  testWidgets(
      'deletion shows unique targets and consequences without exposing drafts',
      (tester) async {
    model.composerTextController.text = 'PRIVATE calculation';
    model.streaming = true;
    final s = await open(tester, targets: [chat, ...model.chats]);
    expect(find.text(s.Chat_history_delete_help(2)), findsOneWidget);
    expect(find.text(chat.title), findsOneWidget);
    expect(find.text(s.Chat_history_interrupt), findsOneWidget);
    expect(find.text(s.Chat_history_delete_drafts(1)), findsOneWidget);
    expect(find.text(s.Chat_history_delete_favorites(1)), findsOneWidget);
    expect(find.textContaining('PRIVATE'), findsNothing);
    await _tap(tester, 'archive-instead');
    expect(confirmed, [ChatHistoryAction.archive]);
  });

  testWidgets(
      'single archived deletion names the chat and only offers deletion or cancel',
      (tester) async {
    model.showingArchivedChats = true;
    final s = await open(tester, targets: [chat], single: true);
    expect(find.text(s.Chat_delete_chat_title), findsOneWidget);
    expect(find.text(s.Chat_delete_chat_message(chat.title)), findsOneWidget);
    expect(_button('archive-instead'), findsNothing);
    await _tap(tester, 'cancel');
    expect(confirmed, [null]);
  });

  testWidgets('long lists expand lazily and keep a fixed confirm button',
      (tester) async {
    final rows = List.generate(300, (i) => Chat(id: '$i', title: 'Study $i'));
    await open(tester, targets: rows, action: ChatHistoryAction.restore);
    expect(find.text('Study 2'), findsOneWidget);
    expect(find.text('Study 3'), findsNothing);
    await _tap(tester, 'review-all');
    expect(find.text('Study 3'), findsOneWidget);
    expect(find.text('Study 299'), findsNothing);
    await _tap(tester, 'confirm');
    expect(confirmed, [ChatHistoryAction.restore]);
  });

  testWidgets('a changed search invalidates an earlier confirmation',
      (tester) async {
    await open(tester);
    await model.searchChatHistory('Wing');
    await tester.pumpAndSettle();
    await _tap(tester, 'confirm');
    expect(confirmed, [null]);
  });

  testWidgets(
      'a stale action cannot confirm another account or pop a newer route',
      (tester) async {
    await open(tester);
    final old = tester.widget<FilledButton>(_button('confirm')).onPressed!;
    await model.clearChatStateOnLogout();
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    old();
    await tester.pumpAndSettle();
    expect(confirmed, [null]);
    expect(find.text('Open'), findsOneWidget);
  });

  for (final locale in S.delegate.supportedLocales) {
    testWidgets('long deletion titles and warnings fit 320px at 2x in $locale',
        (tester) async {
      chat.title = 'Composite material characterization ' * 5;
      model.composerTextController.text = 'Hidden';
      model.streaming = true;
      await open(tester, compact: locale);
      await _tap(tester, 'confirm');
      expect(confirmed, [ChatHistoryAction.delete]);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('actions scroll into view in a short landscape window',
      (tester) async {
    await open(tester,
        compact: const Locale('en'),
        landscape: true,
        action: ChatHistoryAction.archive);
    await _tap(tester, 'confirm');
    expect(confirmed, [ChatHistoryAction.archive]);
    expect(tester.takeException(), isNull);
  });
}
