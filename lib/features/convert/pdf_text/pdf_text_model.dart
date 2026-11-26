/// Shared types for the converters.
library;

/// Thrown when a file can't be converted, with a message for the user.
class ConversionException implements Exception {
  final String message;
  const ConversionException(this.message);
  @override
  String toString() => message;
}

/// One piece of text on a PDF page, as positioned by the PDF.
class PdfTextRun {
  final String text;

  /// Left edge, in points from the left of the page.
  final double x;

  /// Text baseline, in points from the TOP of the page.
  final double baseline;
  final double width;
  final double size;
  final bool bold;
  final bool italic;

  /// Font family as Word knows it, e.g. "Arial", or '' if unknown.
  final String fontFamily;

  const PdfTextRun({
    required this.text,
    required this.x,
    required this.baseline,
    required this.width,
    required this.size,
    required this.bold,
    required this.italic,
    this.fontFamily = '',
  });
}

/// Turns a PDF's internal font name into a family name Word recognises:
/// "ABCDEF+Arial-BoldMT" → "Arial", "TimesNewRomanPS-ItalicMT" →
/// "Times New Roman", "SegoeUI-Semibold" → "Segoe UI".
String familyFromPdfFontName(String name) {
  var n = name.contains('+') ? name.substring(name.indexOf('+') + 1) : name;
  n = n.split(RegExp(r'[-,]')).first;
  n = n.replaceAll(RegExp(r'(PSMT|MT|PS)$'), '');
  const known = {
    'Helvetica': 'Arial',
    'Arial': 'Arial',
    'TimesNewRoman': 'Times New Roman',
    'Times': 'Times New Roman',
    'CourierNew': 'Courier New',
    'Courier': 'Courier New',
  };
  if (known.containsKey(n)) return known[n]!;
  // "SegoeUI" → "Segoe UI", "OpenSans" → "Open Sans".
  return n
      .replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}')
      .replaceAllMapped(
        RegExp(r'([A-Z]+)([A-Z][a-z])'),
        (m) => '${m[1]} ${m[2]}',
      )
      .trim();
}

class PdfPageText {
  final double width;
  final double height;
  final List<PdfTextRun> runs;
  const PdfPageText(this.width, this.height, this.runs);
}
