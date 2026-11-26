import 'dart:typed_data';

import 'package:publishare/features/convert/conversion_types.dart';

/// Whether this platform can use the converter backend.
const bool kCanUseConverterApi = false;

Future<(String fileName, Uint8List bytes)> convertOnServer({
  required String endpoint,
  required String fileName,
  required Uint8List bytes,
  required String outputExtension,
  ConversionProgress? onProgress,
}) async {
  throw const ConversionException(
    'Converting files is available in the web version of PubliShare.',
  );
}
