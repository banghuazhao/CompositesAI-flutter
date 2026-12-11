import 'package:domain/auth/entities/user.dart';
import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_source.dart';
import 'package:domain/chat/entities/knowledge_document.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/app/injection_container.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/chat/views/chat_citation_widgets.dart';
import 'package:swiftcomp/presentation/chat/views/chat_screen.dart';
import 'package:swiftcomp/presentation/chat/views/knowledge_document_page.dart';

const _sourceTitle = 'Laminate Failure Manual';
const _sourceUrl = 'https://example.test/laminate-failure.pdf';
const _firstPassage = 'The reinforcement is kept in a dry room.';
const _secondPassage = 'The first load step changes the controlling ply.';
const _askLabel = 'Ask about this passage';

class _ChatUseCase extends Fake implements ChatUseCase {}

class _PrivateSource extends Fake implements ChatUseCase {
  final openedFiles = <String>[];
  final openedVersions = <(String, int)>[];
  static const archivedPassage =
      'The FIRST load step changes the controlling ply.';

  @override
  Future<KnowledgeDocument> fetchKnowledgeDocument(String fileId) async {
    openedFiles.add(fileId);
    return const KnowledgeDocument(
      content: 'Current section\n\n$_secondPassage',
      freshness: 'fresh',
      versions: [KnowledgeDocumentVersion(version: 11)],
    );
  }

  @override
  Future<String> fetchKnowledgeDocumentVersion(
      String fileId, int version) async {
    openedVersions.add((fileId, version));
    return 'Unrelated archival content\n\n$archivedPassage';
  }
}

class _ChatModel extends ChatViewModel {
  _ChatModel()
      : super(
          chatUseCase: _ChatUseCase(),
          authUseCase: MockAuthUseCase(),
          userUserCase: MockUserUseCase(),
        ) {
    isLoggedIn = true;
    user = User(id: 'account-a', email: 'a@example.test');
  }

  final sentMessages = <String>[];

  void showChat(String id, {List<Message> history = const []}) {
    selectedChat = Chat(id: id, title: 'Chat $id');
    messages = List.of(history);
    notifyListeners();
  }

  @override
  Future<void> fetchAuthSessionNew() async {}

  @override
  Future<void> fetchChats() async {}

  @override
  Future<void> fetchTools() async {}

  @override
  Future<void> sendInputMessage(String text,
      {VoidCallback? onMessageAccepted}) async {
    sentMessages.add(text);
    onMessageAccepted?.call();
  }
}

final _composer = find.byKey(const Key('chat-composer'));
final _askActions = find.text(_askLabel);

List<Message> _citedExchange({
  bool includePassages = true,
  String? privateFileId,
}) {
  final question = Message(role: 'user', content: 'How is failure calculated?');
  return [
    question,
    Message(
      role: 'assistant',
      content: 'The reference explains how to check the result [1].',
      sources: [
        ChatSource.fromJson({
          'citation_id': 1,
          'source': {
            'name': _sourceTitle,
            if (privateFileId != null)
              'file_id': privateFileId
            else
              'url': _sourceUrl,
          },
          if (includePassages) ...{
            'document': [_firstPassage, _secondPassage],
            'metadata': [
              {'page_number': 2, 'section': 'Storage'},
              {
                'page_number': 12,
                'section': 'Failure sequence',
                'table_number': '8',
                'table_row': 'Controlling ply',
                'document_version': 7,
              },
            ],
          },
        }),
      ],
    ),
  ];
}

Future<void> _mountChat(WidgetTester tester, _ChatModel model) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(600, 900);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider<ChatViewModel>.value(
    value: model,
    child: MaterialApp(
      locale: const Locale('en'),
      supportedLocales: S.delegate.supportedLocales,
      localizationsDelegates: const [
        S.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const ChatScreen(),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _openCitation(WidgetTester tester) async {
  await tester.tap(find.byType(ChatCitationBadge));
  await tester.pumpAndSettle();
  expect(find.text('Source [1]'), findsOneWidget);
}

VoidCallback _firstAskAction(WidgetTester tester) => tester
    .widget<ButtonStyleButton>(find.ancestor(
      of: _askActions.first,
      matching: find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
    ))
    .onPressed!;

void main() {
  late _ChatModel model;

  setUp(() => model = _ChatModel());
  tearDown(() => model.dispose());

  testWidgets('adds just the selected passage to the editable composer draft',
      (tester) async {
    const existing = '  Compare with our current failure analysis.  ';
    model.showChat('a', history: _citedExchange());
    await _mountChat(tester, model);
    await tester.enterText(_composer, existing);
    await tester.pumpAndSettle();

    await _openCitation(tester);
    expect(_askActions, findsNWidgets(2));
    await tester.ensureVisible(_askActions.last);
    await tester.pumpAndSettle();
    await tester.tap(_askActions.last);
    await tester.pumpAndSettle();

    expect(find.text('Source [1]'), findsNothing);
    expect(model.selectedChat?.id, 'a');
    final field = tester.widget<TextField>(_composer);
    final draft = field.controller!.text;
    expect(field.readOnly, isFalse);
    expect(draft, startsWith(existing));
    expect(draft, contains(_sourceTitle));
    expect(draft, contains(_sourceUrl));
    expect(draft, contains('Page 12'));
    expect(draft, contains('Failure sequence'));
    expect(draft, contains('Table 8'));
    expect(draft, contains('Controlling ply'));
    expect(draft, contains('Revision 7'));
    expect(draft, contains(_secondPassage));
    expect(draft, isNot(contains(_firstPassage)));
    expect(draft, isNot(contains('Storage')));
    expect(draft, isNot(contains('How does this passage apply')));
    expect(model.sentMessages, isEmpty);

    await tester.enterText(_composer, '$draft\nWhich ply is affected?');
    expect(
        model.composerTextController.text, endsWith('Which ply is affected?'));
    expect(model.sentMessages, isEmpty);
  });

  testWidgets('an old passage action cannot modify another conversation draft',
      (tester) async {
    model.showChat('b');
    model.composerTextController.text = 'Unsent question in B';
    model.showChat('a', history: _citedExchange());
    await _mountChat(tester, model);
    await _openCitation(tester);

    final oldAction = _firstAskAction(tester);
    model.showChat('b');
    oldAction();
    await tester.pumpAndSettle();

    expect(model.selectedChat?.id, 'b');
    expect(model.composerTextController.text, 'Unsent question in B');
    expect(model.sentMessages, isEmpty);
  });

  testWidgets('an old passage action cannot cross an account change',
      (tester) async {
    model.showChat('a', history: _citedExchange());
    await _mountChat(tester, model);
    await _openCitation(tester);
    final oldAction = _firstAskAction(tester);

    model.user = User(id: 'account-b', email: 'b@example.test');
    model.notifyListeners();
    model.composerTextController.text = 'A new account draft';
    oldAction();
    await tester.pumpAndSettle();

    expect(model.selectedChat?.id, 'a');
    expect(model.composerTextController.text, 'A new account draft');
    expect(model.sentMessages, isEmpty);
  });

  testWidgets('an empty composer gets an editable question about the passage',
      (tester) async {
    model.showChat('a', history: _citedExchange());
    await _mountChat(tester, model);
    await _openCitation(tester);
    await tester.tap(_askActions.first);
    await tester.pumpAndSettle();

    expect(
      model.composerTextController.text,
      startsWith('How does this passage apply to my question?'),
    );
    expect(model.composerTextController.text, contains(_firstPassage));
    expect(model.composerTextController.text, isNot(contains(_secondPassage)));
    expect(model.sentMessages, isEmpty);
  });

  testWidgets('the selection menu quotes only the selected substring',
      (tester) async {
    const selection = 'changes the controlling ply';
    model.showChat('a', history: _citedExchange());
    await _mountChat(tester, model);
    await _openCitation(tester);

    final excerpt = find.byWidgetPredicate((widget) =>
        widget is EditableText && widget.controller.text == _secondPassage);
    await tester.ensureVisible(excerpt);
    final editable = tester.state<EditableTextState>(excerpt);
    final start = _secondPassage.indexOf(selection);
    editable.userUpdateTextEditingValue(
      editable.textEditingValue.copyWith(
        selection: TextSelection(
            baseOffset: start, extentOffset: start + selection.length),
      ),
      SelectionChangedCause.keyboard,
    );
    await tester.pump();

    final toolbar =
        editable.widget.contextMenuBuilder!(editable.context, editable)
            as AdaptiveTextSelectionToolbar;
    toolbar.buttonItems!
        .singleWhere((item) => item.label == _askLabel)
        .onPressed!();
    await tester.pumpAndSettle();

    expect(find.text('Source [1]'), findsNothing);
    final draft = model.composerTextController.text;
    expect(draft, endsWith('> $selection'));
    expect(draft, contains('Page 12'));
    expect(draft, isNot(contains(_secondPassage)));
    expect(draft, isNot(contains(_firstPassage)));
    expect(model.sentMessages, isEmpty);
  });

  testWidgets('the private reader returns the versioned passage into chat',
      (tester) async {
    const fileId = 'private-manual';
    final source = _PrivateSource();
    sl.registerSingleton<ChatUseCase>(source);
    addTearDown(() => sl.unregister<ChatUseCase>());
    model.showChat('a', history: _citedExchange(privateFileId: fileId));
    await _mountChat(tester, model);
    await tester.enterText(_composer, 'Compare with the archived material.');
    await tester.pumpAndSettle();
    await _openCitation(tester);

    final openPassage = find.text('Open passage').last;
    await tester.ensureVisible(openPassage);
    await tester.tap(openPassage);
    await tester.pumpAndSettle();
    final reader = find.byType(KnowledgeDocumentPage, skipOffstage: false);
    expect(reader, findsOneWidget);
    expect(source.openedFiles, [fileId]);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Version 11'));
    await tester.pumpAndSettle();
    expect(source.openedVersions, [(fileId, 11)]);
    final readerAsk = find.descendant(of: reader, matching: _askActions);
    await tester.tap(readerAsk);
    await tester.pumpAndSettle();

    expect(reader, findsNothing);
    expect(find.text('Source [1]', skipOffstage: false), findsNothing);
    expect(model.selectedChat?.id, 'a');
    final draft = model.composerTextController.text;
    expect(draft, startsWith('Compare with the archived material.'));
    expect(draft, contains(_sourceTitle));
    expect(draft, contains('Revision 11'));
    expect(draft, endsWith('> ${_PrivateSource.archivedPassage}'));
    expect(draft, isNot(contains('Revision 7')));
    expect(draft, isNot(contains('Unrelated archival content')));
    expect(model.sentMessages, isEmpty);
  });

  testWidgets('a citation without an excerpt has no passage draft action',
      (tester) async {
    model.showChat('a', history: _citedExchange(includePassages: false));
    await _mountChat(tester, model);
    await _openCitation(tester);

    expect(_askActions, findsNothing);
    expect(find.text('Open source'), findsOneWidget);
    expect(model.composerTextController.text, isEmpty);
  });
}
