import 'dart:typed_data';

import 'package:publishare/features/convert/pdf_text/pdf_text_model.dart';

/// Whether this platform can read text from PDFs.
const bool kCanReadPdfText = false;

Future<List<PdfPageText>> extractPdfText(Uint8List bytes) async {
  throw const ConversionException(
    'PDF → Word is available in the web version of PubliShare.',
  );
}
