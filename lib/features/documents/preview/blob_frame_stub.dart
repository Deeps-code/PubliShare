import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

/// Embedded PDF/video/audio previews only work in the web build.
const bool kCanEmbedBlob = false;

class BlobFrame extends StatelessWidget {
  final Uint8List bytes;
  final String mimeType;
  const BlobFrame({super.key, required this.bytes, required this.mimeType});

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

void openBytesInNewTab(Uint8List bytes, String mimeType) {}

class MediaPlayer extends StatelessWidget {
  final String url;
  final bool isVideo;
  final VoidCallback? onError;
  const MediaPlayer({
    super.key,
    required this.url,
    required this.isVideo,
    this.onError,
  });

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class UrlFrame extends StatelessWidget {
  final String url;
  const UrlFrame({super.key, required this.url});

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

void openUrlInNewTab(String url) {}

/// Desktop/mobile: asks where to save the file.
Future<void> downloadBytes(
  Uint8List bytes,
  String fileName,
  String mimeType,
) async {
  await FilePicker.platform.saveFile(fileName: fileName, bytes: bytes);
}
