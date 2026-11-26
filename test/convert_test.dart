import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:publishare/features/convert/converter.dart';

/// Both conversions run on the converter backend (./converter-api, which
/// has its own end-to-end checks). These tests cover the app-side routing.
void main() {
  test('each file type maps to the right conversion and endpoint', () {
    expect(
      convertedName('Permit.docx', ConversionKind.wordToPdf),
      'Permit.pdf',
    );
    expect(
      convertedName('Permit.pdf', ConversionKind.pdfToWord),
      'Permit.docx',
    );
    expect(ConversionKind.wordToPdf.endpoint, '/api/word-to-pdf');
    expect(ConversionKind.pdfToWord.endpoint, '/api/pdf-to-word');
    expect(wordExtensions, containsAll(['docx', 'doc', 'odt', 'rtf']));
  });

  test('unsupported files get a clear message', () async {
    await expectLater(
      convertFile('photo.png', Uint8List.fromList([1, 2, 3])),
      throwsA(
        isA<ConversionException>().having(
          (e) => e.message,
          'message',
          contains('Only Word'),
        ),
      ),
    );
  });

  test('conversions go to the backend client', () async {
    // Tests run outside a browser, where the backend client is a stub
    // that explains converting needs the website.
    expect(conversionFor('report.pdf'), isNull);
    expect(conversionFor('report.docx'), isNull);
    for (final name in ['report.pdf', 'report.docx', 'old.doc']) {
      await expectLater(
        convertFile(name, Uint8List.fromList(utf8.encode('x'))),
        throwsA(
          isA<ConversionException>().having(
            (e) => e.message,
            'message',
            contains('web version'),
          ),
        ),
      );
    }
  });
}
