import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/chat/views/chat_guest_view.dart';
import 'package:swiftcomp/presentation/chat/views/chat_screen.dart';
import 'package:swiftcomp/presentation/tools/model/unit_system.dart';
import 'package:swiftcomp/presentation/tools/page/lamina_stress_strain_page.dart';
import 'package:swiftcomp/presentation/tools/page/laminate_failure_page.dart';
import 'package:swiftcomp/presentation/tools/page/laminate_plate_properties_page.dart';
import 'package:swiftcomp/presentation/tools/page/tool_page.dart';
import 'package:swiftcomp/presentation/tools/widget/unit_system_picker.dart';
import 'package:swiftcomp/util/NumberPrecisionHelper.dart';
import 'package:swiftcomp/util/app_theme.dart';
import 'package:swiftcomp/util/others.dart';

class _NoChatRequests extends Fake implements ChatUseCase {}

class _Model extends ChatViewModel {
  _Model()
      : super(
          chatUseCase: _NoChatRequests(),
          authUseCase: MockAuthUseCase(),
          userUserCase: MockUserUseCase(),
        );

  @override
  Future<void> fetchAuthSessionNew() async {}
  @override
  Future<void> fetchChats() async {}
  @override
  Future<void> fetchTools() async {}
}

Future<S> _mount(
  WidgetTester tester,
  _Model model, {
  Size size = const Size(390, 844),
  double scale = 1,
  Locale locale = const Locale('zh'),
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  addTearDown(tester.view.reset);
  addTearDown(model.dispose);
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<ChatViewModel>.value(value: model),
      ChangeNotifierProvider(create: (_) => UnitSettings()),
      ChangeNotifierProvider(create: (_) => NumberPrecisionHelper()),
    ],
    child: MaterialApp(
      theme: scale == 1 ? AppTheme.light() : AppTheme.dark(),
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
  return S.of(tester.element(find.byType(ChatScreen)));
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPreferencesHelper.init();
  });

  testWidgets('guest shortcuts open the matching forms in the selected units',
      (tester) async {
    final model = _Model();
    final strings = await _mount(tester, model);
    expect(find.text(strings.Chat_sign_in_to_chat), findsOneWidget);
    expect(find.byTooltip(strings.Chat_sign_in), findsOneWidget);
    await _tap(tester, find.byType(UnitSystemButton));
    await _tap(tester, find.text(strings.Calculator_us_name));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    for (final (title, page) in [
      (strings.Lamina_stressstrain, LaminaStressStrainPage),
      (strings.Laminate_plate_properties, LaminatePlatePropertiesPage),
      (strings.Calculator_laminate_failure, LaminateFailurePage),
    ]) {
      await _tap(tester, find.text(title));
      expect(tester.element(find.byType(page)).read<UnitSettings>().system,
          UnitSystem.us);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ChatGuestView), findsOneWidget);
    }
    expect(model.isLoggedIn, isFalse);
    expect(tester.takeException(), isNull);
  });

  for (final (size, scale, locale) in [
    (const Size(320, 640), 2.0, const Locale('en')),
    (const Size(640, 320), 2.0, const Locale('zh', 'HK')),
    (const Size(1200, 800), 1.0, const Locale('zh')),
  ]) {
    testWidgets('guest can reach all calculators at $size and ${scale}x',
        (tester) async {
      final strings = await _mount(tester, _Model(),
          size: size, scale: scale, locale: locale);
      final intro = find.text(strings.Chat_sign_in_to_chat);
      final tools = find.text(strings.Chat_open_calculators);
      if (size.width > 1000) {
        expect(tester.getTopRight(intro).dx,
            lessThan(tester.getTopLeft(tools).dx));
      } else {
        expect(tester.getTopRight(intro).dy,
            lessThan(tester.getTopRight(tools).dy));
      }
      await _tap(tester, find.byTooltip(strings.Chat_composite_calculators));
      expect(find.byType(ToolPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'phone conversation keeps the chat and draft across calculator navigation',
      (tester) async {
    final chat = Chat(id: '1', title: 'Layup');
    final model = _Model()
      ..isLoggedIn = true
      ..selectedChat = chat;
    final strings = await _mount(tester, model,
        size: const Size(320, 800), locale: const Locale('en'));
    const draft = 'Check [0/90]s';
    await tester.enterText(find.byKey(const Key('chat-composer')), draft);
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const Key('chat-composer-more')));
    await _tap(tester, find.text(strings.Chat_composite_calculators));
    expect(find.byType(ToolPage), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(model.selectedChat, same(chat));
    expect(model.composerTextController.text, draft);
    expect(tester.takeException(), isNull);
  });
}
