/// One entry point for the Word ↔ PDF converters, used by the Convert tab
/// and by the "Convert" action on files in document folders.
library;

import 'dart:typed_data';

import 'package:publishare/features/convert/docx_to_pdf.dart';
import 'package:publishare/features/convert/pdf_text/pdf_text.dart';
import 'package:publishare/features/convert/pdf_text/pdf_text_model.dart';
import 'package:publishare/features/convert/pdf_to_docx.dart';
import 'package:publishare/features/documents/file_types.dart';

export 'package:publishare/features/convert/pdf_text/pdf_text_model.dart'
    show ConversionException;

enum ConversionKind {
  wordToPdf('Word → PDF', 'pdf', 'Convert to PDF'),
  pdfToWord('PDF → Word', 'docx', 'Convert to Word');

  final String label;
  final String outputExtension;
  final String actionLabel;
  const ConversionKind(this.label, this.outputExtension, this.actionLabel);
}

class ConvertedFile {
  final String name;
  final Uint8List bytes;
  const ConvertedFile(this.name, this.bytes);

  String get mimeType => mimeForFileName(name);
}

ConversionKind? _kindFor(String fileName) => switch (extensionOf(fileName)) {
  'docx' => ConversionKind.wordToPdf,
  'pdf' => ConversionKind.pdfToWord,
  _ => null,
};

/// Which conversion this platform can do for [fileName], or null.
ConversionKind? conversionFor(String fileName) {
  final kind = _kindFor(fileName);
  if (kind == ConversionKind.pdfToWord && !kCanReadPdfText) return null;
  return kind;
}

/// "Report.docx" → "Report.pdf".
String convertedName(String fileName, ConversionKind kind) {
  final dot = fileName.lastIndexOf('.');
  final base = dot > 0 ? fileName.substring(0, dot) : fileName;
  return '$base.${kind.outputExtension}';
}

/// Converts [bytes] of [fileName]. Throws [ConversionException] with a
/// user-friendly message when the file can't be converted.
Future<ConvertedFile> convertFile(String fileName, Uint8List bytes) async {
  final ext = extensionOf(fileName);
  if (ext == 'doc') {
    throw const ConversionException(
      'Old-style .doc files aren\'t supported. Open it in Word and use '
      '"Save As" → Word Document (.docx), then convert that.',
    );
  }
  final kind = _kindFor(fileName);
  if (kind == null) {
    throw const ConversionException(
      'Only Word (.docx) and PDF files can be converted.',
    );
  }

  // Let the UI paint its "converting" state first: conversion runs on the
  // same thread in the browser.
  await Future<void>.delayed(const Duration(milliseconds: 50));

  try {
    final out = switch (kind) {
      ConversionKind.wordToPdf => await convertDocxToPdf(bytes),
      ConversionKind.pdfToWord => await convertPdfToDocx(bytes),
    };
    return ConvertedFile(convertedName(fileName, kind), out);
  } on ConversionException {
    rethrow;
  } catch (e) {
    throw ConversionException(
      'Something went wrong while converting this file. ($e)',
    );
  }
}
