import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

/// In the browser we can hand file bytes to the browser's own viewers
/// (PDF viewer, video/audio player) through a temporary blob: URL.
const bool kCanEmbedBlob = true;

String _createBlobUrl(Uint8List bytes, String mimeType) {
  final blob = web.Blob(
    <JSAny>[bytes.toJS].toJS,
    web.BlobPropertyBag(type: mimeType),
  );
  return web.URL.createObjectURL(blob);
}

/// Shows file bytes inside the app using the browser's built-in viewer.
class BlobFrame extends StatefulWidget {
  final Uint8List bytes;
  final String mimeType;
  const BlobFrame({super.key, required this.bytes, required this.mimeType});

  @override
  State<BlobFrame> createState() => _BlobFrameState();
}

class _BlobFrameState extends State<BlobFrame> {
  late final String _url = _createBlobUrl(widget.bytes, widget.mimeType);

  @override
  void dispose() {
    // Free the memory held by the temporary URL.
    web.URL.revokeObjectURL(_url);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return HtmlElementView.fromTagName(
      tagName: 'iframe',
      onElementCreated: (element) {
        final frame = element as web.HTMLIFrameElement;
        frame.src = _url;
        frame.style.border = 'none';
        frame.style.width = '100%';
        frame.style.height = '100%';
      },
    );
  }
}

/// Opens the file in a new browser tab, for full-screen reading.
void openBytesInNewTab(Uint8List bytes, String mimeType) {
  final url = _createBlobUrl(bytes, mimeType);
  web.window.open(url, '_blank');
  // Give the new tab time to load before releasing the URL.
  Future.delayed(
    const Duration(minutes: 1),
    () => web.URL.revokeObjectURL(url),
  );
}

/// Plays audio or video straight from its link using the browser's own
/// player. It streams, so big files start playing right away and can be
/// skipped through without downloading the whole thing first.
class MediaPlayer extends StatelessWidget {
  final String url;
  final bool isVideo;

  /// Called if the browser can't play this file (e.g. an unusual codec).
  final VoidCallback? onError;

  const MediaPlayer({
    super.key,
    required this.url,
    required this.isVideo,
    this.onError,
  });

  @override
  Widget build(BuildContext context) {
    return HtmlElementView.fromTagName(
      key: ValueKey(url),
      tagName: isVideo ? 'video' : 'audio',
      onElementCreated: (element) {
        final media = element as web.HTMLMediaElement;
        media.controls = true;
        media.preload = 'metadata';
        media.style.width = '100%';
        media.style.height = '100%';
        if (isVideo) {
          media.style.backgroundColor = 'black';
          media.style.objectFit = 'contain';
          (media as web.HTMLVideoElement).playsInline = true;
        }
        media.onerror = ((web.Event _) => onError?.call()).toJS;
        media.src = url;
      },
    );
  }
}

/// Shows a web page (e.g. an online document viewer) inside the app.
class UrlFrame extends StatelessWidget {
  final String url;
  const UrlFrame({super.key, required this.url});

  @override
  Widget build(BuildContext context) {
    return HtmlElementView.fromTagName(
      key: ValueKey(url),
      tagName: 'iframe',
      onElementCreated: (element) {
        final frame = element as web.HTMLIFrameElement;
        frame.src = url;
        frame.style.border = 'none';
        frame.style.width = '100%';
        frame.style.height = '100%';
      },
    );
  }
}

void openUrlInNewTab(String url) => web.window.open(url, '_blank');

/// Saves bytes to the user's Downloads folder, like a normal file download.
Future<void> downloadBytes(
  Uint8List bytes,
  String fileName,
  String mimeType,
) async {
  final url = _createBlobUrl(bytes, mimeType);
  final link = web.HTMLAnchorElement()
    ..href = url
    ..download = fileName
    ..style.display = 'none';
  web.document.body!.append(link);
  link.click();
  link.remove();
  Future.delayed(
    const Duration(minutes: 1),
    () => web.URL.revokeObjectURL(url),
  );
}
