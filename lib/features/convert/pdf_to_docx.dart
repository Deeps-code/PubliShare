/// PDF → Word (.docx), in the browser.
///
/// PDFs don't store paragraphs — only pieces of text at positions on the
/// page. We read those pieces (via pdf.js), rebuild lines and paragraphs
/// from their positions, and write an editable .docx that keeps each
/// piece's font, size, bold and italic, the vertical spacing, side-by-side
/// items (as tab stops), alignment and page breaks.
///
/// Not recovered: images, drawn lines/boxes/shading, text colour and
/// tables as real Word tables. Scanned PDFs (pictures of text) have no
/// text to read, so they can't be converted this way.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:publishare/features/convert/pdf_text/pdf_text.dart';
import 'package:publishare/features/convert/pdf_text/pdf_text_model.dart';

Future<Uint8List> convertPdfToDocx(Uint8List pdfBytes) async =>
    buildDocxFromPdfText(await extractPdfText(pdfBytes));

/// The layout + .docx-writing half, separate from PDF reading so it can be
/// tested without a browser.
Uint8List buildDocxFromPdfText(List<PdfPageText> pages) {
  if (pages.every((p) => p.runs.isEmpty)) {
    throw const ConversionException(
      'This PDF has no selectable text — it\'s probably a scan or a picture '
      'of a document, which can\'t be turned back into editable text here.',
    );
  }
  final layout = _Layout.build(pages);
  return _DocxWriter(layout).write();
}

// -----------------------------------------------------------------------------
// Rebuilding lines and paragraphs
// -----------------------------------------------------------------------------

class _Span {
  String text;
  final bool bold, italic;
  final double size;
  final String font;
  _Span(this.text, this.bold, this.italic, this.size, this.font);

  bool sameLook(_Span o) =>
      bold == o.bold &&
      italic == o.italic &&
      font == o.font &&
      (size - o.size).abs() < 0.3;
}

class _Line {
  final List<_Span> spans;
  final double x, right, baseline, size;
  final int page;
  final bool allBold;

  /// Where text resumes after each big horizontal gap (side-by-side items).
  final List<double> tabStops;

  _Line(
    this.spans,
    this.x,
    this.right,
    this.baseline,
    this.size,
    this.page,
    this.allBold,
    this.tabStops,
  );

  String get text => spans.map((s) => s.text).join();
}

class _Para {
  final List<_Span> spans = [];
  final List<_Line> lines = [];
  String style = 'Normal';
  String align = 'left';
  double indentPt = 0;
  double spaceBeforePt = 0;
  bool pageBreakBefore = false;
  bool isList = false;

  /// Line pitch as a multiple of single spacing, for multi-line paragraphs.
  double? lineFactor;
  final List<double> tabStops = [];

  double get size => lines.first.size;
  String get text => spans.map((s) => s.text).join();
}

class _Layout {
  final List<_Para> paragraphs;
  final double bodySize;
  final String bodyFont;
  final double pageWidth, pageHeight;
  final double marginLeft, marginRight, marginTop, marginBottom;

  _Layout(
    this.paragraphs,
    this.bodySize,
    this.bodyFont,
    this.pageWidth,
    this.pageHeight,
    this.marginLeft,
    this.marginRight,
    this.marginTop,
    this.marginBottom,
  );

  /// Word's single line spacing ≈ 1.2 × font size.
  static const _single = 1.2;

  static final _listStart = RegExp(
    r'^\s*([•●○◦▪■►‣⁃∙·\-–—*]|\(?\d{1,3}[.)]|\(?[a-zA-Z][.)])\s',
  );

  static _Layout build(List<PdfPageText> pages) {
    final lines = <_Line>[];
    final pageBounds = <int, (double, double)>{};

    for (var p = 0; p < pages.length; p++) {
      final pageLines = _linesOf(pages[p].runs, p);
      if (pageLines.isEmpty) continue;
      lines.addAll(pageLines);
      pageBounds[p] = (
        pageLines.map((l) => l.x).reduce(math.min),
        _typicalRight(pageLines),
      );
    }

    // Most common size and font, weighted by characters = body text.
    final sizeChars = <double, int>{};
    final fontChars = <String, int>{};
    for (final l in lines) {
      for (final s in l.spans) {
        final n = s.text.trim().length;
        final key = (s.size * 2).round() / 2;
        sizeChars[key] = (sizeChars[key] ?? 0) + n;
        if (s.font.isNotEmpty) fontChars[s.font] = (fontChars[s.font] ?? 0) + n;
      }
    }
    final body = _mostCommon(sizeChars) ?? 11;
    final bodyFont = _mostCommon(fontChars) ?? 'Calibri';

    // Page margins from where text sits on the first page with text.
    final firstIndex = pages.indexWhere((p) => p.runs.isNotEmpty);
    final firstPage = pages[firstIndex];
    final minLeft = pageBounds.values.map((b) => b.$1).reduce(math.min);
    final maxRight = pageBounds.values.map((b) => b.$2).reduce(math.max);
    final marginLeft = minLeft.clamp(18, firstPage.width / 3).toDouble();
    final marginRight = (firstPage.width - maxRight)
        .clamp(18, firstPage.width / 3)
        .toDouble();
    final firstLines = lines.where((l) => l.page == firstIndex).toList();
    final marginTop = (firstLines.first.baseline - firstLines.first.size)
        .clamp(18, 144)
        .toDouble();
    final marginBottom = (firstPage.height - firstLines.last.baseline - 6)
        .clamp(18, 144)
        .toDouble();

    final paragraphs = <_Para>[];
    _Para? cur;
    _Line? prev;

    for (final line in lines) {
      final (left, right) = pageBounds[line.page]!;
      final textWidth = math.max(1.0, right - left);
      final isListItem = _listStart.hasMatch(line.text);
      final hasTabs = line.tabStops.isNotEmpty;

      var startNew = true;
      var newPage = false;
      if (cur != null && prev != null) {
        final p = prev;
        final samePage = p.page == line.page;
        newPage = !samePage;
        final gap = line.baseline - p.baseline;
        final sizeChanged = (line.size - p.size).abs() > p.size * 0.12;
        final prevEndedShort =
            p.right < right - math.max(p.size * 4, textWidth * 0.12);
        final indented = line.x > p.x + p.size * 1.2;
        final outdented = line.x < p.x - p.size * 1.2;

        if (!samePage) {
          // Continue a paragraph across a page break only if it clearly
          // wasn't finished.
          startNew =
              sizeChanged ||
              prevEndedShort ||
              RegExp(r'[.!?:;"”)]$').hasMatch(p.text.trim());
        } else {
          startNew =
              sizeChanged ||
              gap > p.size * 1.6 ||
              gap < p.size * 0.5 ||
              prevEndedShort ||
              isListItem ||
              hasTabs ||
              p.tabStops.isNotEmpty ||
              p.allBold != line.allBold ||
              outdented ||
              (indented && !cur.isList);
        }
      }

      if (startNew) {
        final para = _Para()
          ..isList = isListItem
          ..pageBreakBefore = newPage;
        if (prev != null && !newPage) {
          // Real space above this paragraph, beyond a normal line.
          final gap = line.baseline - prev.baseline;
          para.spaceBeforePt = (gap - line.size * _single).clamp(0, 144);
        } else if (newPage) {
          para.spaceBeforePt = (line.baseline - line.size - marginTop).clamp(
            0,
            144,
          );
        }
        cur = para;
        paragraphs.add(para);
        para.spans.addAll(line.spans);
      } else {
        _joinLine(cur!, line);
      }
      cur.lines.add(line);
      cur.tabStops.addAll(line.tabStops);
      prev = line;
    }

    var seenHeading = false;
    for (final para in paragraphs) {
      _classify(para, pageBounds, body, isFirstHeading: !seenHeading);
      if (para.style != 'Normal') seenHeading = true;
    }

    return _Layout(
      paragraphs,
      body,
      bodyFont,
      firstPage.width,
      firstPage.height,
      marginLeft,
      marginRight,
      marginTop,
      marginBottom,
    );
  }

  /// Where full-width text normally ends on a page. Uses a high percentile
  /// of line ends, ignoring side-by-side items (tab lines) and the odd
  /// box or stamp that sticks out further right.
  static double _typicalRight(List<_Line> pageLines) {
    final rights =
        pageLines.where((l) => l.tabStops.isEmpty).map((l) => l.right).toList()
          ..sort();
    if (rights.isEmpty) return pageLines.map((l) => l.right).reduce(math.max);
    return rights[((rights.length - 1) * 0.85).round()];
  }

  static T? _mostCommon<T>(Map<T, int> counts) => counts.isEmpty
      ? null
      : counts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;

  /// Heading level, alignment, indent and line spacing for one paragraph.
  static void _classify(
    _Para para,
    Map<int, (double, double)> pageBounds,
    double body, {
    required bool isFirstHeading,
  }) {
    final first = para.lines.first;
    final (left, right) = pageBounds[first.page]!;
    final center = (left + right) / 2;
    final textWidth = math.max(1.0, right - left);
    final ratio = para.size / body;
    final text = para.text.trim();

    // Only short, clearly larger (or bold, standalone) text counts as a
    // heading. Headings here only mark structure (Word's navigation pane);
    // the look comes from each run's own size and boldness.
    final shortEnough = para.lines.length <= 2 && text.length <= 120;
    if (shortEnough && para.tabStops.isEmpty) {
      if (ratio >= 1.8) {
        para.style = isFirstHeading ? 'Title' : 'Heading1';
      } else if (ratio >= 1.35) {
        para.style = 'Heading2';
      } else if (ratio >= 1.15 && first.allBold) {
        para.style = 'Heading3';
      }
    }

    final centered = para.lines.every((l) {
      final mid = (l.x + l.right) / 2;
      return (mid - center).abs() < textWidth * 0.035 &&
          (l.right - l.x) < textWidth * 0.85;
    });
    final rightAligned =
        !centered &&
        para.lines.every(
          (l) => (l.right - right).abs() < l.size && l.x > center,
        );
    if (centered && para.tabStops.isEmpty) {
      para.align = 'center';
    } else if (rightAligned && para.tabStops.isEmpty) {
      para.align = 'right';
    } else {
      para.indentPt = math.max(0, first.x - left);
      if (para.isList && para.indentPt < para.size) {
        para.indentPt = 18;
      }
    }

    // Line spacing for wrapped paragraphs, from the real distance between
    // their lines.
    final sameplace = <double>[];
    for (var i = 1; i < para.lines.length; i++) {
      final a = para.lines[i - 1], b = para.lines[i];
      if (a.page == b.page) sameplace.add(b.baseline - a.baseline);
    }
    if (sameplace.isNotEmpty) {
      final pitch = sameplace.reduce((a, b) => a + b) / sameplace.length;
      para.lineFactor = (pitch / (para.size * _single)).clamp(0.8, 3.0);
    }
  }

  /// Groups a page's text pieces into lines, top to bottom.
  static List<_Line> _linesOf(List<PdfTextRun> runs, int page) {
    if (runs.isEmpty) return [];
    // Sort strictly by baseline, then group neighbours that share one.
    // (A "close enough" comparison inside sort isn't consistent and can
    // shuffle lines.)
    final sorted = [...runs]
      ..sort((a, b) {
        final c = a.baseline.compareTo(b.baseline);
        return c != 0 ? c : a.x.compareTo(b.x);
      });

    final groups = <List<PdfTextRun>>[];
    for (final r in sorted) {
      final last = groups.isEmpty ? null : groups.last;
      if (last != null &&
          (r.baseline - last.first.baseline).abs() <=
              math.max(2, math.min(r.size, last.first.size) * 0.4)) {
        last.add(r);
      } else {
        groups.add([r]);
      }
    }

    final out = <_Line>[];
    for (final g in groups) {
      g.sort((a, b) => a.x.compareTo(b.x));
      final spans = <_Span>[];
      final tabStops = <double>[];
      PdfTextRun? prev;
      var boldChars = 0, chars = 0;
      final sizeChars = <double, int>{};
      for (final r in g) {
        var text = r.text;
        if (prev != null) {
          final gap = r.x - (prev.x + prev.width);
          final hasSpace = prev.text.endsWith(' ') || text.startsWith(' ');
          if (gap > math.max(r.size, prev.size) * 2) {
            // Side-by-side items: keep the second one at its position.
            text = '\t${text.trimLeft()}';
            tabStops.add(r.x);
          } else if (gap > r.size * 0.18 && !hasSpace) {
            text = ' $text';
          }
        }
        spans.add(_Span(text, r.bold, r.italic, r.size, r.fontFamily));
        final n = r.text.trim().length;
        chars += n;
        if (r.bold) boldChars += n;
        final key = (r.size * 2).round() / 2;
        sizeChars[key] = (sizeChars[key] ?? 0) + n;
        prev = r;
      }
      out.add(
        _Line(
          spans,
          g.first.x,
          g.last.x + g.last.width,
          g.first.baseline,
          _mostCommon(sizeChars) ?? g.first.size,
          page,
          chars > 0 && boldChars == chars,
          tabStops,
        ),
      );
    }
    return out;
  }

  /// Appends [line] to [para], rejoining words hyphenated across lines.
  static void _joinLine(_Para para, _Line line) {
    final last = para.spans.isEmpty ? null : para.spans.last;
    final next = line.spans.first;
    if (last != null) {
      final t = last.text;
      final hyphenated =
          t.length > 1 &&
          t.endsWith('-') &&
          RegExp(r'[A-Za-z]$').hasMatch(t.substring(0, t.length - 1)) &&
          RegExp(r'^[a-z]').hasMatch(next.text.trimLeft());
      if (hyphenated) {
        last.text = t.substring(0, t.length - 1);
        next.text = next.text.trimLeft();
      } else if (!t.endsWith(' ') && !next.text.startsWith(' ')) {
        last.text = '$t ';
      }
    }
    para.spans.addAll(line.spans);
  }
}

// -----------------------------------------------------------------------------
// Writing the .docx
// -----------------------------------------------------------------------------

class _DocxWriter {
  final _Layout layout;
  _DocxWriter(this.layout);

  static const _w =
      'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"';

  Uint8List write() {
    final zip = Archive()
      ..addFile(ArchiveFile.string('[Content_Types].xml', _contentTypes))
      ..addFile(ArchiveFile.string('_rels/.rels', _rootRels))
      ..addFile(
        ArchiveFile.string('word/_rels/document.xml.rels', _documentRels),
      )
      ..addFile(ArchiveFile.string('word/styles.xml', _styles()))
      ..addFile(ArchiveFile.string('word/document.xml', _document()));
    return ZipEncoder().encodeBytes(zip);
  }

  int _twips(double pt) => (pt * 20).round();

  String _document() {
    final b = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write('<w:document $_w><w:body>');

    for (final p in layout.paragraphs) {
      // Paragraph properties, in the order Word's schema expects.
      b.write('<w:p><w:pPr>');
      if (p.style != 'Normal') b.write('<w:pStyle w:val="${p.style}"/>');
      if (p.pageBreakBefore) b.write('<w:pageBreakBefore/>');
      final stops = _tabStops(p);
      if (stops.isNotEmpty) {
        b.write('<w:tabs>');
        for (final s in stops) {
          b.write('<w:tab w:val="left" w:pos="$s"/>');
        }
        b.write('</w:tabs>');
      }
      final before = _twips(p.spaceBeforePt);
      final line = p.lineFactor == null
          ? 240
          : (p.lineFactor! * 240).round().clamp(192, 720);
      if (before > 0 || line != 240) {
        b.write(
          '<w:spacing w:before="$before" w:after="0" '
          'w:line="$line" w:lineRule="auto"/>',
        );
      }
      if (p.indentPt > 0.5) {
        b.write('<w:ind w:left="${_twips(p.indentPt)}"/>');
      }
      if (p.align != 'left') b.write('<w:jc w:val="${p.align}"/>');
      b.write('</w:pPr>');

      for (final s in _merged(p.spans)) {
        b.write('<w:r><w:rPr>');
        if (s.font.isNotEmpty && s.font != layout.bodyFont) {
          final f = _attr(s.font);
          b.write('<w:rFonts w:ascii="$f" w:hAnsi="$f" w:cs="$f"/>');
        }
        if (s.bold) b.write('<w:b/>');
        if (s.italic) b.write('<w:i/>');
        // Every run keeps its exact size from the PDF.
        final sz = (s.size * 2).round().clamp(8, 288);
        b.write('<w:sz w:val="$sz"/><w:szCs w:val="$sz"/>');
        b.write('</w:rPr>');

        final parts = s.text.split('\t');
        for (var i = 0; i < parts.length; i++) {
          if (i > 0) b.write('<w:tab/>');
          if (parts[i].isNotEmpty) {
            b.write('<w:t xml:space="preserve">${_esc(parts[i])}</w:t>');
          }
        }
        b.write('</w:r>');
      }
      b.write('</w:p>');
    }

    b
      ..write(
        '<w:sectPr><w:pgSz w:w="${_twips(layout.pageWidth)}" '
        'w:h="${_twips(layout.pageHeight)}"/>',
      )
      ..write(
        '<w:pgMar w:top="${_twips(layout.marginTop)}" '
        'w:right="${_twips(layout.marginRight)}" '
        'w:bottom="${_twips(layout.marginBottom)}" '
        'w:left="${_twips(layout.marginLeft)}" '
        'w:header="360" w:footer="360" w:gutter="0"/>',
      )
      ..write('</w:sectPr></w:body></w:document>');
    return b.toString();
  }

  /// Tab stop positions (twips from the left margin), de-duplicated.
  List<int> _tabStops(_Para p) {
    final out = <int>[];
    for (final x in [...p.tabStops]..sort()) {
      final pos = _twips(x - layout.marginLeft);
      if (pos <= 0) continue;
      if (out.isNotEmpty && (pos - out.last).abs() < 100) continue;
      out.add(pos);
    }
    return out;
  }

  /// Merges neighbouring spans with the same formatting into one run.
  List<_Span> _merged(List<_Span> spans) {
    final out = <_Span>[];
    for (final s in spans) {
      final last = out.isEmpty ? null : out.last;
      if (last != null && last.sameLook(s)) {
        last.text += s.text;
      } else {
        out.add(_Span(s.text, s.bold, s.italic, s.size, s.font));
      }
    }
    return out;
  }

  String _styles() {
    final body = (layout.bodySize * 2).round().clamp(8, 288);
    final font = _attr(layout.bodyFont);
    // Heading styles only carry structure (outline level, keep with next)
    // so they appear in Word's navigation pane; they don't restyle text.
    String heading(String id, String name, int lvl) =>
        '<w:style w:type="paragraph" w:styleId="$id"><w:name w:val="$name"/>'
        '<w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:qFormat/>'
        '<w:pPr><w:keepNext/><w:outlineLvl w:val="$lvl"/></w:pPr>'
        '</w:style>';

    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<w:styles $_w>'
        '<w:docDefaults><w:rPrDefault><w:rPr>'
        '<w:rFonts w:ascii="$font" w:hAnsi="$font" w:eastAsia="$font" '
        'w:cs="$font"/><w:sz w:val="$body"/><w:szCs w:val="$body"/>'
        '<w:lang w:val="en-US"/></w:rPr></w:rPrDefault>'
        // Single spacing, no gap after: real gaps are set per paragraph.
        '<w:pPrDefault><w:pPr><w:spacing w:after="0" w:line="240" '
        'w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults>'
        '<w:style w:type="paragraph" w:default="1" w:styleId="Normal">'
        '<w:name w:val="Normal"/><w:qFormat/></w:style>'
        '${heading('Title', 'Title', 0)}'
        '${heading('Heading1', 'heading 1', 0)}'
        '${heading('Heading2', 'heading 2', 1)}'
        '${heading('Heading3', 'heading 3', 2)}'
        '</w:styles>';
  }

  static String _attr(String s) => _esc(s).replaceAll('"', '&quot;');

  static String _esc(String s) => s
      // Characters XML doesn't allow at all.
      .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F￾￿]'), '')
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  static const _contentTypes =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
      '<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
      '</Types>';

  static const _rootRels =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
      '</Relationships>';

  static const _documentRels =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
      '</Relationships>';
}
