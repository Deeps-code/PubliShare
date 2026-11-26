import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:publishare/features/convert/conversion_types.dart';
import 'package:publishare/features/convert/converter_api_config.dart';
import 'package:web/web.dart' as web;

/// Whether this platform can use the converter backend.
const bool kCanUseConverterApi = true;

/// Sends [bytes] of [fileName] to the backend [endpoint] (e.g.
/// `/api/pdf-to-word`) and returns the converted file's name and bytes.
/// Reports upload → converting → download through [onProgress].
///
/// Uses XMLHttpRequest rather than fetch because only XHR reports upload
/// progress (same approach as doc-converter/static/app.js).
Future<(String fileName, Uint8List bytes)> convertOnServer({
  required String endpoint,
  required String fileName,
  required Uint8List bytes,
  required String outputExtension,
  ConversionProgress? onProgress,
}) {
  if (bytes.length > kConverterMaxUploadMb * 1024 * 1024) {
    throw ConversionException('File is larger than $kConverterMaxUploadMb MB.');
  }

  final done = Completer<(String, Uint8List)>();
  final form = web.FormData()
    ..append('file', web.Blob(<JSAny>[bytes.toJS].toJS), fileName);

  final xhr = web.XMLHttpRequest()
    ..open('POST', '$kConverterApiBase$endpoint')
    ..responseType = 'arraybuffer'
    // A bit over the backend's 55 s conversion limit plus upload time.
    ..timeout = 120000;

  void fail(String message) {
    if (!done.isCompleted) done.completeError(ConversionException(message));
  }

  xhr.upload.onprogress = ((web.ProgressEvent e) {
    if (e.lengthComputable && e.total > 0) {
      onProgress?.call(ConversionStage.uploading, e.loaded / e.total);
    }
  }).toJS;
  xhr.upload.onload = ((web.Event _) {
    onProgress?.call(ConversionStage.converting, null);
  }).toJS;
  xhr.onprogress = ((web.ProgressEvent e) {
    onProgress?.call(
      ConversionStage.downloading,
      e.lengthComputable && e.total > 0 ? e.loaded / e.total : null,
    );
  }).toJS;
  xhr.onerror = ((web.Event _) {
    fail('Network error. Check your connection and try again.');
  }).toJS;
  xhr.ontimeout = ((web.Event _) {
    fail('The converter took too long to answer. Try again in a moment.');
  }).toJS;
  xhr.onload = ((web.Event _) {
    final body = _bytesOf(xhr.response);
    if (xhr.status != 200) {
      fail(_errorMessage(xhr.status, body, endpoint));
      return;
    }
    final base = fileName.replaceFirst(RegExp(r'\.[^.]+$'), '');
    final outName = _filenameFrom(
      xhr.getResponseHeader('Content-Disposition'),
      '$base.$outputExtension',
    );
    done.complete((outName, body));
  }).toJS;

  onProgress?.call(ConversionStage.uploading, 0);
  xhr.send(form);
  return done.future;
}

Uint8List _bytesOf(JSAny? response) {
  if (response == null || !response.isA<JSArrayBuffer>()) return Uint8List(0);
  return (response as JSArrayBuffer).toDart.asUint8List();
}

/// The backend answers errors as {"error": "..."}; anything else (e.g. a
/// gateway page) gets a message based on the status code.
String _errorMessage(int status, Uint8List body, String endpoint) {
  try {
    final json = jsonDecode(utf8.decode(body));
    if (json is Map && json['error'] is String) return json['error'] as String;
  } catch (_) {}
  return switch (status) {
    404 => 'The converter isn\'t set up yet. ($endpoint not found)',
    413 => 'File is larger than $kConverterMaxUploadMb MB.',
    429 || 503 => 'The converter is busy right now. Try again in a moment.',
    502 ||
    504 => 'The converter took too long to answer. Try again in a moment.',
    _ => 'Conversion failed (error $status). Try again.',
  };
}

/// File name from a Content-Disposition header, like app.js's filenameFrom.
String _filenameFrom(String? header, String fallback) {
  if (header == null) return fallback;
  final star = RegExp(
    r"filename\*=UTF-8''([^;]+)",
    caseSensitive: false,
  ).firstMatch(header);
  if (star != null) return Uri.decodeComponent(star.group(1)!);
  final plain = RegExp(
    r'filename="?([^";]+)"?',
    caseSensitive: false,
  ).firstMatch(header);
  return plain?.group(1) ?? fallback;
}
