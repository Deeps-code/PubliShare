import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:publishare/features/convert/pdf_text/pdf_text_model.dart';
import 'package:web/web.dart' as web;

/// Whether this platform can read text from PDFs.
const bool kCanReadPdfText = true;

/// pdf.js is bundled with the site (web/pdfjs/) and only loaded the first
/// time someone converts a PDF, so it costs nothing otherwise.
const _libPath = 'pdfjs/pdf.min.js';
const _workerPath = 'pdfjs/pdf.worker.min.js';

Future<JSObject>? _loading;

Future<JSObject> _pdfjs() => _loading ??= _load().catchError((Object e) {
  _loading = null; // allow a retry later
  throw e;
});

Future<JSObject> _load() async {
  // Resolve against <base href>, not the current page URL, since pages
  // like /documents/abc would otherwise look in the wrong folder.
  final base = Uri.parse(web.document.baseURI);

  if (!globalContext.has('pdfjsLib')) {
    final done = Completer<void>();
    final script = web.HTMLScriptElement()
      ..src = base.resolve(_libPath).toString()
      ..async = true;
    script.onload = ((web.Event _) => done.complete()).toJS;
    script.onerror = ((web.Event _) => done.completeError(
      const ConversionException(
        'Couldn\'t load the PDF reader. Check your connection and try again.',
      ),
    )).toJS;
    web.document.head!.append(script);
    await done.future;
  }

  final lib = globalContext.getProperty<JSObject>('pdfjsLib'.toJS);
  lib
      .getProperty<JSObject>('GlobalWorkerOptions'.toJS)
      .setProperty('workerSrc'.toJS, base.resolve(_workerPath).toString().toJS);
  return lib;
}

/// Opens a PDF with pdf.js, turning its errors into friendly messages.
Future<JSObject> _openPdf(JSObject lib, Uint8List bytes) async {
  final params = JSObject()
    // pdf.js takes ownership of the buffer, so give it a copy.
    ..setProperty('data'.toJS, Uint8List.fromList(bytes).toJS)
    ..setProperty('isEvalSupported'.toJS, false.toJS);
  try {
    final task = lib.callMethod<JSObject>('getDocument'.toJS, params);
    return await task.getProperty<JSPromise<JSObject>>('promise'.toJS).toDart;
  } catch (e) {
    if (e.toString().contains('Password')) {
      throw const ConversionException(
        'This PDF is password-protected. Remove the password and try again.',
      );
    }
    throw const ConversionException(
      'This file couldn\'t be opened as a PDF. It may be damaged.',
    );
  }
}

Future<List<PdfPageText>> extractPdfText(Uint8List bytes) async {
  final lib = await _pdfjs();
  final pdf = await _openPdf(lib, bytes);

  try {
    final pageCount = pdf.getProperty<JSNumber>('numPages'.toJS).toDartInt;
    final pages = <PdfPageText>[];

    for (var n = 1; n <= pageCount; n++) {
      final page = await pdf
          .callMethod<JSPromise<JSObject>>('getPage'.toJS, n.toJS)
          .toDart;
      final viewport = page.callMethod<JSObject>(
        'getViewport'.toJS,
        JSObject()..setProperty('scale'.toJS, 1.toJS),
      );
      final pageWidth = viewport
          .getProperty<JSNumber>('width'.toJS)
          .toDartDouble;
      final pageHeight = viewport
          .getProperty<JSNumber>('height'.toJS)
          .toDartDouble;
      final viewportTransform = viewport.getProperty<JSArray>('transform'.toJS);
      final util = lib.getProperty<JSObject>('Util'.toJS);

      // Loading the page's drawing commands also loads its fonts, which
      // tells us their real names (e.g. "Calibri-Bold") for bold/italic.
      try {
        await page.callMethod<JSPromise>('getOperatorList'.toJS).toDart;
      } catch (_) {}

      final content = await page
          .callMethod<JSPromise<JSObject>>('getTextContent'.toJS)
          .toDart;
      final items = content.getProperty<JSArray<JSObject>>('items'.toJS).toDart;
      final commonObjs = page.getProperty<JSObject>('commonObjs'.toJS);
      final fontNames = <String, String>{};

      String realFontName(String id) => fontNames.putIfAbsent(id, () {
        try {
          final has = commonObjs
              .callMethod<JSBoolean>('has'.toJS, id.toJS)
              .toDart;
          if (!has) return '';
          final font = commonObjs.callMethod<JSObject?>('get'.toJS, id.toJS);
          final name = font?.getProperty<JSAny?>('name'.toJS);
          return name.isA<JSString>() ? (name as JSString).toDart : '';
        } catch (_) {
          return '';
        }
      });

      final runs = <PdfTextRun>[];
      for (final item in items) {
        final str = item.getProperty<JSAny?>('str'.toJS);
        if (!str.isA<JSString>()) continue; // marked-content markers
        final text = (str as JSString).toDart;
        if (text.trim().isEmpty) continue;

        // Map the text position into page coordinates (top-left origin).
        // Going through the viewport handles pages whose origin isn't at
        // (0, 0) and pages that are rotated.
        final itemTransform = item.getProperty<JSArray>('transform'.toJS);
        final t = util
            .callMethod<JSArray<JSNumber>>(
              'transform'.toJS,
              viewportTransform,
              itemTransform,
            )
            .toDart
            .map((v) => v.toDartDouble)
            .toList();
        if (t.length < 6) continue;
        // Skip rotated / vertical text: it doesn't flow as paragraphs.
        if (t[1].abs() > 0.01 || t[2].abs() > 0.01) continue;

        final size = math.sqrt(t[2] * t[2] + t[3] * t[3]);
        final width = item.getProperty<JSNumber>('width'.toJS).toDartDouble;
        final fontId = item.getProperty<JSAny?>('fontName'.toJS);
        final fontName = fontId.isA<JSString>()
            ? realFontName((fontId as JSString).toDart)
            : '';
        final font = fontName.toLowerCase();

        runs.add(
          PdfTextRun(
            text: text,
            x: t[4],
            baseline: t[5],
            width: width,
            size: size <= 0 ? 10 : size,
            bold: RegExp(r'bold|black|heavy|semibold|demi').hasMatch(font),
            italic: font.contains('italic') || font.contains('oblique'),
            fontFamily: fontName.isEmpty ? '' : familyFromPdfFontName(fontName),
          ),
        );
      }

      pages.add(PdfPageText(pageWidth, pageHeight, runs));
      try {
        page.callMethod('cleanup'.toJS);
      } catch (_) {}
    }
    return pages;
  } finally {
    try {
      pdf.callMethod('destroy'.toJS);
    } catch (_) {}
  }
}
