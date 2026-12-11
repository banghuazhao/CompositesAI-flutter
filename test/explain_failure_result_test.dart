import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_calculator_quantity.dart';
import 'package:domain/chat/entities/chat_file.dart';
import 'package:domain/chat/entities/chat_folder.dart';
import 'package:domain/chat/entities/chat_model.dart';
import 'package:domain/chat/entities/chat_stream_event.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/controllers/chat_composer_controller.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/settings/views/settings_page.dart';
import 'package:swiftcomp/presentation/tools/model/calc_report.dart';
import 'package:swiftcomp/presentation/tools/model/unit_system.dart';
import 'package:swiftcomp/presentation/tools/widget/explain_failure_result_button.dart';

class _NoChatRequests extends Fake implements ChatUseCase {}

class _RecordingChatRequests extends _NoChatRequests {
  final createdFrom = <Message>[];

  @override
  Future<Chat> createChat(Message message) async {
    createdFrom.add(message);
    return Chat(id: 'calculation', title: 'Laminate failure');
  }

  @override
  Future<List<Chat>> fetchChats({int? page}) async => [];

  @override
  Future<List<Chat>> fetchPinnedChats() async => [];

  @override
  Future<List<ChatFolder>> fetchFolders() async => [];

  @override
  Future<void> persistMessages(List<Message> messages, Chat chat) async {}

  @override
  Stream<ChatStreamEvent> sendMessages(
    List<Message> messages,
    Chat chat,
    String id, {
    List<String> toolIds = const [],
    ChatModel? model,
  }) =>
      Stream.value(
          const ChatStreamEvent(content: 'The strength ratio is 1.7.'));
}

class _ChatModel extends ChatViewModel {
  _ChatModel([ChatUseCase? useCase])
      : super(
          chatUseCase: useCase ?? _NoChatRequests(),
          authUseCase: MockAuthUseCase(),
          userUserCase: MockUserUseCase(),
        );

  @override
  List<ChatFile> pendingFiles = [];
}

void main() {
  testWidgets('stages editable solver results for an explicit send',
      (tester) => _verifyDraftHandoff(tester, withFiles: false));
  testWidgets(
      'changing calculator inputs removes the old solver evidence',
      (tester) => _verifyDraftHandoff(tester,
          withFiles: false, editReportInputs: true));
  testWidgets('asks before carrying pending attachments into the draft',
      (tester) => _verifyDraftHandoff(tester, withFiles: true));

  test('edited solver rows lose provenance and clear undo restores it', () {
    final composer = ChatComposerController();
    addTearDown(composer.dispose);
    const result = 'Failure\nMaximum stress | 1.7 | 2';
    const originalText = 'Explain this.\n\n$result';
    const ratio = ChatCalculatorQuantity(
        label: 'Strength ratio R', value: '1.7', unit: '');
    expect(
      composer.replaceIfCurrent(
        composer.takeTicket(),
        originalText,
        calculatorReportText: result,
        calculatorQuantities: [ratio],
      ),
      isTrue,
    );

    final original = composer.takeTicket();
    expect(composer.replaceIfCurrent(original, ''), isTrue);
    expect(composer.restoreIfCurrent(composer.takeTicket(), original), isTrue);
    expect(composer.calculatorQuantitiesFor(originalText), [ratio]);

    composer.textController.text = '${originalText}9';
    expect(composer.calculatorQuantitiesFor(composer.textController.text),
        isEmpty);
  });
}

Future<void> _verifyDraftHandoff(WidgetTester tester,
    {required bool withFiles, bool editReportInputs = false}) async {
  final requests = withFiles ? null : _RecordingChatRequests();
  final chat = _ChatModel(requests)..isLoggedIn = true;
  addTearDown(chat.dispose);
  chat.composerTextController.text = 'Existing new chat draft';
  final originalChat = Chat(id: 'old', title: 'Previous calculation');
  chat.selectedChat = originalChat;
  chat.composerTextController.text = 'Separate conversation draft';
  if (withFiles) {
    chat.pendingFiles = const [
      ChatFile(id: 'pending', name: 'Existing attachment', url: ''),
    ];
  }
  final longLayup = List.filled(400, '45/-45').join('/');
  final navigatorKey = GlobalKey<NavigatorState>();
  var reportsBuilt = 0;

  await tester.pumpWidget(
    ChangeNotifierProvider<ChatViewModel>.value(
      value: chat,
      child: MaterialApp(
        navigatorKey: navigatorKey,
        supportedLocales: S.delegate.supportedLocales,
        localizationsDelegates: const [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: TextField(
            controller: chat.composerTextController,
            maxLines: 7,
          ),
        ),
      ),
    ),
  );
  final navigator = navigatorKey.currentState!;
  final settingsResult = navigator.push<String>(
    MaterialPageRoute(
      settings: const RouteSettings(name: SettingsPage.routeName),
      builder: (_) => const Scaffold(body: Text('Settings')),
    ),
  );
  await tester.pumpAndSettle();
  navigator.push<void>(
    MaterialPageRoute(
      builder: (_) => Scaffold(
        body: ExplainFailureResultButton(
          buildReport: () {
            reportsBuilt++;
            return CalcReport(
              title: 'Laminate Failure Analysis',
              units: Units.us,
              inputs: [
                ValuesSection('Layup', [
                  ReportEntry('Layup sequence', longLayup),
                  const ReportEntry('Ply thickness', 0.01, 'in'),
                ]),
                const ValuesSection('Applied loads', [
                  ReportEntry('N11', 20, 'kip/in'),
                ]),
              ],
              results: const [
                TableSection(
                  'First-ply failure',
                  headers: ['Criterion', 'Strength ratio R', 'Critical ply'],
                  rows: [
                    ['Maximum stress', 1.7, 2],
                  ],
                ),
              ],
              notes: const ['Mechanical loads only.'],
            );
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(reportsBuilt, 0);

  await tester.tap(find.text('Explain this result'));
  await tester.pumpAndSettle();
  if (withFiles) {
    expect(find.text('Keep pending attachments?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(chat.selectedChat, originalChat);
    expect(reportsBuilt, 0);
    await tester.tap(find.text('Explain this result'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep attachments'));
    await tester.pumpAndSettle();
    expect(chat.pendingFiles.single.id, 'pending');
  }

  expect(await settingsResult, SettingsPage.openedCalculatorDraft);
  expect(reportsBuilt, 1);
  expect(chat.selectedChat, isNull);
  final draft = chat.composerTextController.text;
  expect(draft,
      startsWith('Existing new chat draft\n\nLaminate Failure Analysis'));
  expect(draft, contains('N11: 20 kip/in'));
  expect(draft, contains('Maximum stress | 1.7 | 2'));
  expect(draft, contains('Mechanical loads only.'));
  expect(draft, isNot(contains(longLayup)));
  expect(draft.length, lessThan(1000));
  expect(find.byType(TextField), findsOneWidget);
  if (requests != null) {
    expect(requests.createdFrom, isEmpty);
    final report =
        editReportInputs ? draft.replaceFirst('N11: 20', 'N11: 30') : draft;
    await tester.enterText(
        find.byType(TextField), 'Check this ratio.\n\n$report');
    await tester.runAsync(
        () => chat.sendComposerMessage().timeout(const Duration(seconds: 5)));
    await tester.pumpAndSettle();
    final sent = requests.createdFrom.single;
    expect(sent.content, startsWith('Check this ratio.'));
    final stored = Message.fromJson(sent.toJson());
    if (editReportInputs) {
      expect(sent.content, contains('N11: 30 kip/in'));
      expect(stored.calculatorQuantities, isEmpty);
    } else {
      expect(sent.calculatorQuantities, hasLength(2));
      expect(
        stored.calculatorQuantities.map((entry) => entry.value),
        ['1.7', '2'],
      );
      expect(
          stored.calculatorQuantities.first.label, contains('Maximum stress'));
    }
    expect(sent.toCompletedJson().containsKey('calculator_evidence'), isFalse);
  } else {
    await tester.enterText(find.byType(TextField), 'Edited explanation');
    expect(chat.composerTextController.text, 'Edited explanation');
  }
  chat.selectedChat = originalChat;
  expect(chat.composerTextController.text, 'Separate conversation draft');
}
