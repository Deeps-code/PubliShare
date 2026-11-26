// ignore_for_file: deprecated_member_use

import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:publishare/features/documents/file_types.dart';
import 'package:publishare/features/documents/preview/blob_frame.dart';
import 'package:publishare/core/widgets/ui_kit.dart';
import 'package:publishare/core/theme/app_theme.dart';

/// Files bigger than this aren't previewed — they'd be slow to load.
/// (Audio and video stream instead, so this doesn't apply to them.)
const int _maxPreviewBytes = 50 * 1024 * 1024;

/// Text longer than this is cut off in the preview to keep it responsive.
const int _maxPreviewChars = 200000;

/// Microsoft's online viewer refuses files above these sizes.
const int _maxOfficeBytes = 10 * 1024 * 1024;
const int _maxExcelBytes = 5 * 1024 * 1024;

bool _isCodeLike(String ext) =>
    const {'csv', 'json', 'log', 'xml', 'yaml', 'yml'}.contains(ext);

IconData _iconFor(FileKind kind) => switch (kind) {
  FileKind.pdf => Icons.picture_as_pdf_rounded,
  FileKind.image => Icons.image_rounded,
  FileKind.text => Icons.description_rounded,
  FileKind.audio => Icons.graphic_eq_rounded,
  FileKind.video => Icons.play_circle_rounded,
  FileKind.office => Icons.article_rounded,
  FileKind.unsupported => Icons.insert_drive_file_rounded,
};

/// Word/Excel/PowerPoint files are shown with Microsoft's free Office
/// viewer, since browsers can't open them on their own. The viewer
/// fetches the file from its download link.
String _officeViewerUrl(String fileUrl, {bool embed = true}) =>
    'https://view.officeapps.live.com/op/${embed ? 'embed' : 'view'}.aspx'
    '?src=${Uri.encodeComponent(fileUrl)}';

/// Opens a window that shows the file without downloading it.
Future<void> showFilePreview(
  BuildContext context, {
  required String title,
  required String fileName,
  required String? storagePath,
  required int sizeBytes,
  required String? downloadUrl,
  required void Function(String url) onDownload,
}) {
  return showDialog(
    context: context,
    builder: (_) => _FilePreviewDialog(
      title: title,
      fileName: fileName,
      storagePath: storagePath,
      sizeBytes: sizeBytes,
      downloadUrl: downloadUrl,
      onDownload: onDownload,
    ),
  );
}

class _FilePreviewDialog extends StatefulWidget {
  final String title;
  final String fileName;
  final String? storagePath;
  final int sizeBytes;
  final String? downloadUrl;
  final void Function(String url) onDownload;

  const _FilePreviewDialog({
    required this.title,
    required this.fileName,
    required this.storagePath,
    required this.sizeBytes,
    required this.downloadUrl,
    required this.onDownload,
  });

  @override
  State<_FilePreviewDialog> createState() => _FilePreviewDialogState();
}

class _FilePreviewDialogState extends State<_FilePreviewDialog> {
  late final String _ext = extensionOf(widget.fileName);
  late final FileKind _kind = kindForExtension(_ext);

  Uint8List? _bytes;
  Object? _error;
  bool _loading = false;

  /// Set when the browser's player can't handle this audio/video format.
  bool _mediaFailed = false;

  bool get _isMedia => _kind == FileKind.audio || _kind == FileKind.video;

  /// These are shown straight from the download link instead of being
  /// loaded into memory first.
  bool get _usesLink => _isMedia || _kind == FileKind.office;

  bool get _tooLarge => switch (_kind) {
    FileKind.audio || FileKind.video => false,
    FileKind.office =>
      widget.sizeBytes >
          (_ext.startsWith('xls') ? _maxExcelBytes : _maxOfficeBytes),
    _ => widget.sizeBytes > _maxPreviewBytes,
  };

  /// These need the browser's viewers; images and text work anywhere.
  bool get _needsBrowser => _kind == FileKind.pdf || _usesLink;

  bool get _canLoad =>
      _kind != FileKind.unsupported &&
      !_usesLink &&
      widget.storagePath != null &&
      !_tooLarge &&
      (!_needsBrowser || kCanEmbedBlob);

  @override
  void initState() {
    super.initState();
    if (_canLoad) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final bytes = await FirebaseStorage.instance
          .ref(widget.storagePath!)
          .getData(_maxPreviewBytes);
      if (!mounted) return;
      setState(() {
        _bytes = bytes;
        _loading = false;
        if (bytes == null) _error = 'The file came back empty.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _download() {
    final url = widget.downloadUrl;
    if (url != null) widget.onDownload(url);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final narrow = size.width < 640;

    return Dialog(
      insetPadding: EdgeInsets.all(narrow ? 8 : 32),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 1100,
        height: size.height * 0.9,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(context, narrow),
            const Divider(height: 1),
            Expanded(
              child: ColoredBox(
                color: AppColors.background,
                child: _buildBody(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, bool narrow) {
    final textTheme = Theme.of(context).textTheme;
    final VoidCallback? openInTab;
    if (!kCanEmbedBlob) {
      openInTab = null;
    } else if (_kind == FileKind.office && widget.downloadUrl != null) {
      final url = _officeViewerUrl(widget.downloadUrl!, embed: false);
      openInTab = () => openUrlInNewTab(url);
    } else if (_bytes != null && _kind != FileKind.text) {
      openInTab = () => openBytesInNewTab(_bytes!, mimeForExtension(_ext));
    } else {
      openInTab = null;
    }
    final canOpenInTab = openInTab != null;
    final subtitle = widget.sizeBytes > 0
        ? '${widget.fileName} • ${formatFileSize(widget.sizeBytes)}'
        : widget.fileName;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 8, 12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.accent.withOpacity(0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              _iconFor(_kind),
              color: AppColors.primaryDark,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.title.isEmpty ? widget.fileName : widget.title,
                  style: textTheme.titleMedium,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  subtitle,
                  style: textTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (canOpenInTab)
            narrow
                ? IconButton(
                    icon: const Icon(Icons.open_in_new_rounded, size: 20),
                    tooltip: 'Open in new tab',
                    onPressed: openInTab,
                  )
                : TextButton.icon(
                    onPressed: openInTab,
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: const Text('Open in new tab'),
                  ),
          if (widget.downloadUrl != null)
            IconButton(
              icon: const Icon(Icons.download_rounded, size: 20),
              tooltip: 'Download',
              onPressed: _download,
            ),
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 22),
            tooltip: 'Close',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_kind == FileKind.unsupported) {
      return _PreviewMessage(
        icon: Icons.visibility_off_outlined,
        title: _ext.isEmpty
            ? 'This file can\'t be previewed'
            : '.$_ext files can\'t be previewed',
        message:
            'Your browser can\'t display this type of file. Download it to open it in its own app.',
        actionLabel: widget.downloadUrl != null ? 'Download' : null,
        onAction: _download,
      );
    }
    if (_usesLink && widget.downloadUrl == null) {
      return const _PreviewMessage(
        icon: Icons.link_off_rounded,
        title: 'File link is missing',
        message: 'This file has no download link, so it can\'t be opened.',
        actionLabel: null,
        onAction: _noop,
      );
    }
    if (!_usesLink && widget.storagePath == null) {
      return _PreviewMessage(
        icon: Icons.link_off_rounded,
        title: 'File location is missing',
        message: 'This file has no storage path, so it can\'t be loaded.',
        actionLabel: widget.downloadUrl != null ? 'Download' : null,
        onAction: _download,
      );
    }
    if (_tooLarge) {
      return _PreviewMessage(
        icon: Icons.cloud_download_outlined,
        title: 'This file is too large to preview',
        message: _kind == FileKind.office
            ? 'The online viewer only opens ${_ext.startsWith('xls') ? 'spreadsheets' : 'documents'} up to ${formatFileSize(_ext.startsWith('xls') ? _maxExcelBytes : _maxOfficeBytes)}. Download it to open it in Word, Excel or PowerPoint.'
            : 'Files over ${formatFileSize(_maxPreviewBytes)} need to be downloaded.',
        actionLabel: widget.downloadUrl != null ? 'Download' : null,
        onAction: _download,
      );
    }
    if (_needsBrowser && !kCanEmbedBlob) {
      return _PreviewMessage(
        icon: Icons.language_rounded,
        title: 'Preview works in the web version',
        message: 'Open the file to view it in another app.',
        actionLabel: widget.downloadUrl != null ? 'Open file' : null,
        onAction: _download,
      );
    }
    if (_isMedia) {
      if (_mediaFailed) {
        return _PreviewMessage(
          icon: Icons.music_off_rounded,
          title:
              'This ${_kind == FileKind.video ? 'video' : 'recording'} can\'t be played here',
          message:
              'Your browser doesn\'t support this .$_ext file\'s format. Download it to play it in another app.',
          actionLabel: 'Download',
          onAction: _download,
        );
      }
      final player = MediaPlayer(
        url: widget.downloadUrl!,
        isVideo: _kind == FileKind.video,
        onError: () {
          if (mounted) setState(() => _mediaFailed = true);
        },
      );
      if (_kind == FileKind.video) return player;
      return _AudioCard(fileName: widget.fileName, player: player);
    }
    if (_kind == FileKind.office) {
      return UrlFrame(url: _officeViewerUrl(widget.downloadUrl!));
    }
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null || _bytes == null) {
      return _PreviewMessage(
        icon: Icons.error_outline_rounded,
        title: 'Couldn\'t load the preview',
        message:
            'If this happens for every file, the storage bucket probably needs CORS set up.\n\n$_error',
        actionLabel: 'Try again',
        onAction: _load,
      );
    }

    final bytes = _bytes!;
    switch (_kind) {
      case FileKind.image:
        return InteractiveViewer(
          maxScale: 5,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Image.memory(bytes, fit: BoxFit.contain),
            ),
          ),
        );
      case FileKind.text:
        return _TextPreview(bytes: bytes, monospace: _isCodeLike(_ext));
      case FileKind.pdf:
        return BlobFrame(bytes: bytes, mimeType: mimeForExtension(_ext));
      case FileKind.audio:
      case FileKind.video:
      case FileKind.office:
      case FileKind.unsupported:
        return const SizedBox.shrink();
    }
  }
}

void _noop() {}

/// A simple card with the browser's audio player, for voice recordings.
class _AudioCard extends StatelessWidget {
  final String fileName;
  final Widget player;
  const _AudioCard({required this.fileName, required this.player});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.08),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.graphic_eq_rounded,
                    size: 36,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  fileName,
                  style: Theme.of(context).textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                SizedBox(height: 54, width: double.infinity, child: player),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TextPreview extends StatelessWidget {
  final Uint8List bytes;
  final bool monospace;
  const _TextPreview({required this.bytes, required this.monospace});

  @override
  Widget build(BuildContext context) {
    var text = utf8.decode(bytes, allowMalformed: true);
    final truncated = text.length > _maxPreviewChars;
    if (truncated) text = text.substring(0, _maxPreviewChars);

    final style = monospace
        ? GoogleFonts.robotoMono(
            fontSize: 13,
            height: 1.55,
            color: AppColors.ink,
          )
        : Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: AppColors.ink, height: 1.65);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(text, style: style),
                if (truncated) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Preview cut off here. Download the file to see the rest.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PreviewMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback onAction;

  const _PreviewMessage({
    required this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.08),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 32, color: AppColors.primary),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                message,
                style: textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              if (actionLabel != null) ...[
                const SizedBox(height: 20),
                OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
