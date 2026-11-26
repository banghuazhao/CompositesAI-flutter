import 'package:domain/auth/mocks/auth_use_case_mock.dart';
import 'package:domain/auth/mocks/user_use_case_mock.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:swiftcomp/generated/l10n.dart';
import 'package:swiftcomp/presentation/chat/viewModels/chat_view_model.dart';
import 'package:swiftcomp/presentation/settings/views/settings_page.dart';
import 'package:swiftcomp/presentation/tools/model/calc_report.dart';
import 'package:swiftcomp/presentation/tools/model/unit_system.dart';
import 'package:swiftcomp/presentation/tools/widget/explain_failure_result_button.dart';

class _NoChatRequests extends Fake implements ChatUseCase {}

class _ChatModel extends ChatViewModel {
  _ChatModel()
      : super(
          chatUseCase: _NoChatRequests(),
          authUseCase: MockAuthUseCase(),
          userUserCase: MockUserUseCase(),
        );

  @override
  List<ChatFile> pendingFiles = [];
}

void main() {
  testWidgets('opens an editable New chat draft without calling the backend',
      (tester) => _verifyDraftHandoff(tester, withFiles: false));
  testWidgets('asks before carrying pending attachments into the draft',
      (tester) => _verifyDraftHandoff(tester, withFiles: true));
}

Future<void> _verifyDraftHandoff(WidgetTester tester,
    {required bool withFiles}) async {
  final chat = _ChatModel()..isLoggedIn = true;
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
          body: TextField(controller: chat.composerTextController),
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
  await tester.enterText(find.byType(TextField), 'Edited explanation');
  expect(chat.composerTextController.text, 'Edited explanation');
  chat.selectedChat = originalChat;
  expect(chat.composerTextController.text, 'Separate conversation draft');
}
