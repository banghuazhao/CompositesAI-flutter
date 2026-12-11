import 'package:domain/chat/entities/chat_source.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftcomp/presentation/chat/model/chat_citation.dart';
import 'package:swiftcomp/presentation/chat/model/chat_passage_draft.dart';

void main() {
  test('explicit revisions survive round-trip at the correct source scope', () {
    final source = ChatSource.fromJson({
      'citation_id': 2,
      'source': {
        'file_id': 'coupon-file',
        'name': 'Coupon results',
        'document_revision': ' Rev B ',
      },
      'document': ['First passage.', 'Second passage.', 'Other file.'],
      'metadata': [
        {'file_id': 'coupon-file', 'page_number': 4},
        {
          'file_id': 'coupon-file',
          'document_version': 7,
          'location': {'revision': 'Rev Q'},
        },
        {
          'file_id': 'other-file',
          'page_number': 3,
          'file_name': 'Other%20coupon%20data.pdf',
        },
      ],
    });
    final message = Message.fromJson(Message(
      role: 'assistant',
      content: 'See [2].',
      sources: [source],
    ).toJson());
    final citation = ChatCitationResolver([message]).resolve(message).single;

    expect(citation.location?.revision, 'Rev B');
    expect(citation.locationForExcerpt(0)?.revision, isNull);
    expect(
        citation.revisionForLocation(citation.locationForExcerpt(0)), 'Rev B');
    expect(citation.locationForExcerpt(1)?.revision, 'Rev Q');
    expect(
        citation.revisionForLocation(citation.locationForExcerpt(2)), isNull);
    final otherVersion = ChatPassage.fromDocument(
      citation: citation,
      excerpt: 'Other file.',
      location: citation.locationForExcerpt(2),
      selectedRevision: '4',
    );
    expect(otherVersion.sourceTitle, 'Other coupon data.pdf');
    expect(otherVersion.location, isNull);
  });

  test('keeps a known revision when another source event omits it', () {
    final first = ChatSource.fromJson({
      'citation_id': 2,
      'source': {'file_id': 'coupon-file', 'name': 'Coupon results'},
      'document': ['Passage.'],
      'metadata': [
        {'page_number': 4, 'document_version': 0},
      ],
    });
    final repeated = ChatSource.fromJson({
      'citation_id': 2,
      'source': {'file_id': 'coupon-file', 'name': 'Coupon results'},
      'document': ['Passage.'],
      'metadata': [
        {'page_number': 4},
      ],
    });
    final merged = ChatSource.merge([first], [repeated]).single;

    expect(merged.passageTexts, ['Passage.']);
    expect(merged.excerptLocations.single?.revision, '0');
  });

  test('keeps separate revision locations for repeated text', () {
    const source = ChatSource(
      sourceId: 'coupon-file',
      excerpts: ['Passage.'],
      excerptLocations: [ChatSourceLocation(revision: 'A', page: '4')],
    );
    const newRevision = ChatSource(
      sourceId: 'coupon-file',
      excerpts: ['Passage.'],
      excerptLocations: [ChatSourceLocation(revision: 'B', page: '4')],
    );
    final merged = ChatSource.merge([source], [newRevision]).single;
    expect(merged.excerptLocations.map((location) => location?.revision),
        unorderedEquals(['A', 'B']));
  });

  test('keeps the exact quote and URL tied to the shown revision', () {
    const quote = 'First line.\n  Second line.';
    const location = ChatSourceLocation(
      revision: 'Rev B',
      pdfPage: 4,
      page: '4',
      section: 'Measurements',
    );
    final citation = ChatCitation(
      number: 1,
      label: 'Coupon data sheet',
      uri: Uri.parse('https://example.test/data.pdf'),
      location: location,
    );
    final cited = ChatPassage(citation: citation, excerpt: quote);
    final archived = ChatPassage.fromDocument(
      citation: citation,
      excerpt: quote,
      location: location,
      selectedRevision: ' Rev A ',
    );
    final sameRevision = ChatPassage.fromDocument(
      citation: citation,
      excerpt: quote,
      location: location,
      selectedRevision: 'Rev B',
    );
    final unknownRevision = ChatPassage.fromDocument(
      citation: citation,
      excerpt: quote,
      location: location,
    );

    expect(cited.excerpt, quote);
    expect(cited.sourceTitle, 'Coupon data sheet');
    expect(cited.revision, 'Rev B');
    expect(cited.sourceUri?.fragment, 'page=4');
    expect(archived.revision, 'Rev A');
    expect(archived.sourceUri, isNull);
    expect(archived.location, isNull);
    expect(sameRevision.location?.page, '4');
    expect(sameRevision.sourceUri, cited.sourceUri);
    expect(unknownRevision.revision, isNull);
    expect(unknownRevision.sourceUri, isNull);
    expect(unknownRevision.location, isNull);
  });

  test('uses a different excerpt URL without inheriting the source revision',
      () {
    const sourceLocation = ChatSourceLocation(revision: 'Rev B');
    final excerptLocation = ChatSourceLocation(
      baseUri: Uri.parse('https://example.test/other.pdf'),
      pdfPage: 8,
    );
    final citation = ChatCitation(
      number: 1,
      label: 'Main data sheet',
      uri: Uri.parse('https://example.test/data.pdf'),
      location: sourceLocation,
    );
    final passage = ChatPassage(
      citation: citation,
      excerpt: 'Other document.',
      location: excerptLocation,
    );

    expect(passage.revision, isNull);
    expect(passage.sourceTitle, 'example.test');
    expect(
        passage.sourceUri.toString(), 'https://example.test/other.pdf#page=8');
  });
}
