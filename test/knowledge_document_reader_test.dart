import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:data/chat/chat_repository_imp.dart';
import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat_file.dart';
import 'package:domain/chat/entities/chat_source.dart';
import 'package:domain/chat/entities/knowledge_document.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:infrastructure/api_environment.dart';
import 'package:infrastructure/authenticated_http_client.dart';
import 'package:infrastructure/token_provider.dart';
import 'package:swiftcomp/presentation/chat/views/knowledge_document_page.dart';

class _TestEnvironment extends APIEnvironment {
  @override
  Future<String> getBaseUrl() async => 'https://example.test/api/v1';
}

class _TestTokenProvider extends TokenProvider {
  @override
  Future<String?> getToken() async => 'test-token';
}

class _ReaderUseCase extends Fake implements ChatUseCase {
  _ReaderUseCase({
    this.content = 'Current material data',
    this.versions = const [
      KnowledgeDocumentVersion(version: 1, kind: 'edited')
    ],
  });

  final String content;
  final List<KnowledgeDocumentVersion> versions;
  final Map<int, Future<String>> versionTexts = {};
  final List<String> requestedImages = [];

  @override
  Future<KnowledgeDocument> fetchKnowledgeDocument(String fileId) async =>
      KnowledgeDocument(
        content: content,
        freshness: 'fresh',
        versions: versions,
      );

  @override
  Future<String> fetchKnowledgeDocumentVersion(String fileId, int version) =>
      versionTexts[version] ?? Future.value('Previous material data');

  @override
  Future<Uint8List> fetchKnowledgeDocumentImage(
      String fileId, String name) async {
    requestedImages.add(name);
    return Uint8List(0);
  }
}

void main() {
  test('document reader uses authenticated GET endpoints', () async {
    final requests = <http.Request>[];
    final token = _TestTokenProvider();
    final client = AuthenticatedHttpClient(
      MockClient((request) async {
        requests.add(request);
        switch (request.url.path) {
          case '/api/v1/files/file-1/markdown':
            return http.Response(
              jsonEncode({
                'content': 'Current text',
                'freshness': 'stale',
                'versions': {
                  'versions': [
                    {'version': 2, 'kind': 'edited', 'note': 'Correction'}
                  ]
                },
              }),
              200,
            );
          case '/api/v1/files/file-1/versions/2':
            return http.Response(jsonEncode({'content': 'Older text'}), 200);
          case '/api/v1/files/file-1/images/figure-1.png':
            return http.Response.bytes([1, 2, 3], 200);
        }
        return http.Response('Not found', 404);
      }),
      token,
    );
    final repository = ChatRepositoryImpl(
      authClient: client,
      apiEnvironment: _TestEnvironment(),
      tokenProvider: token,
    );

    final document = await repository.fetchKnowledgeDocument('file-1');
    expect(document.content, 'Current text');
    expect(document.freshness, 'stale');
    expect(document.versions.single.version, 2);
    expect(document.versions.single.note, 'Correction');
    expect(await repository.fetchKnowledgeDocumentVersion('file-1', 2),
        'Older text');
    expect(
      await repository.fetchKnowledgeDocumentImage('file-1', 'figure-1.png'),
      [1, 2, 3],
    );
    expect(requests, hasLength(3));
    expect(requests.every((request) => request.method == 'GET'), isTrue);
    expect(
      requests.every(
          (request) => request.headers['Authorization'] == 'Bearer test-token'),
      isTrue,
    );
    await expectLater(
      repository.fetchKnowledgeDocumentImage('file-1', '../secret'),
      throwsArgumentError,
    );
  });

  test('document images preserve plain Unicode and punctuation filenames',
      () async {
    final requests = <http.Request>[];
    final token = _TestTokenProvider();
    final repository = ChatRepositoryImpl(
      authClient: AuthenticatedHttpClient(MockClient((request) async {
        requests.add(request);
        return http.Response.bytes([1, 2, 3], 200);
      }), token),
      apiEnvironment: _TestEnvironment(),
      tokenProvider: token,
    );
    const name = '材料 figure (1)?#.png';
    expect(await repository.fetchKnowledgeDocumentImage('file-1', name),
        [1, 2, 3]);
    expect(requests.single.url.pathSegments.last, name);
    expect(requests.single.url.hasQuery, false);
    expect(requests.single.url.hasFragment, false);
    for (final invalid in [
      '',
      '.',
      '..',
      '../figure.png',
      'a/b.png',
      'a\\b.png',
      'a\u0000.png'
    ]) {
      await expectLater(
        repository.fetchKnowledgeDocumentImage('file-1', invalid),
        throwsArgumentError,
      );
    }
    expect(requests, hasLength(1));
  });

  testWidgets('reader can inspect an archived version and return to current',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: KnowledgeDocumentPage(
        file: const ChatFile(id: 'file-1', name: 'Materials.md', url: ''),
        useCase: _ReaderUseCase(),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Current material data'), findsOneWidget);

    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Version 1'));
    await tester.pumpAndSettle();
    expect(find.text('Previous material data'), findsOneWidget);

    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Current version'));
    await tester.pumpAndSettle();
    expect(find.text('Current material data'), findsOneWidget);
  });

  testWidgets('preview requests only document images', (tester) async {
    final useCase = _ReaderUseCase(
      content: '![Remote](https://other.example/image.png)\n\n'
          '![Figure](images/figure-1.png)',
    );
    await tester.pumpWidget(MaterialApp(
      home: KnowledgeDocumentPage(
        file: const ChatFile(id: 'file-1', name: 'Materials.md', url: ''),
        useCase: useCase,
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Preview Markdown'));
    await tester.pumpAndSettle();
    expect(useCase.requestedImages, ['figure-1.png']);
  });

  testWidgets('preview accepts encoded plain names and rejects escaping URLs',
      (tester) async {
    const name = '材料 figure (1)?#.png';
    final useCase = _ReaderUseCase(
      content: '![Figure](images/${Uri.encodeComponent(name)})\n\n'
          '![Remote](https://other.example/figure.png)\n\n'
          '![Escape](images/%2E%2E%2Ffigure.png)\n\n'
          '![Backslash](images/a%5Cb.png)\n\n'
          '![Nul](images/a%00.png)\n\n'
          '![Query](images/a.png?secret=1)',
    );
    await tester.pumpWidget(MaterialApp(
      home: KnowledgeDocumentPage(
        file: const ChatFile(id: 'file-1', name: 'Materials.md', url: ''),
        useCase: useCase,
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Preview Markdown'));
    await tester.pumpAndSettle();
    expect(useCase.requestedImages, [name]);
  });

  testWidgets('reader starts at a deep passage and accepts line wrapping',
      (tester) async {
    final before =
        List.generate(400, (index) => 'Unrelated paragraph $index.').join('\n');
    const excerpt = 'The measured modulus was 134 GPa.';
    await tester.pumpWidget(MaterialApp(
      home: KnowledgeDocumentPage(
        file: const ChatFile(id: 'file-1', name: 'Materials.md', url: ''),
        useCase: _ReaderUseCase(
          content: '$before\n\nThe measured modulus\nwas 134 GPa.\n\nAppendix.',
        ),
        citedExcerpt: excerpt,
      ),
    ));
    await tester.pumpAndSettle();

    final target = find.text('The measured modulus\nwas 134 GPa.');
    expect(target, findsOneWidget);
    expect(tester.getTopLeft(target).dy, lessThan(200));
    expect(find.text('Appendix.'), findsNothing);
    expect(find.textContaining('Appendix.'), findsOneWidget);
    expect(find.text('Ask about this passage'), findsNothing);
  });

  testWidgets(
      'asking uses exact visible text and omits unknown current version',
      (tester) async {
    const excerpt = 'The measured modulus\nwas 134  GPa.';
    final asked = <(String, int?)>[];
    await tester.pumpWidget(MaterialApp(
      home: KnowledgeDocumentPage(
        file: const ChatFile(id: 'file-1', name: 'Materials.md', url: ''),
        useCase: _ReaderUseCase(content: 'Heading\n\n$excerpt\n\nAppendix'),
        citedExcerpt: 'the measured modulus was 134 GPa.',
        onAskAboutPassage: (text, version) => asked.add((text, version)),
      ),
    ));
    await tester.pumpAndSettle();

    final ask = find.text('Ask about this passage');
    await tester.tap(ask);
    await tester.pump();
    expect(asked, [(excerpt, null)]);

    await tester.tap(find.byTooltip('Preview Markdown'));
    await tester.pumpAndSettle();
    expect(ask, findsNothing);
  });

  testWidgets(
      'asking uses the complete cited row and its loaded archived version',
      (tester) async {
    const originalRow = '| Fabric A | 126 |';
    const updatedRow = '| Fabric A | 134 |';
    String document(String row) => '## Table 2: Coupon results\n\n'
        '| Material | Modulus |\n| --- | --- |\n$row';
    final newVersion = Completer<String>();
    final useCase = _ReaderUseCase(versions: const [
      KnowledgeDocumentVersion(version: 1),
      KnowledgeDocumentVersion(version: 2),
    ])
      ..versionTexts[1] = Future.value(document(originalRow))
      ..versionTexts[2] = newVersion.future;
    final asked = <(String, int?)>[];
    await tester.pumpWidget(MaterialApp(
      home: KnowledgeDocumentPage(
        file: const ChatFile(id: 'file-1', name: 'Materials.md', url: ''),
        useCase: useCase,
        citedLocation: const ChatSourceLocation(table: '2', row: 'Fabric A'),
        onAskAboutPassage: (text, version) => asked.add((text, version)),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Version 1'));
    await tester.pumpAndSettle();
    final ask = find.text('Ask about this passage');
    await tester.tap(ask);
    await tester.pump();
    expect(asked, [(originalRow, 1)]);

    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Version 2'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(ask, findsNothing);

    newVersion.complete(document(updatedRow));
    await tester.pumpAndSettle();
    await tester.tap(ask);
    await tester.pump();
    expect(asked, [(originalRow, 1), (updatedRow, 2)]);
  });

  testWidgets('reader finds the named row within the cited Markdown table',
      (tester) async {
    final useCase = _ReaderUseCase(
      content: '## Table 1: Unrelated data\n\n| Fabric A | 88 |\n\n'
          '**Table 2: Coupon results**\n\n'
          '| Material | Modulus |\n'
          '| --- | --- |\n'
          '| Fabric A | 134 |\n'
          '| Fabric B | 93 |',
    );
    await tester.pumpWidget(MaterialApp(
      home: KnowledgeDocumentPage(
        file: const ChatFile(id: 'file-1', name: 'Materials.md', url: ''),
        useCase: useCase,
        citedLocation: const ChatSourceLocation(table: '2', row: 'Fabric A'),
      ),
    ));
    await tester.pumpAndSettle();

    expect(
        find.byKey(const ValueKey('cited-document-passage')), findsOneWidget);
    expect(find.text('| Fabric A | 134 |'), findsOneWidget);
  });

  testWidgets('reader shows the full text if the cited passage is ambiguous',
      (tester) async {
    const content = 'First: measured result.\nSecond: measured result.';
    await tester.pumpWidget(MaterialApp(
      home: KnowledgeDocumentPage(
        file: const ChatFile(id: 'file-1', name: 'Materials.md', url: ''),
        useCase: _ReaderUseCase(content: content),
        citedExcerpt: 'measured result.',
        onAskAboutPassage: (_, __) => fail('Ambiguous text must not be sent'),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('cited-document-passage')), findsNothing);
    expect(find.text('The cited passage could not be located in this version.'),
        findsOneWidget);
    expect(find.text('Ask about this passage'), findsNothing);
    expect(find.text(content), findsOneWidget);
  });
}
