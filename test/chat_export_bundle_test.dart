import 'dart:convert';

import 'package:domain/chat/entities/chat.dart';
import 'package:domain/chat/entities/chat_file.dart';
import 'package:domain/chat/entities/chat_history.dart';
import 'package:domain/chat/entities/chat_source.dart';
import 'package:domain/chat/entities/chat_stream_event.dart';
import 'package:domain/chat/entities/message.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftcomp/presentation/chat/model/chat_export_bundle.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final exportedAt = DateTime.utc(2026, 9, 24, 10, 30);
  final chat = Chat(
    id: 'first',
    title: 'Strength',
    createdAt: 111,
    updatedAt: 222,
    folderId: 'materials',
  );
  final system = Message(role: 'system', content: 'secret system prompt');
  final question = Message(
    role: 'user',
    parentId: system.id,
    files: const [
      ChatFile(
        id: 'secret file id',
        name: r'C:\secret\sample.pdf',
        url: 'https://secret.test/file?token=abc',
        file: {'authorization': 'secret bearer token'},
      ),
    ],
  );
  final alternate = Message(
    role: 'assistant',
    parentId: question.id,
    content: 'Inactive variant',
  );
  final tool = Message(
    role: 'tool',
    parentId: question.id,
    content: 'secret tool',
  );
  final answer = Message(
    role: 'assistant',
    parentId: tool.id,
    content: '<details type="tool_calls">secret details</details>'
        '<think>secret reasoning</think>σ = 42 MPa',
    statusHistory: const [
      ToolStatus(hidden: true, urls: ['https://secret.test/status']),
    ],
  )
    ..timestamp = 333
    ..feedbackComment = 'secret comment'
    ..feedbackId = 'secret feedback';
  final placeholder = Message(role: 'assistant', parentId: answer.id);
  question.childrenIds = [alternate.id, tool.id];
  final entry = ChatExportEntry(
    chat: chat,
    history: ChatHistory(
      messages: [system, question, tool, answer, alternate, placeholder],
      currentId: placeholder.id,
      preferredChildren: {question.id: tool.id, tool.id: answer.id},
    ),
    folder: 'Experiments',
    labels: const ['Engineering'],
    pinned: true,
    favorite: true,
    archived: true,
  );
  final other = ChatExportEntry(
    chat: Chat(id: 'second', title: 'Density'),
    history: ChatHistory.linear([
      Message(role: 'user', content: 'Next question'),
      Message(
        role: 'assistant',
        content: 'Another answer [1]',
        sources: const [
          ChatSource(
              citationId: 1, name: 'Handbook', url: 'https://example.org'),
        ],
      ),
    ]),
  );
  final bundle = ChatExportBundle([entry, other], exportedAt: exportedAt);

  test('Markdown and text share only the active branch and public references',
      () async {
    expect(entry.activeCount, 2);
    expect(entry.backupCount, 3);
    for (final format in [ChatExportFormat.markdown, ChatExportFormat.text]) {
      final body = bundle.text(format);
      expect(utf8.decode(await bundle.build(format)), body);
      expect(body.indexOf('Strength'), lessThan(body.indexOf('Density')));
      expect(body, contains('Attachments: sample.pdf'));
      expect(body, contains('σ = 42 MPa'));
      expect(body, contains('[1] Handbook — https://example.org'));
      expect(body, isNot(contains('Inactive variant')));
      expect(body, isNot(contains('secret')));
      expect(body, isNot(contains('Experiments')));
      expect(body, isNot(contains('Engineering')));
    }
    expect(bundle.text(ChatExportFormat.markdown), contains('### You'));
    expect(bundle.text(ChatExportFormat.text), isNot(contains('###')));
    expect(() => bundle.text(ChatExportFormat.pdf), throwsArgumentError);
  });

  test('JSON retains public branches and organization without private payloads',
      () async {
    final body = utf8.decode(await bundle.build(ChatExportFormat.json));
    expect(body, isNot(contains('secret')));
    expect(body, isNot(contains('https://')));
    expect(body, isNot(contains(tool.id)));
    expect(body, isNot(contains(system.id)));
    expect(body, isNot(contains(placeholder.id)));
    final backup = jsonDecode(body);
    expect(backup['version'], 1);
    expect(backup['exportedAt'], exportedAt.toIso8601String());
    expect(backup['chats'], hasLength(2));
    final first = backup['chats'].first;
    expect(first['id'], 'first');
    expect(first['createdAt'], 111);
    expect(first['updatedAt'], 222);
    expect(first['folderId'], 'materials');
    expect(first['folder'], 'Experiments');
    expect(first['labels'], ['Engineering']);
    expect(first['pinned'], isTrue);
    expect(first['archived'], isTrue);
    expect(first['favorite'], isTrue);
    final history = first['history'];
    expect(history['currentId'], answer.id);
    expect(history['activePath'], [question.id, answer.id]);
    expect(history['preferredChildren'], {question.id: answer.id});
    final messages = history['messages'];
    expect(messages, hasLength(entry.backupCount));
    expect(messages[question.id]['parentId'], isNull);
    expect(messages[question.id]['attachments'], ['sample.pdf']);
    expect(messages[question.id]['childrenIds'], [alternate.id, answer.id]);
    expect(messages[answer.id]['parentId'], question.id);
    expect(messages[answer.id]['content'], 'σ = 42 MPa');
    expect(messages[answer.id]['timestamp'], 333);
    expect(messages[alternate.id]['content'], 'Inactive variant');
    expect(answer.parentId, tool.id);
    expect(answer.content, contains('secret'));
    expect(question.childrenIds, [alternate.id, tool.id]);
  });

  test('large batch encoding matches the reviewed transcript and backup',
      () async {
    final batch = ChatExportBundle([
      for (var i = 0; i < 22; i++)
        ChatExportEntry(
            chat: Chat(id: 'id-$i', title: '标题 $i'), history: entry.history),
    ],
        exportedAt: exportedAt,
        language: 'zh',
        scope: ChatBackupScope.activeHistory);
    for (final format in [ChatExportFormat.markdown, ChatExportFormat.json]) {
      expect(utf8.decode(await batch.build(format)), batch.text(format));
    }
  });

  test('file citations use only names, even with direct or signed URLs', () {
    final source = Message(
      role: 'assistant',
      content: 'See [1] and [2].',
      sources: [
        const ChatSource(
          citationId: 1,
          fileId: 'secret id',
          name: 'private/path/reference.pdf',
          url: 'https://secret.test/link?token=abc',
          excerpt: 'secret file contents',
        ),
        ChatSource(
          citationId: 2,
          name: 'sample.pdf',
          url: question.files.first.url,
        ),
      ],
    );
    final testEntry = ChatExportEntry(
      chat: chat,
      history: ChatHistory.linear([
        Message(role: 'user', files: question.files),
        source,
      ]),
    );
    final text = ChatExportBundle([testEntry]).text(ChatExportFormat.text);
    expect(text, contains('[1] reference.pdf'));
    expect(text, contains('[2] sample.pdf'));
    expect(text, isNot(contains('secret')));
    expect(text, isNot(contains('private/path')));
  });

  test('plain text keeps examples, equations and link destinations', () {
    final example = ChatExportEntry(
      chat: chat,
      history: ChatHistory.linear([
        Message(role: 'user', content: 'What is **Markdown**?'),
        Message(
          role: 'assistant',
          content: '## Heading\n**Bold** and [docs](https://example.org)\n'
              r'$x^2$'
              '\n```text\n**literal**\n```',
        ),
      ]),
    );
    final text = ChatExportBundle([example]).text(ChatExportFormat.text);
    expect(text, contains('What is **Markdown**?'));
    expect(text, contains('\nHeading\nBold and docs (https://example.org)'));
    expect(text, contains(r'$x^2$' '\n**literal**'));
  });

  test('both Chinese variants translate headings, attachments, and speakers',
      () {
    final simplified = ChatExportBundle([entry, other], language: 'zh')
        .text(ChatExportFormat.markdown);
    expect(simplified, contains('导出于'));
    expect(simplified, contains('### 你'));
    expect(simplified, contains('附件：sample.pdf'));
    expect(simplified, contains('**参考资料**'));
    final traditional = ChatExportBundle([entry, other], language: 'zh_HK')
        .text(ChatExportFormat.text);
    expect(traditional, contains('匯出於'));
    expect(traditional, contains('參考資料'));
  });

  test('a combined PDF starts each conversation on its own page', () async {
    final bytes = await bundle.build(ChatExportFormat.pdf);
    final pdf = latin1.decode(bytes);
    expect(pdf, startsWith('%PDF-'));
    expect(RegExp(r'/Type\s*/Page\b').allMatches(pdf), hasLength(2));
  });

  test('large turns, code blocks and tables paginate in PDF', () async {
    final large = ChatExportEntry(
      chat: chat,
      history: ChatHistory.linear([
        Message(role: 'user', content: 'Long question.\n' * 1200),
        Message(role: 'assistant', content: 'Long paragraph. ' * 800),
        Message(role: 'assistant', content: '```\n${'line\n' * 160}```'),
        Message(
            role: 'assistant',
            content: '| x | y |\n|---|---|\n${'| 1 | 2 |\n' * 100}'),
      ]),
    );
    final bytes = await ChatExportBundle([large]).build(ChatExportFormat.pdf);
    final pages = RegExp(r'/Type\s*/Page\b').allMatches(latin1.decode(bytes));
    expect(pages.length, greaterThan(20));
  });

  test('offline CJK heading fails explicitly even with an ASCII transcript',
      () async {
    await expectLater(
      ChatExportBundle([other], language: 'zh_HK').build(ChatExportFormat.pdf),
      throwsA(isA<ChatExportFontUnavailable>()),
    );
  });
}
