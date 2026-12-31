import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transcript/data/database/database.dart';
import 'package:transcript/features/export/logic/file_exporter.dart';
import 'package:transcript/features/export/logic/transcript_file.dart';

Segment line(int start, int end, String text) => Segment(
  id: start,
  recordingId: 1,
  startMs: start,
  endMs: end,
  content: text,
);

void main() {
  final lines = [
    line(0, 1500, ' नमस्ते <दुनिया> & all '),
    line(3723004, 3723004, 'one\n\n two\u0001'),
  ];

  test('text', () {
    final file = TranscriptFile(ExportFormat.txt, 'a.mp3', [lines.first]);
    expect(utf8.decode(file.bytes), 'नमस्ते <दुनिया> & all');
  });

  test('subtitles', () {
    final file = TranscriptFile(ExportFormat.srt, 'a', lines);
    expect(
      utf8.decode(file.bytes),
      '1\n00:00:00,000 --> 00:00:01,500\nनमस्ते <दुनिया> & all\n\n'
      '2\n01:02:03,004 --> 01:02:03,005\none\ntwo\u0001\n\n',
    );
  });

  test('Word', () {
    final file = TranscriptFile(ExportFormat.docx, 'शीर्षक & <1>', lines);
    final archive = ZipDecoder().decodeBytes(file.bytes);
    final document = utf8.decode(
      archive.findFile('word/document.xml')!.content,
    );
    expect(document, contains('नमस्ते &lt;दुनिया&gt; &amp; all'));
    expect(document, contains('शीर्षक &amp; &lt;1&gt;'));
    expect(document, contains('1:02:03'));
    expect(document, isNot(contains('\u0001')));
    // Lets the file be opened with a real word processor.
    if (Platform.environment['EXPORT_FOLDER'] case final folder?) {
      for (final format in ExportFormat.values) {
        final sample = TranscriptFile(format, 'sample', lines);
        File('$folder/${sample.name}').writeAsBytesSync(sample.bytes);
      }
    }
  });

  test('file names are allowed on every device', () {
    String name(String title) =>
        TranscriptFile(ExportFormat.txt, title, lines).name;
    expect(
      name('Recording Dec 31, 2026 9:05 AM'),
      'Recording Dec 31, 2026 9-05 AM.txt',
    );
    expect(name('../a/b?.MP3'), '-a-b-.txt');
    expect(name('CON'), '_CON.txt');
    expect(name(' .mp3'), 'transcript.txt');
    expect(utf8.encode(name('क' * 300)).length, lessThan(255));
  });

  test('a missing extension is added without replacing a file', () {
    final folder = Directory.systemTemp.createTempSync('export');
    addTearDown(() => folder.deleteSync(recursive: true));
    final path = '${folder.path}/notes';
    expect(withExtension('$path.TXT', 'txt'), '$path.TXT');
    expect(withExtension(path, 'txt'), '$path.txt');
    File('$path.txt').createSync();
    expect(withExtension(path, 'txt'), '$path (2).txt');
  });
}
