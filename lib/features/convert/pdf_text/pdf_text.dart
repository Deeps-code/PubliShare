// Reads text (with position, size and bold/italic) out of a PDF.
// In the browser this uses Mozilla's pdf.js, bundled in web/pdfjs/.
// Other platforms get a stub that explains PDF → Word is web-only.
export 'pdf_text_stub.dart' if (dart.library.js_interop) 'pdf_text_web.dart';
