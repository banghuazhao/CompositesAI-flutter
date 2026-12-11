import 'package:domain/chat/chat_use_case.dart';
import 'package:domain/chat/entities/chat_source.dart';
import 'package:domain/chat/entities/chat_stream_event.dart';
import 'package:domain/chat/entities/knowledge_document.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftcomp/app/injection_container.dart';
import 'package:swiftcomp/presentation/chat/model/chat_citation.dart';
import 'package:swiftcomp/presentation/chat/views/ai_markdown_message.dart';
import 'package:swiftcomp/presentation/chat/views/chat_citation_widgets.dart';

class _ReaderUseCase extends Fake implements ChatUseCase {
  final requestedFiles = <String>[];

  @override
  Future<KnowledgeDocument> fetchKnowledgeDocument(String fileId) async {
    requestedFiles.add(fileId);
    return const KnowledgeDocument(
      content:
          '# Introduction\n\n# Coupon results\n\nThe measured modulus was 134 GPa.',
      freshness: 'fresh',
      versions: [],
    );
  }
}

void main() {
  group('ChatCitationParser', () {
    test('maps citation markers to explicit and tool-provided URLs', () {
      final citations = ChatCitationParser.parse(
        markdown:
            'NASA reports this result 【1†NASA Technical Reports】 and [2](https://example.com/paper).',
        statusHistory: const [
          ToolStatus(
            query: 'composite rotor blades',
            urls: [
              'https://ntrs.nasa.gov/citations/example',
              'https://example.com/paper',
            ],
          ),
        ],
      );

      expect(citations, hasLength(2));
      expect(citations[0].number, 1);
      expect(citations[0].displayTitle, 'NASA Technical Reports');
      expect(citations[0].uri?.host, 'ntrs.nasa.gov');
      expect(citations[1].number, 2);
      expect(citations[1].uri, Uri.parse('https://example.com/paper'));
      expect(citations[0].context, contains('composite rotor blades'));
    });

    test('maps citation markers to message source URLs by citation_id', () {
      final citations = ChatCitationParser.parse(
        markdown: 'Laminate stiffness is orthotropic [1] and [2].',
        sources: [
          ChatSource.fromJson({
            'citation_id': 1,
            'source': {'name': 'NASA Technical Reports'},
            'metadata': [
              {
                'name': 'NASA Technical Reports',
                'source': 'https://ntrs.nasa.gov/citations/example',
                'citation_id': 1,
                'bibliographic': {
                  'author_full_name': 'Wenbin Yu',
                  'title':
                      'Inertial and elastic properties of general composite beams',
                  'journal': 'Composite Structures',
                  'publisher': 'Elsevier',
                  'publication_year': '2025',
                  'doi': '10.1016/j.compstruct.2024.118690',
                },
              },
            ],
            'document': [
              'Composite rotor blades exhibit orthotropic stiffness...',
            ],
          }),
          ChatSource.fromJson({
            'citation_id': 2,
            'source': {
              'name': 'Example Paper',
              'url': 'https://example.com/paper',
            },
            'metadata': [
              {'name': 'Example Paper', 'citation_id': 2},
            ],
          }),
        ],
      );

      expect(citations, hasLength(2));
      expect(citations[0].uri?.host, 'ntrs.nasa.gov');
      expect(citations[0].displayTitle, 'NASA Technical Reports');
      expect(citations[0].bibliographicText, contains('Wenbin Yu'));
      expect(citations[0].bibliographicText, contains('Elsevier'));
      expect(
        citations[0].bibliographicText,
        contains('https://doi.org/10.1016/j.compstruct.2024.118690'),
      );
      expect(
        citations[0].excerpts.single,
        contains('Composite rotor blades exhibit'),
      );
      expect(citations[1].uri, Uri.parse('https://example.com/paper'));
      expect(citations[1].displayTitle, 'Example Paper');
    });

    test('normalizes supported citation formats without deleting markers', () {
      final normalized = ChatCitationParser.normalizeMarkdown(
        'First 【1†Journal】. Second 【https://example.com】[2]. '
        'Third [3](https://example.org).',
      );

      expect(normalized, 'First [1]. Second [2]. Third [3].');
    });

    test('rejects unsafe citation schemes', () {
      final citations = ChatCitationParser.parse(
        markdown: 'Unsafe source [1].',
        statusHistory: const [
          ToolStatus(urls: ['javascript:alert(1)', 'file:///private/document']),
        ],
      );

      expect(citations, isEmpty);
    });

    test('preserves aligned passage locations through message persistence', () {
      final source = ChatSource.fromJson({
        'citation_id': 1,
        'source': {
          'name': 'Coupon data',
          'url': 'https://example.test/results.PDF?download=1',
          'file_id': 'coupon-data',
        },
        'document': ['Test setup.', '', 'Strength results.', 'Appendix.'],
        'metadata': [
          {'page_label': 'iv', 'page_index': 3, 'section': 'Test setup'},
          {'page_number': 50},
          {'page_number': 12, 'table_number': '2'},
          {'page_label': 'A-1'},
        ],
      });
      final savedReply = Message.fromJson(Message(
        role: 'assistant',
        content: 'Coupon results [1].',
        sources: [source],
      ).toJson());
      final citation =
          ChatCitationResolver([savedReply]).resolve(savedReply).single;
      expect(citation.fileId, 'coupon-data');
      expect(
          citation.excerpts, ['Test setup.', 'Strength results.', 'Appendix.']);
      final first = citation.locationForExcerpt(0)!;
      expect(first.page, 'iv');
      expect(first.section, 'Test setup');
      expect(first.destination(citation.uri).toString(),
          'https://example.test/results.PDF?download=1#page=4');
      final second = citation.locationForExcerpt(1)!;
      expect(second.table, '2');
      expect(second.destination(citation.uri)?.fragment, 'page=12');
      final appendix = citation.locationForExcerpt(2)!;
      expect(appendix.page, 'A-1');
      expect(appendix.destination(citation.uri), isNull);
    });

    test('retains located excerpts when later events omit metadata', () {
      final source = ChatSource.fromJson({
        'citation_id': 1,
        'source': {'name': 'Coupon data'},
        'document': [
          'The measurement.',
          'The other measurement.',
        ],
        'metadata': [
          {
            'location': {'url': 'https://example.test/coupons#test-1'}
          },
          {'passage_url': 'file:///private/invalid', 'page_number': 10},
        ],
      });
      const later = ChatSource(
        citationId: 1,
        name: 'Coupon data',
        excerpts: ['The other measurement.', 'The measurement.'],
      );
      final merged = ChatSource.merge([source], [later]).single;
      final citation = ChatCitationParser.parse(
        markdown: 'Coupon results [1].',
        sources: [merged],
      ).single;

      expect(citation.excerpts, source.excerpts);
      expect(citation.locationForExcerpt(1)?.page, '10');
      expect(citation.locationForExcerpt(1)?.destination(null), isNull);
      expect(citation.locationForExcerpt(0)?.destination(null),
          Uri.parse('https://example.test/coupons#test-1'));
    });

    test('keeps unpaired metadata from attaching to an unrelated excerpt', () {
      const withText = ChatSource(
        citationId: 1,
        sourceId: 'coupon-source',
        name: 'Coupon data',
        excerpt: 'Unlocated excerpt.',
      );
      final withLocation = ChatSource.fromJson({
        'citation_id': 1,
        'source': {'id': 'coupon-source', 'name': 'Coupon data'},
        'metadata': [
          {'file_id': 'first-file', 'page_number': 10},
        ],
      });
      final readBack = ChatSource.fromJson(
        ChatSource.merge([withText], [withLocation]).single.toJson(),
      );
      final citation = ChatCitationParser.parse(
        markdown: 'Coupon results [1].',
        sources: [readBack],
      ).single;

      expect(citation.fileId, isNull);
      expect(citation.locationForExcerpt(0), isNull);
      expect(citation.unpairedLocations.single.fileId, 'first-file');
      expect(citation.unpairedLocations.single.page, '10');
    });

    test('does not guess a source for missing explicit citation IDs', () {
      final citations = ChatCitationParser.parse(
        markdown: 'See [10] and [3].',
        sources: [
          ChatSource.fromJson({
            'citation_id': 3,
            'source': {'name': 'Classical%20Lamination%20Theory.pdf'},
            'document': ['CLT assumes each ply is orthotropic...'],
          }),
          ChatSource.fromJson({
            'source': {
              'name':
                  'Inertial and elastic properties of general composite beams',
            },
            'metadata': [
              {
                'bibliographic': {
                  'author_full_name': 'Wenbin Yu',
                  'title':
                      'Inertial and elastic properties of general composite beams',
                  'journal': 'Composite Structures',
                  'publication_year': '2025',
                },
              },
            ],
            'document': ['Beam properties depend on the cross section...'],
          }),
        ],
      );

      final byNumber = {
        for (final citation in citations) citation.number: citation,
      };

      expect(byNumber[3]?.displayTitle, 'Classical Lamination Theory.pdf');
      expect(
        byNumber[3]?.bibliographicText,
        contains('Classical Lamination Theory.pdf'),
      );
      expect(byNumber[10], isNull);
    });

    test('keeps array-index numbering for old unnumbered payloads', () {
      final citations = ChatCitationParser.parse(
        markdown: 'Layup [90]. Source [1].',
        sources: const [ChatSource(name: 'Legacy paper')],
      );

      expect(citations.single.number, 1);
      expect(citations.single.displayTitle, 'Legacy paper');
    });

    test('keeps duplicate numbers with different file IDs ambiguous', () {
      const attachment = ChatSource(
        citationId: 1,
        sourceId: 'uploaded-file',
        url: 'https://example.com/attachment',
      );
      const paper = ChatSource(
        citationId: 1,
        sourceId: 'paper-file',
        name: 'Paper',
        excerpts: ['Paper excerpt'],
      );
      final sources = ChatSource.merge([attachment], [paper]);
      expect(sources, [attachment, paper]);
      expect(
        ChatCitationParser.parse(markdown: 'Claim [1].', sources: sources),
        isEmpty,
      );
    });

    test('ignores numeric tokens and links inside code', () {
      const markdown = 'An array: `[2]`.\n\n'
          '```dart\n[3](https://example.com)\n```';
      final source = Message(
        role: 'assistant',
        content: 'A source [2].',
        sources: const [ChatSource(citationId: 2, name: 'Paper')],
      );
      final answer =
          Message(role: 'assistant', parentId: source.id, content: markdown);
      expect(ChatCitationResolver([source, answer]).resolve(answer), isEmpty);
      expect(ChatCitationParser.normalizeMarkdown(markdown), markdown);
    });
  });

  test(
      'uses the current source and only the unique sources on the parent chain',
      () {
    final first = Message(
      role: 'assistant',
      content: 'Old [1] and [2].',
      sources: const [
        ChatSource(citationId: 1, name: 'Old source'),
        ChatSource(citationId: 2, name: 'Ancestor source'),
      ],
    );
    final ask = Message(role: 'user', parentId: first.id);
    final followUp = Message(
      role: 'assistant',
      parentId: ask.id,
      content: 'Current [1], prior [2], elsewhere [3] and layup [90].',
      sources: const [ChatSource(citationId: 1, name: 'Current source')],
    );
    final sibling = Message(
      role: 'assistant',
      parentId: ask.id,
      content: 'Sibling [3].',
      sources: const [ChatSource(citationId: 3, name: 'Sibling source')],
    );
    final resolver = ChatCitationResolver([first, ask, sibling, followUp]);
    final sources = resolver.resolve(followUp);

    expect(sources.map((item) => item.number), [1, 2]);
    expect(sources.map((item) => item.displayTitle),
        ['Current source', 'Ancestor source']);
  });

  test('prefers the one cited legacy ancestor and suppresses ambiguous matches',
      () {
    final first = Message(
      role: 'assistant',
      content: 'First [4].',
      sources: const [
        ChatSource(
          citationId: 4,
          sourceId: 'same-manual',
          name: 'Manual',
          excerpt: 'First passage',
        ),
      ],
    );
    final later = Message(
      role: 'assistant',
      parentId: first.id,
      content: 'Second passage.',
      sources: const [
        ChatSource(
          citationId: 4,
          sourceId: 'same-manual',
          name: 'Manual',
          excerpt: 'Second passage',
        ),
      ],
    );
    final followUp = Message(
      role: 'assistant',
      parentId: later.id,
      content: 'Follow-up [4].',
    );
    final resolver = ChatCitationResolver([first, later, followUp]);
    expect(resolver.resolve(followUp).single.excerpts, ['First passage']);

    later.content = 'Second passage [4].';
    first.parentId = later.id; // Malformed links terminate the walk.
    expect(resolver.resolve(followUp), isEmpty);
  });

  testWidgets('tapping an inline citation shows the source card',
      (tester) async {
    final first = Message(
      role: 'assistant',
      content: 'Original result [5].',
      sources: const [
        ChatSource(
          citationId: 5,
          name: 'Composite Structures',
          bibliographicText:
              'Wenbin Yu. Inertial and elastic properties of general composite beams. '
              'Composite Structures, Elsevier, 2025. '
              'https://doi.org/10.1016/j.compstruct.2024.118690.',
          excerpts: ['Materials, by their nature, are anisotropic...'],
          url: 'https://doi.org/10.1016/j.compstruct.2024.118690',
        ),
      ],
    );
    final followUp = Message(
      role: 'assistant',
      parentId: first.id,
      content: 'A referenced result [5] for layup [90].',
    );
    final citations = ChatCitationResolver([first, followUp]).resolve(followUp);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AiMarkdownMessage(
            markdown: followUp.content,
            citations: citations,
          ),
        ),
      ),
    );

    expect(find.byType(ChatCitationBadge), findsOneWidget);
    expect(find.textContaining('for layup [90].', findRichText: true),
        findsOneWidget);
    await tester.tap(find.byType(ChatCitationBadge));
    await tester.pumpAndSettle();

    expect(find.text('Source [5]'), findsOneWidget);
    expect(find.text('CITATION'), findsOneWidget);
    expect(find.text('EXCERPT 1'), findsOneWidget);
    expect(find.text('Copy'), findsOneWidget);
    expect(find.textContaining('Wenbin Yu'), findsOneWidget);
    expect(
      find.textContaining('Materials, by their nature, are anisotropic'),
      findsOneWidget,
    );
    expect(find.text('Open source'), findsOneWidget);
  });

  testWidgets('a private citation displays its location and opens its passage',
      (tester) async {
    final useCase = _ReaderUseCase();
    sl.registerSingleton<ChatUseCase>(useCase);
    addTearDown(() => sl.unregister<ChatUseCase>());
    const markdown = 'Coupon results [1].';
    final citations = ChatCitationParser.parse(
      markdown: markdown,
      sources: [
        ChatSource.fromJson({
          'citation_id': 1,
          'source': {'file_id': 'unrelated-file', 'name': 'Coupon data'},
          'metadata': [
            {
              'file_id': 'coupon-data',
              'page_number': 4,
              'section': 'Coupon results',
              'table': 2,
              'row': 'Fabric A',
            },
          ],
          'document': ['The measured modulus was 134 GPa.'],
        }),
      ],
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AiMarkdownMessage(markdown: markdown, citations: citations),
      ),
    ));
    await tester.tap(find.byType(ChatCitationBadge));
    await tester.pumpAndSettle();
    expect(
        find.text('Page 4 · Section Coupon results · Table 2 · Row Fabric A'),
        findsOneWidget);
    await tester.tap(find.text('Open passage'));
    await tester.pumpAndSettle();

    expect(useCase.requestedFiles, ['coupon-data']);
    expect(find.text('Coupon data'), findsOneWidget);
    expect(
        find.byKey(const ValueKey('cited-document-passage')), findsOneWidget);
    expect(find.text('The measured modulus was 134 GPa.'), findsOneWidget);
  });
}
