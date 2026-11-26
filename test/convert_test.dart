import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:publishare/features/convert/converter.dart';
import 'package:publishare/features/convert/docx_to_pdf.dart';
import 'package:publishare/features/convert/pdf_text/pdf_text_model.dart';
import 'package:publishare/features/convert/pdf_to_docx.dart';
import 'package:xml/xml.dart';

const _w =
    'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
    'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
    'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"';

/// A .docx shaped like one saved by Word: styles with docDefaults and
/// basedOn chains, a Symbol-font bullet list, a numbered list, a table with
/// a merged header cell, a hyperlink, an image and a page break.
Uint8List _sampleDocx() {
  final png = img.encodePng(img.Image(width: 40, height: 20));

  String para(String text, {String? style, String rPr = ''}) =>
      '<w:p>${style != null ? '<w:pPr><w:pStyle w:val="$style"/></w:pPr>' : ''}'
      '<w:r>${rPr.isEmpty ? '' : '<w:rPr>$rPr</w:rPr>'}'
      '<w:t xml:space="preserve">$text</w:t></w:r></w:p>';

  String listItem(String text, int numId) =>
      '<w:p><w:pPr><w:pStyle w:val="ListParagraph"/><w:numPr>'
      '<w:ilvl w:val="0"/><w:numId w:val="$numId"/></w:numPr></w:pPr>'
      '<w:r><w:t>$text</w:t></w:r></w:p>';

  String cell(String text, {int span = 1}) =>
      '<w:tc><w:tcPr>${span > 1 ? '<w:gridSpan w:val="$span"/>' : ''}'
      '<w:shd w:val="clear" w:fill="${span > 1 ? 'D9E2F3' : 'auto'}"/></w:tcPr>'
      '${para(text)}</w:tc>';

  final document =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:document $_w><w:body>'
      '${para('Quarterly Report', style: 'Title')}'
      '${para('Overview', style: 'Heading1')}'
      '<w:p><w:pPr><w:jc w:val="both"/></w:pPr>'
      '<w:r><w:t xml:space="preserve">This is </w:t></w:r>'
      '<w:r><w:rPr><w:b/></w:rPr><w:t>bold</w:t></w:r>'
      '<w:r><w:t xml:space="preserve">, </w:t></w:r>'
      '<w:r><w:rPr><w:i/><w:color w:val="C00000"/></w:rPr><w:t>red italic</w:t></w:r>'
      '<w:r><w:t xml:space="preserve"> and </w:t></w:r>'
      '<w:r><w:rPr><w:u w:val="single"/><w:highlight w:val="yellow"/></w:rPr>'
      '<w:t>highlighted</w:t></w:r>'
      '<w:r><w:t xml:space="preserve"> text with “smart quotes” – dashes – and café.</w:t></w:r>'
      '<w:hyperlink r:id="rId9"><w:r><w:rPr><w:rStyle w:val="Hyperlink"/></w:rPr>'
      '<w:t xml:space="preserve"> A link.</w:t></w:r></w:hyperlink></w:p>'
      '${listItem('First bullet', 1)}${listItem('Second bullet', 1)}'
      '${listItem('Step one', 2)}${listItem('Step two', 2)}'
      '<w:tbl><w:tblPr><w:tblStyle w:val="TableGrid"/></w:tblPr>'
      '<w:tblGrid><w:gridCol w:w="3000"/><w:gridCol w:w="3000"/></w:tblGrid>'
      '<w:tr>${cell('Merged header', span: 2)}</w:tr>'
      '<w:tr>${cell('Left')}${cell('Right')}</w:tr>'
      '</w:tbl>'
      '<w:p><w:r><w:drawing><wp:inline><wp:extent cx="1905000" cy="952500"/>'
      '<a:graphic><a:graphicData><pic:pic><pic:blipFill>'
      '<a:blip r:embed="rId5"/></pic:blipFill></pic:pic></a:graphicData>'
      '</a:graphic></wp:inline></w:drawing></w:r></w:p>'
      '<w:p><w:r><w:br w:type="page"/></w:r></w:p>'
      '${para('Second page', style: 'Heading2')}'
      '${List.generate(60, (i) => para('Filler paragraph number $i to force several pages of text in the output document.')).join()}'
      '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
      '<w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440"/>'
      '</w:sectPr></w:body></w:document>';

  const styles =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:styles $_w>'
      '<w:docDefaults><w:rPrDefault><w:rPr><w:sz w:val="22"/></w:rPr></w:rPrDefault>'
      '<w:pPrDefault><w:pPr><w:spacing w:after="160" w:line="259" w:lineRule="auto"/>'
      '</w:pPr></w:pPrDefault></w:docDefaults>'
      '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style>'
      '<w:style w:type="paragraph" w:styleId="Heading1"><w:basedOn w:val="Normal"/>'
      '<w:rPr><w:color w:val="2F5496"/><w:sz w:val="32"/></w:rPr></w:style>'
      '<w:style w:type="paragraph" w:styleId="Heading2"><w:basedOn w:val="Heading1"/>'
      '<w:rPr><w:sz w:val="26"/></w:rPr></w:style>'
      '<w:style w:type="paragraph" w:styleId="Title"><w:basedOn w:val="Normal"/>'
      '<w:rPr><w:sz w:val="56"/></w:rPr></w:style>'
      '<w:style w:type="paragraph" w:styleId="ListParagraph"><w:basedOn w:val="Normal"/>'
      '<w:pPr><w:ind w:left="720"/></w:pPr></w:style>'
      '<w:style w:type="character" w:styleId="Hyperlink">'
      '<w:rPr><w:color w:val="0563C1"/><w:u w:val="single"/></w:rPr></w:style>'
      '</w:styles>';

  const numbering =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:numbering $_w>'
      '<w:abstractNum w:abstractNumId="0"><w:lvl w:ilvl="0"><w:start w:val="1"/>'
      '<w:numFmt w:val="bullet"/><w:lvlText w:val=""/>'
      '<w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr></w:lvl></w:abstractNum>'
      '<w:abstractNum w:abstractNumId="1"><w:lvl w:ilvl="0"><w:start w:val="1"/>'
      '<w:numFmt w:val="decimal"/><w:lvlText w:val="%1."/></w:lvl></w:abstractNum>'
      '<w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>'
      '<w:num w:numId="2"><w:abstractNumId w:val="1"/></w:num>'
      '</w:numbering>';

  const rels =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId5" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/image1.png"/>'
      '<Relationship Id="rId9" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink" Target="https://example.com" TargetMode="External"/>'
      '</Relationships>';

  final zip = Archive()
    ..addFile(ArchiveFile.string('word/document.xml', document))
    ..addFile(ArchiveFile.string('word/styles.xml', styles))
    ..addFile(ArchiveFile.string('word/numbering.xml', numbering))
    ..addFile(ArchiveFile.string('word/_rels/document.xml.rels', rels))
    ..addFile(ArchiveFile.bytes('word/media/image1.png', png));
  return ZipEncoder().encodeBytes(zip);
}

int _pageCount(Uint8List pdf) =>
    RegExp(r'/Type\s*/Page[^s]').allMatches(latin1.decode(pdf)).length;

PdfTextRun _run(
  String text,
  double x,
  double baseline, {
  double size = 11,
  bool bold = false,
}) => PdfTextRun(
  text: text,
  x: x,
  baseline: baseline,
  width: text.length * size * 0.5,
  size: size,
  bold: bold,
  italic: false,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final outDir = Directory('build/test_output')..createSync(recursive: true);

  test('Word → PDF converts a realistic document', () async {
    final pdf = await convertDocxToPdf(_sampleDocx());
    File('${outDir.path}/sample.pdf').writeAsBytesSync(pdf);

    expect(latin1.decode(pdf.sublist(0, 5)), '%PDF-');
    // Page break + 60 filler paragraphs → more than two pages.
    expect(_pageCount(pdf), greaterThanOrEqualTo(3));
    // The PNG and the embedded Noto Sans fonts are in the file.
    final raw = latin1.decode(pdf);
    expect(raw, matches(RegExp(r'/Subtype\s*/Image')));
    expect(raw, contains('NotoSans'));
  });

  test('Word → PDF rejects non-docx files with a clear message', () async {
    await expectLater(
      convertFile('old.doc', Uint8List.fromList([1, 2, 3])),
      throwsA(
        isA<ConversionException>().having(
          (e) => e.message,
          'message',
          contains('.doc'),
        ),
      ),
    );
    await expectLater(
      convertDocxToPdf(Uint8List.fromList(utf8.encode('not a zip'))),
      throwsA(isA<ConversionException>()),
    );
  });

  test('PDF → Word rebuilds paragraphs, headings and lists', () async {
    final page = PdfPageText(612, 792, [
      _run('Annual Summary', 200, 80, size: 24, bold: true),
      _run('Introduction', 72, 130, size: 15, bold: true),
      // A paragraph wrapped over three lines, with a hyphenated word.
      _run('This paragraph was wrapped across several lines by the', 72, 160),
      _run('PDF and the converter should join it back into one para-', 72, 173),
      _run('graph again.', 72, 186),
      // New paragraph after a gap.
      _run('Second paragraph starts here & has <special> chars.', 72, 215),
      _run('• First point', 90, 245),
      _run('• Second point', 90, 258),
    ]);

    final docx = buildDocxFromPdfText([page]);
    File('${outDir.path}/from_pdf.docx').writeAsBytesSync(docx);

    final zip = ZipDecoder().decodeBytes(docx);
    for (final name in [
      '[Content_Types].xml',
      '_rels/.rels',
      'word/_rels/document.xml.rels',
      'word/styles.xml',
      'word/document.xml',
    ]) {
      final f = zip.findFile(name);
      expect(f, isNotNull, reason: name);
      // Every part must be well-formed XML or Word refuses to open it.
      XmlDocument.parse(utf8.decode(f!.readBytes()!));
    }

    final xml = XmlDocument.parse(
      utf8.decode(zip.findFile('word/document.xml')!.readBytes()!),
    );
    final paragraphs = xml.findAllElements('w:p').map((p) {
      final style = p.findAllElements('w:pStyle').firstOrNull;
      return (
        style?.getAttribute('w:val') ?? 'Normal',
        p.findAllElements('w:t').map((t) => t.innerText).join(),
      );
    }).toList();

    expect(paragraphs, [
      ('Title', 'Annual Summary'),
      ('Heading2', 'Introduction'),
      (
        'Normal',
        'This paragraph was wrapped across several lines by the PDF and the '
            'converter should join it back into one paragraph again.',
      ),
      ('Normal', 'Second paragraph starts here & has <special> chars.'),
      ('Normal', '• First point'),
      ('Normal', '• Second point'),
    ]);
  });

  test('PDF → Word keeps the look of a form-style document', () {
    // Shaped like a permit/certificate: mostly small text, a slightly
    // larger two-line paragraph, side-by-side items, and two pages.
    PdfTextRun r(
      String t,
      double x,
      double y, {
      double size = 7,
      bool bold = false,
    }) => PdfTextRun(
      text: t,
      x: x,
      baseline: y,
      width: t.length * size * 0.5,
      size: size,
      bold: bold,
      italic: false,
      fontFamily: 'Arial',
    );

    final page1 = PdfPageText(612, 792, [
      r('BUSINESS PERMIT', 78, 170, size: 16, bold: true),
      r('2026-003214', 410, 170, size: 9, bold: true),
      r(
        'Pursuant to the provisions of the 2026 Revised Revenue Code of Cotabato',
        78,
        205,
        size: 8,
      ),
      r(
        'City, and the Local Government Code of 1991, this PERMIT is granted to:',
        78,
        216,
        size: 8,
      ),
      r('AT PUROK 4, SINSUAT AVENUE, COTABATO CITY', 78, 330),
      r('[✓] New', 404, 330),
      for (var i = 0; i < 6; i++)
        r(
          '• Condition number $i of this permit applies to the business at all times.',
          92,
          400 + i * 14.0,
        ),
    ]);
    final page2 = PdfPageText(612, 792, [
      r('Official Receipt No.: OR-2026-118823', 78, 100, bold: true),
    ]);

    final docx = buildDocxFromPdfText([page1, page2]);
    final xml = XmlDocument.parse(
      utf8.decode(
        ZipDecoder()
            .decodeBytes(docx)
            .findFile('word/document.xml')!
            .readBytes()!,
      ),
    );
    final paras = xml.findAllElements('w:p').toList();
    String textOf(XmlElement p) =>
        p.findAllElements('w:t').map((t) => t.innerText).join();
    XmlElement paraWith(String s) =>
        paras.firstWhere((p) => textOf(p).contains(s));

    // The slightly-larger body paragraph is NOT turned into a bold heading.
    final pursuant = paraWith('Pursuant');
    expect(pursuant.findAllElements('w:pStyle'), isEmpty);
    expect(pursuant.findAllElements('w:b'), isEmpty);
    expect(textOf(pursuant), contains('Cotabato City, and the Local'));

    // Each run keeps its real size (8pt → 16 half-points).
    expect(pursuant.findAllElements('w:sz').first.getAttribute('w:val'), '16');

    // Side-by-side items stay on one line, at their original positions.
    final address = paraWith('PUROK');
    expect(address.findAllElements('w:tab').length, 2); // 1 stop + 1 tab char
    expect(textOf(address), contains('[✓] New'));
    final stop = int.parse(
      address.findAllElements('w:tab').first.getAttribute('w:pos')!,
    );
    expect(stop, closeTo((404 - 78) * 20, 40));

    // Real spacing: no Word default gap after every line.
    for (final p in paras) {
      final spacing = p.findAllElements('w:spacing').firstOrNull;
      if (spacing != null) expect(spacing.getAttribute('w:after'), '0');
    }

    // Content that started on page 2 of the PDF starts page 2 in Word.
    expect(
      paraWith('Official Receipt').findAllElements('w:pageBreakBefore'),
      isNotEmpty,
    );
  });

  test('PDF font names become Word font families', () {
    expect(familyFromPdfFontName('ABCDEF+Arial-BoldMT'), 'Arial');
    expect(
      familyFromPdfFontName('TimesNewRomanPS-ItalicMT'),
      'Times New Roman',
    );
    expect(familyFromPdfFontName('SegoeUI-Semibold'), 'Segoe UI');
    expect(familyFromPdfFontName('Helvetica-Bold'), 'Arial');
    expect(familyFromPdfFontName('XYZABC+Calibri,Bold'), 'Calibri');
  });

  test('PDF → Word output converts back to PDF (round trip)', () async {
    final docx = buildDocxFromPdfText([
      PdfPageText(612, 792, [_run('Round trip works.', 72, 100)]),
    ]);
    final pdf = await convertDocxToPdf(docx);
    expect(_pageCount(pdf), 1);
  });

  test('scanned PDFs (no text) get a clear message', () {
    expect(
      () => buildDocxFromPdfText([PdfPageText(612, 792, const [])]),
      throwsA(isA<ConversionException>()),
    );
  });
}
