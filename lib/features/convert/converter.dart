/// One entry point for the Word ↔ PDF converters, used by the Convert tab
/// and by the "Convert" action on files in document folders.
///
/// Both directions run on the converter backend (./converter-api):
///   Word → PDF  LibreOffice
///   PDF → Word  pdf2docx
library;

import 'dart:typed_data';

import 'package:publishare/features/convert/conversion_types.dart';
import 'package:publishare/features/convert/converter_api/converter_api.dart';
import 'package:publishare/features/documents/file_types.dart';

export 'package:publishare/features/convert/conversion_types.dart';

enum ConversionKind {
  wordToPdf('Word → PDF', 'pdf', 'Convert to PDF', '/api/word-to-pdf'),
  pdfToWord('PDF → Word', 'docx', 'Convert to Word', '/api/pdf-to-word');

  final String label;
  final String outputExtension;
  final String actionLabel;
  final String endpoint;
  const ConversionKind(
    this.label,
    this.outputExtension,
    this.actionLabel,
    this.endpoint,
  );
}

/// Word-processor formats the backend can turn into PDF.
const wordExtensions = ['docx', 'doc', 'odt', 'rtf'];

class ConvertedFile {
  final String name;
  final Uint8List bytes;
  const ConvertedFile(this.name, this.bytes);

  String get mimeType => mimeForFileName(name);
}

ConversionKind? _kindFor(String fileName) {
  final ext = extensionOf(fileName);
  if (wordExtensions.contains(ext)) return ConversionKind.wordToPdf;
  if (ext == 'pdf') return ConversionKind.pdfToWord;
  return null;
}

/// Which conversion this platform can do for [fileName], or null.
ConversionKind? conversionFor(String fileName) =>
    kCanUseConverterApi ? _kindFor(fileName) : null;

/// "Report.docx" → "Report.pdf".
String convertedName(String fileName, ConversionKind kind) {
  final dot = fileName.lastIndexOf('.');
  final base = dot > 0 ? fileName.substring(0, dot) : fileName;
  return '$base.${kind.outputExtension}';
}

/// Converts [bytes] of [fileName] on the backend. Throws
/// [ConversionException] with a user-friendly message when the file can't
/// be converted. [onProgress] reports upload / converting / download.
Future<ConvertedFile> convertFile(
  String fileName,
  Uint8List bytes, {
  ConversionProgress? onProgress,
}) async {
  final kind = _kindFor(fileName);
  if (kind == null) {
    throw const ConversionException(
      'Only Word (.docx, .doc, .odt, .rtf) and PDF files can be converted.',
    );
  }

  try {
    final (name, out) = await convertOnServer(
      endpoint: kind.endpoint,
      fileName: fileName,
      bytes: bytes,
      outputExtension: kind.outputExtension,
      onProgress: onProgress,
    );
    return ConvertedFile(name, out);
  } on ConversionException {
    rethrow;
  } catch (e) {
    throw ConversionException(
      'Something went wrong while converting this file. ($e)',
    );
  }
}
