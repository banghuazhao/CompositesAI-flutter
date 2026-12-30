import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/chat/views/chat_clear_draft_button.dart';
import 'package:swiftcomp/presentation/chat/views/chat_expanded_composer.dart';

class _UseCase extends Fake implements ChatUseCase {}

final _manage = find.byKey(const Key('chat-manage-quotes'));
final _sheet = find.byKey(const Key('chat-quote-manager'));
final _all = find.byKey(const Key('chat-remove-all-quotes'));
final _undo = find.byKey(const Key('chat-undo-clear-draft'));
Finder _remove(int index) => find.byKey(ValueKey('chat-remove-quote-$index'));

Future<void> _mount(WidgetTester tester, ChatViewModel model) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 640);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: const [S.delegate],
    home: Scaffold(
      body: Center(
        child: ChatClearDraftButton(
          viewModel: model,
          quoteInBanner: true,
          composerBuilder: (context, clear, removeQuote, notice) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (removeQuote != null) removeQuote,
              if (notice != null) notice,
              TextButton(
                onPressed: () => showExpandedChatComposer(context, model),
                child: const Text('Expand'),
              ),
            ],
          ),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  late ChatViewModel model;
  setUp(() {
    model = ChatViewModel(
      chatUseCase: _UseCase(),
      authUseCase: MockAuthUseCase(),
      userUserCase: MockUserUseCase(),
    )
      ..isLoggedIn = true
      ..selectedChat = Chat(id: 'a', title: 'Research');
  });
  tearDown(() => model.dispose());

  test('deleting a middle block preserves both sides and clamps the selection',
      () {
    const first = '> 第一个\r\n\r\n';
    const middle = '> 材料\n>\n>    E = 12 GPa\n\n';
    const last = '> 第一个\n\n';
    const reply = '  比较一下 🧪\n';
    final draft = model.composerTextController;
    final original = TextEditingValue(
      text: '$first$middle$last$reply',
      selection: TextSelection(
        baseOffset: first.length + 2,
        extentOffset: 3,
        affinity: TextAffinity.upstream,
        isDirectional: true,
      ),
    );
    draft.value = original;
    final request = model.prepareQuoteRemoval()!;
    expect(request.count, 3);
    expect(request.textAt(1), '材料\n\n   E = 12 GPa');
    final undo = model.removeComposerQuote(request.only(1))!;
    expect(draft.text, '$first$last$reply');
    expect(
        draft.selection, original.selection.copyWith(baseOffset: first.length));
    expect(model.undoClearComposerDraft(undo), isTrue);
    expect(draft.value, original);
    expect(model.removeComposerQuote(request.only(0)), isNull);
    model.removeComposerQuote(model.prepareQuoteRemoval()!.only(2));
    expect(draft.text, '$first$middle$reply');
  });

  testWidgets('removing one quote keeps the reply, caret, attachment and Undo',
      (tester) async {
    const file = ChatFile(id: 'file', name: 'Test.pdf', url: '');
    model.toggleKnowledgeFile(file);
    const first = '> Glass\n\n';
    const second = '> Carbon\r\n\r\n';
    const reply = '  Why?\n';
    final draft = model.composerTextController;
    final original = TextEditingValue(
      text: '$first$second$reply',
      selection: TextSelection(
        baseOffset: first.length + second.length + 5,
        extentOffset: first.length + second.length + 2,
      ),
    );
    draft.value = original;
    await _mount(tester, model);
    expect(find.byTooltip('Manage quotes'), findsOneWidget);
    await tester.tap(_manage);
    await tester.pumpAndSettle();
    expect(find.text('Glass'), findsOneWidget);
    expect(find.text('Carbon'), findsOneWidget);
    expect(tester.getSize(_remove(0)).height, greaterThanOrEqualTo(48));
    await tester.tap(_remove(0));
    await tester.pumpAndSettle();
    expect(_sheet, findsNothing);
    expect(_manage, findsNothing);
    expect(find.byKey(const Key('chat-remove-quote')), findsOneWidget);
    expect(draft.text, '$second$reply');
    expect(
        draft.selection,
        TextSelection(
          baseOffset: second.length + 5,
          extentOffset: second.length + 2,
        ));
    expect(model.pendingFiles, [file]);
    await tester.tap(_undo);
    await tester.pumpAndSettle();
    expect(draft.value, original);
    expect(model.pendingFiles, [file]);
    expect(_manage, findsOneWidget);
  });

  testWidgets('expanded editor scrolls quotes and removes all at 320px and 2x',
      (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final quotes = List.generate(20, (i) => '> Test $i\n\n').join();
    final draft = model.composerTextController..text = '${quotes}Reply';
    await _mount(tester, model);
    await tester.tap(find.text('Expand'));
    await tester.pumpAndSettle();
    await tester.tap(_manage.hitTestable());
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      _remove(19),
      240,
      scrollable:
          find.descendant(of: _sheet, matching: find.byType(Scrollable)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Test 19').hitTestable(), findsOneWidget);
    expect(_remove(19).hitTestable(), findsOneWidget);
    expect(find.text('Remove all quotes'), findsOneWidget);
    await tester.tap(_all);
    await tester.pumpAndSettle();
    expect(draft.text, 'Reply');
    await tester.tap(_undo.hitTestable());
    await tester.pumpAndSettle();
    expect(draft.text, '${quotes}Reply');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('edited drafts and IME composing invalidate the open sheet',
      (tester) async {
    const text = '> A\n\n> B\n\n拼音';
    final draft = model.composerTextController..text = text;
    await _mount(tester, model);
    await tester.tap(_manage);
    await tester.pumpAndSettle();
    final stale = tester.widget<IconButton>(_remove(0)).onPressed!;
    draft.text = 'edited';
    draft.text = text;
    stale();
    await tester.pumpAndSettle();
    expect(_sheet, findsNothing);
    await tester.tap(_manage);
    await tester.pumpAndSettle();
    stale();
    expect(_sheet, findsOneWidget);
    draft.value = draft.value.copyWith(
      composing: TextRange(start: text.length - 2, end: text.length),
    );
    await tester.pumpAndSettle();
    expect(_sheet, findsNothing);
    expect(_manage, findsNothing);
    expect(_undo, findsNothing);
    expect(draft.text, text);
  });

  testWidgets('switching chats removes only the covered quote sheet',
      (tester) async {
    const text = '> A\n\n> B\n\nNotes';
    final draft = model.composerTextController..text = text;
    final chat = model.selectedChat;
    await _mount(tester, model);
    await tester.tap(_manage);
    await tester.pumpAndSettle();
    final stale = tester.widget<IconButton>(_remove(0)).onPressed!;
    showDialog<void>(
      context: tester.element(_sheet),
      builder: (_) => const AlertDialog(title: Text('Cover')),
    );
    await tester.pumpAndSettle();
    stale();
    model.selectedChat = Chat(id: 'b', title: 'Other');
    model.selectedChat = chat;
    await tester.pumpAndSettle();
    expect(find.text('Cover'), findsOneWidget);
    expect(_sheet, findsNothing);
    expect(draft.text, text);
    expect(_undo, findsNothing);
  });
}
