import 'dart:typed_data';

import 'package:domain/chat/entities/message.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../util/export/markdown_pdf.dart';
import '../../../util/export/pdf_fonts.dart';
import 'chat_citation.dart';

/// Report an unavailable font instead of sharing a PDF with missing text.
class ChatExportFontUnavailable implements Exception {
  const ChatExportFontUnavailable();
}

typedef _Turn = ({
  bool isUser,
  String speaker,
  String body,
  String attachments,
  List<String> sources,
});

class _Labels {
  _Labels(String language)
      : chinese = language.startsWith('zh'),
        traditional = language == 'zh_HK' || language == 'zh-HK';

  final bool chinese;
  final bool traditional;

  String title(String title) {
    if (title.trim().isNotEmpty) return title.trim();
    return !chinese
        ? 'Conversation'
        : traditional
            ? '對話'
            : '对话';
  }

  String get user => chinese ? '你' : 'You';
  String get attachments => chinese ? '附件：' : 'Attachments: ';
  String get sources => !chinese
      ? 'Sources'
      : traditional
          ? '參考資料'
          : '参考资料';

  String dateLine(DateTime exportedAt) {
    final date = DateFormat('yyyy-MM-dd HH:mm').format(exportedAt);
    if (!chinese) return 'Exported from CompositesAI on $date';
    return traditional
        ? '從 CompositesAI 匯出於 $date'
        : '从 CompositesAI 导出于 $date';
  }
}

/// The same public transcript is used for copying, sharing and PDF rendering.
class ChatExport {
  const ChatExport._();

  static const String _assistantName = 'CompositesAI';
  static final _internal = RegExp(
    r'''<details\b[^>]*\btype\s*=\s*["'](?:tool_calls|reasoning)["'][^>]*>.*?(?:</details>|$)|<think>.*?(?:</think>|$)''',
    caseSensitive: false,
    dotAll: true,
  );

  static String content(Message message) => message.role == 'assistant'
      ? message.content.replaceAll(_internal, '')
      : message.content;

  static bool isVisible(Message message) =>
      (message.role == 'user' || message.role == 'assistant') &&
      (message.files.isNotEmpty || content(message).trim().isNotEmpty);

  static List<String> attachmentNames(Message message) => [
        for (final file in message.files) _fileName(file.name),
      ];

  static String _fileName(String raw) {
    final name = raw
        .split(RegExp('[?#]'))
        .first
        .split(RegExp(r'[/\\]'))
        .last
        .replaceAll(RegExp(r'[\r\n]'), ' ')
        .trim();
    return name.isEmpty ? 'file' : name;
  }

  static String _citationLine(ChatCitation citation, Set<String> uploadUrls) {
    final url = citation.uri?.toString();
    if (citation.fileId != null ||
        citation.location?.fileId != null ||
        uploadUrls.contains(url)) {
      final name = _fileName(citation.label ?? '');
      return '[${citation.number}] $name';
    }
    final title = citation.label ??
        citation.bibliographicText ??
        (url == null ? citation.excerpts.firstOrNull : null) ??
        citation.displayTitle;
    if (url == null || url == title) return '[${citation.number}] $title';
    return '[${citation.number}] $title — $url';
  }

  static List<_Turn> _turns(List<Message> messages, _Labels labels) {
    // Resolve public citations without consulting private status URLs or
    // tool-call markup. Do not mutate messages in the live conversation.
    final visible = messages.where(isVisible).map((message) {
      final body = content(message);
      if (body == message.content && message.statusHistory.isEmpty) {
        return message;
      }
      return Message.fromJson({
        'role': message.role,
        'id': message.id,
        'parentId': message.parentId,
        'content': body,
        'modelName': message.modelName,
      })
        ..sources = message.sources
        ..files = message.files;
    }).toList(growable: false);
    final uploadUrls = {
      for (final message in visible)
        for (final file in message.files) file.url,
    };
    final resolver = ChatCitationResolver(visible);
    return visible.map((message) {
      final isUser = message.role == 'user';
      final model = message.modelName.trim();
      final files = attachmentNames(message);
      return (
        isUser: isUser,
        speaker: isUser
            ? labels.user
            : model.isEmpty || model == _assistantName
                ? _assistantName
                : '$_assistantName · $model',
        body: ChatCitationParser.normalizeMarkdown(message.content).trim(),
        attachments: files.isEmpty
            ? ''
            : '${labels.attachments}${files.join(labels.chinese ? '、' : ', ')}',
        sources: [
          for (final citation in resolver.resolve(message))
            _citationLine(citation, uploadUrls),
        ],
      );
    }).toList();
  }

  static String toMarkdown({
    required String title,
    required List<Message> messages,
    DateTime? exportedAt,
    String language = 'en',
  }) =>
      toText(
        title: title,
        messages: messages,
        exportedAt: exportedAt,
        language: language,
        markdown: true,
      );

  static String toText({
    required String title,
    required List<Message> messages,
    DateTime? exportedAt,
    String language = 'en',
    bool markdown = false,
  }) {
    final labels = _Labels(language);
    final date = labels.dateLine(exportedAt ?? DateTime.now());
    final buffer = StringBuffer()
      ..writeln('${markdown ? '# ' : ''}${labels.title(title)}')
      ..writeln()
      ..writeln(markdown ? '_${date}_' : date);

    for (final turn in _turns(messages, labels)) {
      buffer.writeln();
      if (markdown) buffer.writeln('---\n');
      buffer.writeln(markdown ? '### ${turn.speaker}\n' : turn.speaker);
      if (turn.body.isNotEmpty) {
        buffer.writeln(markdown || turn.isUser
            ? turn.body
            : MarkdownPdf.plainText(turn.body));
      }
      if (turn.attachments.isNotEmpty) {
        buffer.writeln(markdown ? '\n_${turn.attachments}_' : turn.attachments);
      }
      if (turn.sources.isNotEmpty) {
        buffer
          ..writeln()
          ..writeln(markdown ? '**${labels.sources}**\n' : labels.sources);
        for (final line in turn.sources) {
          buffer.writeln(markdown ? '- $line' : line);
        }
      }
    }
    return buffer.toString();
  }

  static Future<Uint8List> toPdf({
    required String title,
    required List<Message> messages,
    DateTime? exportedAt,
    String language = 'en',
  }) =>
      toPdfDocuments(
        conversations: [(title: title, messages: messages)],
        exportedAt: exportedAt ?? DateTime.now(),
        language: language,
      );

  static Future<Uint8List> toPdfDocuments({
    required List<({String title, List<Message> messages})> conversations,
    required DateTime exportedAt,
    required String language,
  }) async {
    final labels = _Labels(language);
    final date = labels.dateLine(exportedAt);
    final sections = [
      for (final chat in conversations)
        (title: labels.title(chat.title), turns: _turns(chat.messages, labels)),
    ];
    final sample = [
      date,
      for (final section in sections) ...[
        section.title,
        for (final turn in section.turns) ...[
          turn.speaker,
          turn.body,
          turn.attachments,
          ...turn.sources,
        ],
      ],
    ].firstWhere(PdfFonts.containsCjk, orElse: () => '');
    final fonts = await PdfFonts.load(sampleText: sample);
    if (sample.isNotEmpty && fonts.fallback.isEmpty) {
      throw const ChatExportFontUnavailable();
    }
    final markdown = MarkdownPdf(fonts);
    final document = pw.Document(
      title: sections.length == 1 ? sections.single.title : _assistantName,
      author: _assistantName,
      creator: _assistantName,
      theme: fonts.theme,
    );

    for (final section in sections) {
      document.addPage(
        pw.MultiPage(
          // The package limits a single spanning widget to 20 pages by
          // default, which is easy to exceed with pasted logs or code.
          maxPages: 256,
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.fromLTRB(48, 48, 48, 40),
          footer: (context) => pw.Padding(
            padding: const pw.EdgeInsets.only(top: 10),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  _assistantName,
                  style:
                      const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
                ),
                pw.Text(
                  '${context.pageNumber} / ${context.pagesCount}',
                  style:
                      const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
                ),
              ],
            ),
          ),
          build: (context) => [
            pw.Text(
              section.title,
              overflow: pw.TextOverflow.span,
              style: pw.TextStyle(font: fonts.bold, fontSize: 18),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              date,
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
            ),
            pw.SizedBox(height: 12),
            for (final turn in section.turns)
              ..._messageWidgets(turn, markdown, labels),
          ],
        ),
      );
    }
    return document.save();
  }

  static List<pw.Widget> _messageWidgets(
    _Turn turn,
    MarkdownPdf markdown,
    _Labels labels,
  ) {
    return [
      pw.NewPage(freeSpace: 60),
      pw.Container(
        margin: const pw.EdgeInsets.only(top: 10, bottom: 4),
        padding: const pw.EdgeInsets.only(bottom: 2),
        decoration: const pw.BoxDecoration(
          border: pw.Border(
            bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5),
          ),
        ),
        child: pw.Text(
          turn.speaker,
          style: pw.TextStyle(
            font: markdown.fonts.bold,
            fontSize: 10,
            color: turn.isUser ? PdfColors.blueGrey700 : PdfColors.teal800,
          ),
        ),
      ),
      if (turn.isUser && turn.body.isNotEmpty)
        if (MarkdownPdf.fitsInBox(turn.body))
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(8),
            margin: const pw.EdgeInsets.only(bottom: 4),
            decoration: const pw.BoxDecoration(
              color: PdfColors.blueGrey50,
              borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
            ),
            child: pw.Text(turn.body),
          )
        else
          pw.Text(turn.body, overflow: pw.TextOverflow.span)
      else if (!turn.isUser)
        ...markdown.build(turn.body),
      if (turn.attachments.isNotEmpty)
        pw.Text(
          turn.attachments,
          overflow: pw.TextOverflow.span,
          style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
        ),
      if (turn.sources.isNotEmpty) ...[
        pw.SizedBox(height: 4),
        pw.Text(
          labels.sources,
          style: pw.TextStyle(font: markdown.fonts.bold, fontSize: 9),
        ),
        for (final line in turn.sources)
          pw.Text(
            line,
            overflow: pw.TextOverflow.span,
            style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
          ),
      ],
    ];
  }
}
