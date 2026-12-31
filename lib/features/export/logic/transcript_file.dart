import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../../app/format.dart';
import '../../../data/database/database.dart';

enum ExportFormat {
  txt('txt', 'text/plain'),
  srt('srt', 'application/x-subrip'),
  docx(
    'docx',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  );

  const ExportFormat(this.extension, this.mimeType);

  final String extension;
  final String mimeType;
}

/// A transcript ready to be saved or shared.
class TranscriptFile {
  TranscriptFile(this.format, String title, List<Segment> lines)
    : name = '${_fileName(title)}.${format.extension}',
      bytes = switch (format) {
        ExportFormat.txt => utf8.encode(plainText(lines)),
        ExportFormat.srt => utf8.encode(_subtitles(lines)),
        ExportFormat.docx => _word(title, lines),
      };

  final ExportFormat format;
  final String name;
  final Uint8List bytes;
}

String plainText(List<Segment> lines) =>
    lines.map((line) => line.content.trim()).join('\n');

/// Removes what Windows or Android do not allow in file names.
String _fileName(String title) {
  final cleaned = title
      .replaceFirst(RegExp(r'\.(mp3|m4a|wav)$', caseSensitive: false), '')
      .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '-');
  // Hindi letters take 3 bytes each and Android allows 255.
  final short = String.fromCharCodes(cleaned.runes.take(60))
      .replaceAll(RegExp(r'^[. ]+|[. ]+$'), '');
  final reserved = RegExp(
    r'^(con|prn|aux|nul|com\d|lpt\d)(\.|$)',
    caseSensitive: false,
  );
  if (short.isEmpty) return 'transcript';
  return reserved.hasMatch(short) ? '_$short' : short;
}

String _subtitles(List<Segment> lines) {
  String time(int ms) {
    String pad(int value, [int width = 2]) => '$value'.padLeft(width, '0');
    return '${pad(ms ~/ 3600000)}:${pad(ms ~/ 60000 % 60)}:'
        '${pad(ms ~/ 1000 % 60)},${pad(ms % 1000, 3)}';
  }

  final text = StringBuffer();
  for (final (index, line) in lines.indexed) {
    // An empty line would end the subtitle early.
    final content = line.content.trim().replaceAll(RegExp(r'\s*\n\s*'), '\n');
    text.write(
      '${index + 1}\n'
      '${time(line.startMs)} --> ${time(max(line.endMs, line.startMs + 1))}\n'
      '$content\n\n',
    );
  }
  return text.toString();
}

/// The smallest document Word accepts: a title, then one paragraph per line.
Uint8List _word(String title, List<Segment> lines) {
  const main = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
  const package = 'http://schemas.openxmlformats.org/package/2006';
  const office =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  const declaration = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';

  String run(String text, {String style = ''}) {
    final escaped = const HtmlEscape(HtmlEscapeMode.element)
        // Control characters make Word refuse the whole file.
        .convert(text.replaceAll(RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f]'), ''))
        .replaceAll('\n', '</w:t><w:br/><w:t xml:space="preserve">');
    return '<w:r><w:rPr>$style</w:rPr>'
        '<w:t xml:space="preserve">$escaped</w:t></w:r>';
  }

  final body = StringBuffer(
    '<w:p>${run(title, style: '<w:b/><w:bCs/><w:sz w:val="32"/>'
        '<w:szCs w:val="32"/>')}</w:p>',
  );
  for (final line in lines) {
    final time = formatTimestamp(Duration(milliseconds: line.startMs));
    body.write(
      '<w:p>${run('$time  ', style: '<w:color w:val="808080"/>')}'
      '${run(line.content.trim())}</w:p>',
    );
  }

  final files = {
    '[Content_Types].xml':
        '$declaration<Types xmlns="$package/content-types">'
        '<Default Extension="rels" ContentType='
        '"application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Override PartName="/word/document.xml" ContentType="application/vnd'
        '.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
        '<Override PartName="/word/styles.xml" ContentType="application/vnd'
        '.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
        '</Types>',
    '_rels/.rels':
        '$declaration<Relationships xmlns="$package/relationships">'
        '<Relationship Id="rId1" Type="$office/officeDocument" '
        'Target="word/document.xml"/></Relationships>',
    'word/_rels/document.xml.rels':
        '$declaration<Relationships xmlns="$package/relationships">'
        '<Relationship Id="rId1" Type="$office/styles" '
        'Target="styles.xml"/></Relationships>',
    // "cs" is the font Word uses for Hindi.
    'word/styles.xml':
        '$declaration<w:styles xmlns:w="$main"><w:docDefaults><w:rPrDefault>'
        '<w:rPr><w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" '
        'w:cs="Nirmala UI"/><w:sz w:val="22"/><w:szCs w:val="22"/>'
        '<w:lang w:val="en-IN" w:bidi="hi-IN"/></w:rPr></w:rPrDefault>'
        '<w:pPrDefault><w:pPr><w:spacing w:after="120"/></w:pPr>'
        '</w:pPrDefault></w:docDefaults></w:styles>',
    'word/document.xml':
        '$declaration<w:document xmlns:w="$main"><w:body>$body'
        '</w:body></w:document>',
  };
  final archive = Archive();
  for (final MapEntry(:key, :value) in files.entries) {
    archive.addFile(ArchiveFile.bytes(key, utf8.encode(value)));
  }
  return ZipEncoder().encodeBytes(archive);
}
