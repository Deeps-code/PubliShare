/// Word (.docx) → PDF, entirely in Dart (works in the browser, no server).
///
/// A .docx is a zip of XML files. We read the main document, its styles,
/// list numbering and images, then lay the content out with the `pdf`
/// package. Supported: paragraphs and headings, bold / italic / underline /
/// strikethrough, font sizes, colours and highlights, alignment, spacing and
/// indents, bulleted and numbered lists, tables (with merged columns and
/// cell shading), inline images, line and page breaks, page size and
/// margins. Simplified or skipped: headers/footers, footnotes, text boxes,
/// columns, floating-image wrapping, charts and equations.
library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:publishare/features/convert/pdf_text/pdf_text_model.dart';
import 'package:xml/xml.dart';

Future<Uint8List> convertDocxToPdf(Uint8List docxBytes) async {
  final Archive zip;
  try {
    zip = ZipDecoder().decodeBytes(docxBytes);
  } catch (_) {
    throw const ConversionException(
      'This doesn\'t look like a .docx file. Older .doc files aren\'t '
      'supported — open it in Word and "Save As" .docx first.',
    );
  }

  final documentXml = _readText(zip, 'word/document.xml');
  if (documentXml == null) {
    throw const ConversionException('This .docx file has no document content.');
  }

  final doc = _DocxModel(
    document: XmlDocument.parse(documentXml),
    styles: _parseOrNull(_readText(zip, 'word/styles.xml')),
    numbering: _parseOrNull(_readText(zip, 'word/numbering.xml')),
    rels: _parseOrNull(_readText(zip, 'word/_rels/document.xml.rels')),
    zip: zip,
  );

  final theme = pw.ThemeData.withFont(
    base: pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
    ),
    bold: pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSans-Bold.ttf')),
    italic: pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSans-Italic.ttf'),
    ),
    boldItalic: pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSans-BoldItalic.ttf'),
    ),
  );

  final pdf = pw.Document(theme: theme);
  final page = doc.pageFormat;
  final contentWidth = page.availableWidth;

  final widgets = _Renderer(doc, contentWidth).renderBody();

  pdf.addPage(
    pw.MultiPage(
      pageFormat: page,
      maxPages: 5000,
      build: (_) => widgets.isEmpty ? [pw.SizedBox()] : widgets,
    ),
  );
  return pdf.save();
}

// -----------------------------------------------------------------------------
// Reading the .docx
// -----------------------------------------------------------------------------

String? _readText(Archive zip, String path) {
  final file = zip.findFile(path);
  final bytes = file?.readBytes();
  if (bytes == null) return null;
  return utf8.decode(bytes, allowMalformed: true);
}

XmlDocument? _parseOrNull(String? text) {
  if (text == null) return null;
  try {
    return XmlDocument.parse(text);
  } catch (_) {
    return null;
  }
}

/// Child elements by local name, ignoring the namespace prefix (w:, a: …).
Iterable<XmlElement> _kids(XmlElement? e, [String? local]) => e == null
    ? const []
    : local == null
    ? e.childElements
    : e.childElements.where((c) => c.name.local == local);

XmlElement? _kid(XmlElement? e, String local) {
  if (e == null) return null;
  for (final c in e.childElements) {
    if (c.name.local == local) return c;
  }
  return null;
}

XmlElement? _descendant(XmlElement e, String local) {
  for (final d in e.descendantElements) {
    if (d.name.local == local) return d;
  }
  return null;
}

String? _attr(XmlElement? e, String local) {
  if (e == null) return null;
  for (final a in e.attributes) {
    if (a.name.local == local) return a.value;
  }
  return null;
}

/// Word "on/off" properties: `<w:b/>` is on, `<w:b w:val="0"/>` is off.
bool? _toggle(XmlElement? props, String local) {
  final e = _kid(props, local);
  if (e == null) return null;
  final v = _attr(e, 'val');
  return !(v == '0' || v == 'false' || v == 'off' || v == 'none');
}

double? _twipsToPt(String? v) {
  final n = double.tryParse(v ?? '');
  return n == null ? null : n / 20;
}

// -----------------------------------------------------------------------------
// Formatting model
// -----------------------------------------------------------------------------

class _RunProps {
  final bool? bold, italic, underline, strike, caps;
  final double? size; // points
  final String? color; // RRGGBB
  final String? highlight; // RRGGBB

  const _RunProps({
    this.bold,
    this.italic,
    this.underline,
    this.strike,
    this.caps,
    this.size,
    this.color,
    this.highlight,
  });

  static _RunProps parse(XmlElement? rPr) {
    if (rPr == null) return const _RunProps();
    final u = _kid(rPr, 'u');
    final uVal = _attr(u, 'val');
    final sz = double.tryParse(_attr(_kid(rPr, 'sz'), 'val') ?? '');
    var color = _attr(_kid(rPr, 'color'), 'val');
    if (color == 'auto') color = null;
    String? highlight = _highlightColors[_attr(_kid(rPr, 'highlight'), 'val')];
    final shd = _attr(_kid(rPr, 'shd'), 'fill');
    if (highlight == null && shd != null && shd != 'auto') highlight = shd;
    return _RunProps(
      bold: _toggle(rPr, 'b'),
      italic: _toggle(rPr, 'i'),
      underline: u == null ? null : uVal != 'none',
      strike: _toggle(rPr, 'strike') ?? _toggle(rPr, 'dstrike'),
      caps: _toggle(rPr, 'caps'),
      size: sz == null ? null : sz / 2,
      color: color,
      highlight: highlight,
    );
  }

  /// [o]'s values win where set.
  _RunProps merge(_RunProps o) => _RunProps(
    bold: o.bold ?? bold,
    italic: o.italic ?? italic,
    underline: o.underline ?? underline,
    strike: o.strike ?? strike,
    caps: o.caps ?? caps,
    size: o.size ?? size,
    color: o.color ?? color,
    highlight: o.highlight ?? highlight,
  );
}

const _highlightColors = {
  'yellow': 'FFFF00',
  'green': '00FF00',
  'cyan': '00FFFF',
  'magenta': 'FF00FF',
  'blue': '0000FF',
  'red': 'FF0000',
  'darkBlue': '000080',
  'darkCyan': '008080',
  'darkGreen': '008000',
  'darkMagenta': '800080',
  'darkRed': '800000',
  'darkYellow': '808000',
  'darkGray': '808080',
  'lightGray': 'C0C0C0',
  'black': '000000',
};

class _ParaProps {
  final String? align;
  final double? before, after, indentLeft, firstLine, lineFactor;
  final String? numId, ilvl;

  const _ParaProps({
    this.align,
    this.before,
    this.after,
    this.indentLeft,
    this.firstLine,
    this.lineFactor,
    this.numId,
    this.ilvl,
  });

  static _ParaProps parse(XmlElement? pPr) {
    if (pPr == null) return const _ParaProps();
    final spacing = _kid(pPr, 'spacing');
    final ind = _kid(pPr, 'ind');
    final numPr = _kid(pPr, 'numPr');
    final hanging = _twipsToPt(_attr(ind, 'hanging'));
    final firstLine = _twipsToPt(_attr(ind, 'firstLine'));
    final line = double.tryParse(_attr(spacing, 'line') ?? '');
    final lineRule = _attr(spacing, 'lineRule');
    return _ParaProps(
      align: _attr(_kid(pPr, 'jc'), 'val'),
      before: _twipsToPt(_attr(spacing, 'before')),
      after: _twipsToPt(_attr(spacing, 'after')),
      indentLeft:
          _twipsToPt(_attr(ind, 'left')) ?? _twipsToPt(_attr(ind, 'start')),
      firstLine: hanging != null ? -hanging : firstLine,
      lineFactor: (line != null && (lineRule == null || lineRule == 'auto'))
          ? line / 240
          : null,
      numId: _attr(_kid(numPr, 'numId'), 'val'),
      ilvl: _attr(_kid(numPr, 'ilvl'), 'val'),
    );
  }

  _ParaProps merge(_ParaProps o) => _ParaProps(
    align: o.align ?? align,
    before: o.before ?? before,
    after: o.after ?? after,
    indentLeft: o.indentLeft ?? indentLeft,
    firstLine: o.firstLine ?? firstLine,
    lineFactor: o.lineFactor ?? lineFactor,
    numId: o.numId ?? numId,
    ilvl: o.ilvl ?? ilvl,
  );
}

class _Style {
  final String? basedOn;
  final _RunProps run;
  final _ParaProps para;
  const _Style(this.basedOn, this.run, this.para);
}

class _Level {
  final String format; // bullet, decimal, lowerLetter, …
  final String text; // e.g. "%1." or "•"
  final int start;
  final double? indent;
  const _Level(this.format, this.text, this.start, this.indent);
}

class _DocxModel {
  final XmlDocument document;
  final Archive zip;
  final Map<String, _Style> styles = {};
  _RunProps defaultRun = const _RunProps(size: 11);
  _ParaProps defaultPara = const _ParaProps(after: 8, lineFactor: 1.08);
  String? defaultParaStyle;
  final Map<String, String> numToAbstract = {};
  final Map<String, Map<int, _Level>> abstractLevels = {};
  final Map<String, String> relTargets = {};

  _DocxModel({
    required this.document,
    required this.zip,
    XmlDocument? styles,
    XmlDocument? numbering,
    XmlDocument? rels,
  }) {
    if (styles != null) _readStyles(styles.rootElement);
    if (numbering != null) _readNumbering(numbering.rootElement);
    if (rels != null) {
      for (final r in _kids(rels.rootElement, 'Relationship')) {
        final id = _attr(r, 'Id');
        final target = _attr(r, 'Target');
        if (id != null && target != null) relTargets[id] = target;
      }
    }
  }

  void _readStyles(XmlElement root) {
    final defaults = _kid(root, 'docDefaults');
    final rPrDefault = _kid(_kid(defaults, 'rPrDefault'), 'rPr');
    final pPrDefault = _kid(_kid(defaults, 'pPrDefault'), 'pPr');
    defaultRun = defaultRun.merge(_RunProps.parse(rPrDefault));
    // Without docDefaults spacing, Word uses no spacing at all.
    defaultPara = pPrDefault != null
        ? const _ParaProps().merge(_ParaProps.parse(pPrDefault))
        : const _ParaProps();

    for (final s in _kids(root, 'style')) {
      final id = _attr(s, 'styleId');
      if (id == null) continue;
      styles[id] = _Style(
        _attr(_kid(s, 'basedOn'), 'val'),
        _RunProps.parse(_kid(s, 'rPr')),
        _ParaProps.parse(_kid(s, 'pPr')),
      );
      if (_attr(s, 'type') == 'paragraph' && _attr(s, 'default') == '1') {
        defaultParaStyle = id;
      }
    }
  }

  void _readNumbering(XmlElement root) {
    for (final a in _kids(root, 'abstractNum')) {
      final id = _attr(a, 'abstractNumId');
      if (id == null) continue;
      final levels = <int, _Level>{};
      for (final lvl in _kids(a, 'lvl')) {
        final i = int.tryParse(_attr(lvl, 'ilvl') ?? '') ?? 0;
        levels[i] = _Level(
          _attr(_kid(lvl, 'numFmt'), 'val') ?? 'decimal',
          _attr(_kid(lvl, 'lvlText'), 'val') ?? '',
          int.tryParse(_attr(_kid(lvl, 'start'), 'val') ?? '') ?? 1,
          _twipsToPt(_attr(_kid(_kid(lvl, 'pPr'), 'ind'), 'left')),
        );
      }
      abstractLevels[id] = levels;
    }
    for (final n in _kids(root, 'num')) {
      final id = _attr(n, 'numId');
      final abs = _attr(_kid(n, 'abstractNumId'), 'val');
      if (id != null && abs != null) numToAbstract[id] = abs;
    }
  }

  /// Style chain from the root ancestor down to [id].
  List<_Style> _chain(String? id) {
    final out = <_Style>[];
    final seen = <String>{};
    var cur = id;
    while (cur != null && seen.add(cur)) {
      final s = styles[cur];
      if (s == null) break;
      out.insert(0, s);
      cur = s.basedOn;
    }
    return out;
  }

  _RunProps styleRun(String? styleId) {
    var r = const _RunProps();
    for (final s in _chain(styleId)) {
      r = r.merge(s.run);
    }
    if (styleId != null && !styles.containsKey(styleId)) {
      r = r.merge(_builtInHeading(styleId));
    }
    return r;
  }

  _ParaProps stylePara(String? styleId) {
    var p = const _ParaProps();
    for (final s in _chain(styleId)) {
      p = p.merge(s.para);
    }
    return p;
  }

  /// Sensible looks for heading styles referenced but not defined.
  _RunProps _builtInHeading(String id) => switch (id.toLowerCase()) {
    'title' => const _RunProps(size: 26),
    'subtitle' => const _RunProps(size: 15, color: '5A5A5A'),
    'heading1' => const _RunProps(size: 20, bold: true),
    'heading2' => const _RunProps(size: 16, bold: true),
    'heading3' => const _RunProps(size: 13.5, bold: true),
    'heading4' || 'heading5' || 'heading6' => const _RunProps(bold: true),
    _ => const _RunProps(),
  };

  PdfPageFormat get pageFormat {
    final body = _kid(document.rootElement, 'body');
    XmlElement? sect = _kid(body, 'sectPr');
    // Fall back to the last section break inside a paragraph.
    if (sect == null && body != null) {
      for (final d in body.descendantElements) {
        if (d.name.local == 'sectPr') sect = d;
      }
    }
    final pgSz = _kid(sect, 'pgSz');
    final pgMar = _kid(sect, 'pgMar');
    var w = _twipsToPt(_attr(pgSz, 'w')) ?? PdfPageFormat.letter.width;
    var h = _twipsToPt(_attr(pgSz, 'h')) ?? PdfPageFormat.letter.height;
    if (w < 72 || h < 72) {
      w = PdfPageFormat.letter.width;
      h = PdfPageFormat.letter.height;
    }
    double margin(String side) =>
        (_twipsToPt(_attr(pgMar, side)) ?? 72).clamp(18, w / 3).toDouble();
    return PdfPageFormat(
      w,
      h,
      marginTop: margin('top'),
      marginBottom: margin('bottom'),
      marginLeft: margin('left'),
      marginRight: margin('right'),
    );
  }

  Uint8List? imageBytes(String relId) {
    var target = relTargets[relId];
    if (target == null) return null;
    if (target.startsWith('/')) {
      target = target.substring(1);
    } else {
      target = 'word/$target';
    }
    // Resolve "word/../media/x.png" style paths.
    final parts = <String>[];
    for (final p in target.split('/')) {
      if (p == '..') {
        if (parts.isNotEmpty) parts.removeLast();
      } else if (p != '.' && p.isNotEmpty) {
        parts.add(p);
      }
    }
    return zip.findFile(parts.join('/'))?.readBytes();
  }
}

// -----------------------------------------------------------------------------
// Layout
// -----------------------------------------------------------------------------

class _Renderer {
  final _DocxModel doc;
  final double contentWidth;

  /// Running list counters per list, per level.
  final Map<String, List<int>> _counters = {};

  _Renderer(this.doc, this.contentWidth);

  List<pw.Widget> renderBody() {
    final body = _kid(doc.document.rootElement, 'body');
    if (body == null) return [];
    return _blocks(body, contentWidth);
  }

  /// Paragraphs and tables inside [parent] (the body, a table cell, …).
  List<pw.Widget> _blocks(XmlElement parent, double width) {
    final out = <pw.Widget>[];
    for (final e in parent.childElements) {
      switch (e.name.local) {
        case 'p':
          out.addAll(_paragraph(e, width));
        case 'tbl':
          out.addAll(_table(e, width));
          out.add(pw.SizedBox(height: 6));
        // Content controls, tracked insertions etc. just wrap content.
        case 'sdt':
          final content = _kid(e, 'sdtContent');
          if (content != null) out.addAll(_blocks(content, width));
        case 'customXml' || 'ins' || 'smartTag':
          out.addAll(_blocks(e, width));
      }
    }
    return out;
  }

  // --- Paragraphs ------------------------------------------------------------

  List<pw.Widget> _paragraph(XmlElement p, double width) {
    final pPr = _kid(p, 'pPr');
    final styleId = _attr(_kid(pPr, 'pStyle'), 'val') ?? doc.defaultParaStyle;
    final para = doc.defaultPara
        .merge(doc.stylePara(styleId))
        .merge(_ParaProps.parse(pPr));
    final baseRun = doc.defaultRun.merge(doc.styleRun(styleId));

    final spans = <pw.InlineSpan>[];
    var pageBreakBefore = _toggle(pPr, 'pageBreakBefore') ?? false;
    var pageBreakAfter = false;

    void addRun(XmlElement r) {
      final rPr = _kid(r, 'rPr');
      final runStyle = _attr(_kid(rPr, 'rStyle'), 'val');
      final props = baseRun
          .merge(doc.styleRun(runStyle))
          .merge(_RunProps.parse(rPr));
      final style = _textStyle(props, para);
      final text = StringBuffer();

      void flush() {
        if (text.isEmpty) return;
        var s = text.toString();
        if (props.caps == true) s = s.toUpperCase();
        spans.add(pw.TextSpan(text: s, style: style));
        text.clear();
      }

      for (final c in r.childElements) {
        switch (c.name.local) {
          case 't':
            text.write(c.innerText);
          case 'tab' || 'ptab':
            text.write('    ');
          case 'br' || 'cr':
            if (_attr(c, 'type') == 'page') {
              flush();
              pageBreakAfter = true;
            } else {
              text.write('\n');
            }
          case 'noBreakHyphen':
            text.write('‑');
          case 'sym':
            text.write('•');
          case 'drawing' || 'pict' || 'object':
            flush();
            final img = _image(c, width);
            if (img != null) spans.add(pw.WidgetSpan(child: img));
        }
      }
      flush();
    }

    void walk(XmlElement e) {
      for (final c in e.childElements) {
        switch (c.name.local) {
          case 'r':
            addRun(c);
          // Links, fields, tracked insertions, content controls: descend.
          case 'hyperlink' ||
              'fldSimple' ||
              'ins' ||
              'smartTag' ||
              'customXml' ||
              'sdtContent':
            walk(c);
          case 'sdt':
            final content = _kid(c, 'sdtContent');
            if (content != null) walk(content);
        }
      }
    }

    walk(p);

    // List bullet / number.
    final prefix = _listPrefix(para);
    final listIndent = prefix == null ? null : _listIndent(para);

    final out = <pw.Widget>[];
    if (pageBreakBefore) out.add(pw.NewPage());
    if ((para.before ?? 0) > 0) out.add(pw.SizedBox(height: para.before!));

    final fontSize = baseRun.size ?? 11;
    if (spans.isEmpty) {
      // Empty paragraph: keeps its line of space, like in Word.
      if (prefix == null) out.add(pw.SizedBox(height: fontSize * 1.2));
    } else {
      final text = pw.RichText(
        textAlign: _align(para.align),
        text: pw.TextSpan(children: spans),
      );

      final left = math.max(0.0, listIndent ?? para.indentLeft ?? 0);
      if (prefix != null) {
        final bulletWidth = math.max(14.0, fontSize * 1.6);
        out.add(
          pw.Padding(
            padding: pw.EdgeInsets.only(
              left: math.max(0.0, left - bulletWidth),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.SizedBox(
                  width: bulletWidth,
                  child: pw.Text(prefix, style: _textStyle(baseRun, para)),
                ),
                pw.Expanded(child: text),
              ],
            ),
          ),
        );
      } else if (left > 0 || (para.firstLine ?? 0) > 0) {
        // First-line indent is approximated by indenting the whole
        // paragraph's first line via leading spaces would distort
        // justification, so we only honour the left indent.
        out.add(
          pw.Padding(
            padding: pw.EdgeInsets.only(left: math.min(left, width / 2)),
            child: text,
          ),
        );
      } else {
        // Bare RichText can split across pages.
        out.add(text);
      }
    }

    if ((para.after ?? 0) > 0) out.add(pw.SizedBox(height: para.after!));
    if (pageBreakAfter) out.add(pw.NewPage());
    return out;
  }

  pw.TextStyle _textStyle(_RunProps r, _ParaProps p) {
    final size = (r.size ?? 11).clamp(4, 96).toDouble();
    final decorations = <pw.TextDecoration>[
      if (r.underline == true) pw.TextDecoration.underline,
      if (r.strike == true) pw.TextDecoration.lineThrough,
    ];
    final lineFactor = p.lineFactor ?? 1.0;
    return pw.TextStyle(
      fontSize: size,
      fontWeight: r.bold == true ? pw.FontWeight.bold : pw.FontWeight.normal,
      fontStyle: r.italic == true ? pw.FontStyle.italic : pw.FontStyle.normal,
      color: _color(r.color) ?? PdfColors.black,
      decoration: decorations.isEmpty
          ? null
          : pw.TextDecoration.combine(decorations),
      background: _color(r.highlight) == null
          ? null
          : pw.BoxDecoration(color: _color(r.highlight)),
      // Extra space between lines for 1.5 / double spacing.
      lineSpacing: math.max(0, size * (lineFactor - 1) * 1.15),
    );
  }

  PdfColor? _color(String? hex) {
    if (hex == null || hex.length != 6) return null;
    final v = int.tryParse(hex, radix: 16);
    return v == null ? null : PdfColor.fromInt(0xFF000000 | v);
  }

  pw.TextAlign _align(String? jc) => switch (jc) {
    'center' => pw.TextAlign.center,
    'right' || 'end' => pw.TextAlign.right,
    'both' || 'distribute' => pw.TextAlign.justify,
    _ => pw.TextAlign.left,
  };

  // --- Lists -----------------------------------------------------------------

  _Level? _level(_ParaProps p) {
    final numId = p.numId;
    if (numId == null || numId == '0') return null;
    final abs = doc.numToAbstract[numId];
    final lvl = int.tryParse(p.ilvl ?? '0') ?? 0;
    return doc.abstractLevels[abs]?[lvl];
  }

  String? _listPrefix(_ParaProps p) {
    final level = _level(p);
    if (level == null) return null;
    final lvl = int.tryParse(p.ilvl ?? '0') ?? 0;

    final counters = _counters.putIfAbsent(p.numId!, () => List.filled(9, 0));
    counters[lvl]++;
    for (var i = lvl + 1; i < counters.length; i++) {
      counters[i] = 0;
    }

    if (level.format == 'bullet' || level.format == 'none') {
      return level.format == 'none' ? '' : _bulletChar(level.text, lvl);
    }

    final levels = doc.abstractLevels[doc.numToAbstract[p.numId]]!;
    return level.text.replaceAllMapped(RegExp(r'%(\d)'), (m) {
      final i = int.parse(m.group(1)!) - 1;
      final l = levels[i] ?? level;
      final n = (counters[i] == 0 ? 1 : counters[i]) + l.start - 1;
      return _formatNumber(n, l.format);
    });
  }

  double _listIndent(_ParaProps p) =>
      p.indentLeft ??
      _level(p)?.indent ??
      (36.0 * ((int.tryParse(p.ilvl ?? '0') ?? 0) + 1));

  /// Word bullets often use Symbol/Wingdings private-use characters that
  /// no normal font has; swap them for real bullet characters.
  String _bulletChar(String text, int level) {
    if (text.isEmpty) return '•';
    final c = text.runes.first;
    if (c >= 0xF000 && c <= 0xF0FF) return const ['•', '◦', '▪'][level % 3];
    if (text == 'o') return '◦';
    return text;
  }

  String _formatNumber(int n, String format) => switch (format) {
    'lowerLetter' => _letters(n).toLowerCase(),
    'upperLetter' => _letters(n),
    'lowerRoman' => _roman(n).toLowerCase(),
    'upperRoman' => _roman(n),
    'decimalZero' => n.toString().padLeft(2, '0'),
    _ => '$n',
  };

  String _letters(int n) {
    final b = StringBuffer();
    while (n > 0) {
      n--;
      b.write(String.fromCharCode(65 + n % 26));
      n ~/= 26;
    }
    return b.toString().split('').reversed.join();
  }

  String _roman(int n) {
    const vals = [1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1];
    const syms = [
      'M', 'CM', 'D', 'CD', 'C', 'XC', 'L', 'XL', 'X', 'IX', 'V', 'IV', 'I', //
    ];
    final b = StringBuffer();
    for (var i = 0; i < vals.length; i++) {
      while (n >= vals[i]) {
        b.write(syms[i]);
        n -= vals[i];
      }
    }
    return b.toString();
  }

  // --- Images ----------------------------------------------------------------

  pw.Widget? _image(XmlElement container, double maxWidth) {
    final blip = _descendant(container, 'blip');
    final relId =
        _attr(blip, 'embed') ??
        _attr(_descendant(container, 'imagedata'), 'id');
    if (relId == null) return null;
    final bytes = doc.imageBytes(relId);
    if (bytes == null) return null;

    // Size: EMUs in DrawingML (12700 per point).
    final extent = _descendant(container, 'extent');
    var w = (double.tryParse(_attr(extent, 'cx') ?? '') ?? 0) / 12700;
    var h = (double.tryParse(_attr(extent, 'cy') ?? '') ?? 0) / 12700;

    try {
      final image = pw.MemoryImage(bytes);
      if (w <= 0 || h <= 0) {
        w = (image.width ?? 200).toDouble() * 0.75;
        h = (image.height ?? 150).toDouble() * 0.75;
      }
      if (w > maxWidth) {
        h = h * maxWidth / w;
        w = maxWidth;
      }
      // Keep images from being taller than roughly a page.
      const maxHeight = 640.0;
      if (h > maxHeight) {
        w = w * maxHeight / h;
        h = maxHeight;
      }
      return pw.Image(image, width: w, height: h, fit: pw.BoxFit.contain);
    } catch (_) {
      // Unsupported format (EMF/WMF/SVG): leave it out.
      return null;
    }
  }

  // --- Tables ----------------------------------------------------------------

  List<pw.Widget> _table(XmlElement tbl, double width) {
    final tblPr = _kid(tbl, 'tblPr');
    final grid = [
      for (final c in _kids(_kid(tbl, 'tblGrid'), 'gridCol'))
        _twipsToPt(_attr(c, 'w')) ?? 0,
    ];

    final rows = _kids(tbl, 'tr').toList();
    if (rows.isEmpty) return [];

    // Column widths, scaled to fit the page.
    var columns = grid.where((w) => w > 0).toList();
    if (columns.isEmpty) {
      final maxCells = rows
          .map((r) => _kids(r, 'tc').length)
          .fold<int>(1, math.max);
      columns = List.filled(maxCells, width / maxCells);
    }
    final total = columns.fold<double>(0, (a, b) => a + b);
    final scale = total > width ? width / total : 1.0;
    columns = [for (final c in columns) c * scale];

    final bordered = _tableHasBorders(tblPr);
    const side = pw.BorderSide(color: PdfColors.grey600, width: 0.6);

    final out = <pw.Widget>[];
    for (var r = 0; r < rows.length; r++) {
      final cells = <pw.Widget>[];
      final widths = <double>[];
      var col = 0;
      for (final tc in _kids(rows[r], 'tc')) {
        final tcPr = _kid(tc, 'tcPr');
        final span =
            int.tryParse(_attr(_kid(tcPr, 'gridSpan'), 'val') ?? '') ?? 1;
        var w = 0.0;
        for (var i = 0; i < span && col < columns.length; i++, col++) {
          w += columns[col];
        }
        if (w <= 0) w = width / math.max(1, columns.length);
        widths.add(w);

        // Vertically merged continuation cells are left empty.
        final vMerge = _kid(tcPr, 'vMerge');
        final continued = vMerge != null && _attr(vMerge, 'val') != 'restart';

        final shading = _attr(_kid(tcPr, 'shd'), 'fill');
        cells.add(
          pw.Container(
            color: _color(shading == 'auto' ? null : shading),
            padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3),
            child: continued
                ? pw.SizedBox()
                : pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: _blocks(tc, math.max(20, w - 10)),
                  ),
          ),
        );
      }
      if (cells.isEmpty) continue;

      // Each row is its own one-row table so long tables can break
      // across pages between rows.
      out.add(
        pw.Table(
          border: bordered
              ? pw.TableBorder(
                  left: side,
                  right: side,
                  bottom: side,
                  top: r == 0 ? side : pw.BorderSide.none,
                  verticalInside: side,
                )
              : null,
          columnWidths: {
            for (var i = 0; i < widths.length; i++)
              i: pw.FixedColumnWidth(widths[i]),
          },
          children: [pw.TableRow(children: cells)],
        ),
      );
    }
    return out;
  }

  bool _tableHasBorders(XmlElement? tblPr) {
    final borders = _kid(tblPr, 'tblBorders');
    if (borders != null) {
      return borders.childElements.any((b) {
        final v = _attr(b, 'val');
        return v != null && v != 'none' && v != 'nil';
      });
    }
    // Any table style (e.g. "Table Grid") draws borders; Word's plain
    // "Normal Table" doesn't.
    return _kid(tblPr, 'tblStyle') != null;
  }
}
