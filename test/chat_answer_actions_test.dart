import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/views/chat_answer_actions.dart';

Finder _menu([String id = 'a']) => find.byKey(ValueKey('chat-ask-ai-$id'));
Finder _choice(String name) => find.byKey(ValueKey('chat-ask-ai-$name-a'));

Future<void> _mount(
  WidgetTester tester,
  List<String> sent, {
  bool Function()? current,
  ValueNotifier<String>? messageId,
  GlobalKey<NavigatorState>? navigatorKey,
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
  double scale = 1,
}) async {
  Widget actions(String id) => ChatAnswerActions(
        messageId: id,
        isCurrent: current ?? () => true,
        onAction: sent.add,
      );
  await tester.pumpWidget(MaterialApp(
    navigatorKey: navigatorKey,
    theme: ThemeData(colorSchemeSeed: Colors.teal, brightness: brightness),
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
      body: Center(
        child: messageId == null
            ? actions('a')
            : ValueListenableBuilder<String>(
                valueListenable: messageId,
                builder: (_, id, __) => actions(id),
              ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _openLanguages(WidgetTester tester) async {
  await _tap(tester, _menu());
  await _tap(tester, _choice('translate'));
}

void main() {
  testWidgets('one menu selection sends exactly one localized instruction',
      (tester) async {
    final sent = <String>[];
    await _mount(tester, sent);
    final strings = S.of(tester.element(_menu()));
    expect(find.text('Ask AI'), findsOneWidget);
    expect(find.byTooltip(strings.Chat_ask_ai_hint), findsOneWidget);
    final actions = {
      'simplify': strings.Chat_ask_ai_prompt_simplify,
      'elaborate': strings.Chat_ask_ai_prompt_elaborate,
      'summarize': strings.Chat_ask_ai_prompt_summarize,
      'examples': strings.Chat_ask_ai_prompt_examples,
    };
    for (final action in actions.keys) {
      await _tap(tester, _menu());
      await _tap(tester, _choice(action));
      expect(_choice(action), findsNothing);
    }
    expect(sent, actions.values.toList());
  });

  testWidgets(
      'translation sends the selected language, custom input or nothing',
      (tester) async {
    final sent = <String>[];
    await _mount(tester, sent);
    final strings = S.of(tester.element(_menu()));
    await _openLanguages(tester);
    expect(sent, isEmpty);
    await _tap(tester, find.text('简体中文'));
    expect(sent, [strings.Chat_ask_ai_prompt_translate('简体中文')]);
    await _openLanguages(tester);
    await _tap(tester, _choice('other'));
    final field = find.byType(TextField);
    await tester.enterText(field, '   ');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull);
    await _tap(tester, find.text('Cancel'));
    expect(sent, hasLength(1));
    await _openLanguages(tester);
    await _tap(tester, _choice('other'));
    await tester.enterText(field, '  Português  ');
    await tester.pump();
    await _tap(tester, find.text('Send'));
    expect(sent, [
      strings.Chat_ask_ai_prompt_translate('简体中文'),
      strings.Chat_ask_ai_prompt_translate('Português'),
    ]);
    expect(field, findsNothing);
  });

  testWidgets('retained callbacks cannot send from a closed or invalid menu',
      (tester) async {
    var current = true;
    final sent = <String>[];
    await _mount(tester, sent, current: () => current);
    await _tap(tester, _menu());
    final old = tester.widget<MenuItemButton>(_choice('examples')).onPressed!;
    await tester.tapAt(const Offset(1, 1));
    await tester.pumpAndSettle();
    await _tap(tester, _menu());
    old();
    expect(sent, isEmpty);
    current = false;
    await _tap(tester, _choice('simplify'));
    expect(sent, isEmpty);
    expect(_choice('simplify'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    old();
    expect(sent, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a covered menu cannot send when the chat returns',
      (tester) async {
    final sent = <String>[];
    final navigator = GlobalKey<NavigatorState>();
    await _mount(tester, sent, navigatorKey: navigator);
    await _tap(tester, _menu());
    final old = tester.widget<MenuItemButton>(_choice('elaborate')).onPressed!;
    navigator.currentState!.push(MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: Text('Cover')),
    ));
    await tester.pumpAndSettle();
    old();
    expect(find.text('Cover'), findsOneWidget);
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(_choice('elaborate'), findsNothing);
    old();
    expect(sent, isEmpty);
  });

  testWidgets(
      'changing answers closes the menu and removes only its own dialog',
      (tester) async {
    final sent = <String>[];
    final navigator = GlobalKey<NavigatorState>();
    final id = ValueNotifier('a');
    addTearDown(id.dispose);
    await _mount(tester, sent, messageId: id, navigatorKey: navigator);
    await _tap(tester, _menu());
    final old = tester.widget<MenuItemButton>(_choice('summarize')).onPressed!;
    id.value = 'b';
    await tester.pumpAndSettle();
    expect(find.text('Summarize'), findsNothing);
    old();
    expect(sent, isEmpty);
    id.value = 'a';
    await tester.pumpAndSettle();
    await _openLanguages(tester);
    await _tap(tester, _choice('other'));
    await tester.enterText(find.byType(TextField), 'Arabic');
    await tester.pump();
    final send =
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed!;
    navigator.currentState!.push(MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: Text('Cover')),
    ));
    await tester.pumpAndSettle();
    id.value = 'b';
    await tester.pumpAndSettle();
    send();
    expect(find.text('Cover'), findsOneWidget);
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(_menu('b'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(sent, isEmpty);
  });

  for (final locale in const [Locale('en'), Locale('zh'), Locale('zh', 'HK')]) {
    for (final brightness in Brightness.values) {
      testWidgets('$locale $brightness works at 320px with 2x text',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 680);
        addTearDown(tester.view.reset);
        final sent = <String>[];
        await _mount(tester, sent,
            locale: locale, brightness: brightness, scale: 2);
        final strings = S.of(tester.element(_menu()));
        expect(find.text(strings.Chat_ask_ai), findsOneWidget);
        expect(tester.getSize(_menu()).height, greaterThanOrEqualTo(48));
        await _tap(tester, _menu());
        expect(find.text(strings.Chat_ask_ai_examples), findsOneWidget);
        expect(tester.getSize(_choice('examples')).height,
            greaterThanOrEqualTo(48));
        await _tap(tester, _choice('translate'));
        await _tap(tester, find.text('繁體中文（香港）'));
        expect(sent, [strings.Chat_ask_ai_prompt_translate('繁體中文（香港）')]);
        await _openLanguages(tester);
        await _tap(tester, _choice('other'));
        await tester.enterText(find.byType(TextField), 'Italiano');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();
        expect(sent.last, strings.Chat_ask_ai_prompt_translate('Italiano'));
        expect(sent, hasLength(2));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
