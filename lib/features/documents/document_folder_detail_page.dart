// ignore_for_file: deprecated_member_use

import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:publishare/core/widgets/confirm_dialog.dart';
import 'package:publishare/features/convert/converter.dart';
import 'package:publishare/features/documents/document_upload.dart';
import 'package:publishare/features/documents/file_preview_dialog.dart';
import 'package:publishare/features/documents/file_types.dart';
import 'package:publishare/core/widgets/item_views.dart';
import 'package:publishare/core/widgets/ui_kit.dart';
import 'package:publishare/features/documents/upload_document_dialog.dart';
import 'package:publishare/core/theme/app_theme.dart';

typedef _Doc = QueryDocumentSnapshot<Map<String, dynamic>>;

/// Picks an icon from the file extension so PDFs, sheets, images, etc.
/// are easy to tell apart at a glance.
IconData _iconForFile(String fileName) {
  final dot = fileName.lastIndexOf('.');
  final ext = dot >= 0 ? fileName.substring(dot + 1).toLowerCase() : '';
  return switch (ext) {
    'pdf' => Icons.picture_as_pdf_rounded,
    'doc' || 'docx' || 'txt' || 'rtf' || 'md' => Icons.description_rounded,
    'xls' || 'xlsx' || 'csv' => Icons.table_chart_rounded,
    'ppt' || 'pptx' => Icons.slideshow_rounded,
    'png' || 'jpg' || 'jpeg' || 'gif' || 'webp' => Icons.image_rounded,
    'zip' || 'rar' || '7z' => Icons.folder_zip_rounded,
    _ => switch (kindForExtension(ext)) {
      FileKind.audio => Icons.audiotrack_rounded,
      FileKind.video => Icons.movie_rounded,
      FileKind.text => Icons.description_rounded,
      _ => Icons.insert_drive_file_rounded,
    },
  };
}

/// Colour per file type, like the familiar app colours (red PDFs, green
/// sheets, orange slides), so the icon views are easy to scan.
Color _colorForFile(String fileName) {
  final ext = extensionOf(fileName);
  return switch (ext) {
    'pdf' => AppColors.danger,
    'doc' || 'docx' || 'rtf' => AppColors.primary,
    'xls' || 'xlsx' || 'csv' => AppColors.success,
    'ppt' || 'pptx' => AppColors.amber,
    'zip' || 'rar' || '7z' => AppColors.inkSoft,
    _ => switch (kindForExtension(ext)) {
      FileKind.image => AppColors.pink,
      FileKind.audio || FileKind.video => AppColors.teal,
      _ => AppColors.violet,
    },
  };
}

enum DocumentSort implements SortChoice {
  newest('Newest first', Icons.schedule_rounded),
  oldest('Oldest first', Icons.history_rounded),
  titleAz('Title (A–Z)', Icons.sort_by_alpha_rounded),
  titleZa('Title (Z–A)', Icons.sort_by_alpha_rounded),
  largest('Size (largest)', Icons.data_usage_rounded),
  smallest('Size (smallest)', Icons.data_usage_rounded);

  @override
  final String label;
  @override
  final IconData icon;
  const DocumentSort(this.label, this.icon);
}

class DocumentFolderDetailPage extends StatefulWidget {
  final String folderId;

  /// Known when opened from the folder list; null after a browser refresh,
  /// in which case the page looks it up.
  final String? folderName;
  const DocumentFolderDetailPage({
    super.key,
    required this.folderId,
    this.folderName,
  });

  @override
  State<DocumentFolderDetailPage> createState() =>
      _DocumentFolderDetailPageState();
}

class _DocumentFolderDetailPageState extends State<DocumentFolderDetailPage> {
  bool _uploading = false;
  double _uploadProgress = 0;
  String _uploadingName = '';
  bool _dragging = false;
  DocumentSort _sort = DocumentSort.newest;
  static const _viewPrefsKey = 'documentFiles';
  ViewMode _view = ViewModePrefs.get(_viewPrefsKey, ViewMode.content);

  late String? _folderName = widget.folderName;

  @override
  void initState() {
    super.initState();
    if (_folderName == null) {
      _folderRef.get().then((snap) {
        if (!mounted) return;
        setState(() {
          _folderName = snap.exists
              ? (snap.data()?['name'] as String? ?? 'Untitled')
              : 'Folder not found';
        });
      });
    }
  }

  void _setView(ViewMode mode) {
    setState(() => _view = mode);
    ViewModePrefs.set(_viewPrefsKey, mode);
  }

  ViewItem _toViewItem(_Doc doc) {
    final data = doc.data();
    final title = data['title'] as String? ?? '-';
    final fileName = data['fileName'] as String? ?? '';
    final description = (data['description'] as String? ?? '').trim();
    final downloadUrl = data['downloadUrl'] as String?;
    final sizeBytes = data['sizeBytes'] as int? ?? 0;
    final timestamp = data['uploadedAt'] as Timestamp?;
    final ext = extensionOf(fileName);
    return ViewItem(
      id: doc.id,
      title: title,
      subtitle: fileName,
      description: description,
      icon: _iconForFile(fileName),
      color: _colorForFile(fileName),
      type: ext.isEmpty ? 'File' : ext.toUpperCase(),
      size: sizeBytes > 0 ? formatFileSize(sizeBytes) : null,
      date: timestamp != null
          ? friendlyDate(timestamp.toDate())
          : 'Uploading...',
      // Tapping a file opens it, like clicking a file in a file browser.
      openLabel: 'Preview',
      onOpen: () => _preview(doc),
      actions: [
        ItemAction(
          icon: Icons.info_outline_rounded,
          label: 'Details',
          onTap: () => _showDescription(doc),
        ),
        if (downloadUrl != null)
          ItemAction(
            icon: Icons.download_rounded,
            label: 'Download',
            onTap: () => _openDownload(downloadUrl),
          ),
        if (conversionFor(fileName) case final kind?)
          ItemAction(
            icon: Icons.sync_alt_rounded,
            label: kind.actionLabel,
            onTap: () => _convert(doc, kind),
          ),
        ItemAction(
          icon: Icons.delete_outline_rounded,
          label: 'Delete',
          danger: true,
          onTap: () => _deleteFile(doc),
        ),
      ],
    );
  }

  /// Converts a Word file to PDF (or a PDF to Word) and saves the result
  /// as a new file in this same folder.
  Future<void> _convert(_Doc doc, ConversionKind kind) async {
    if (_uploading) return;
    final data = doc.data();
    final fileName = data['fileName'] as String? ?? 'file';
    final title = data['title'] as String? ?? fileName;
    final storagePath = data['storagePath'] as String?;
    if (storagePath == null) return;

    setState(() {
      _uploading = true;
      _uploadProgress = 0;
      _uploadingName = '${kind.label}: $fileName';
    });
    final messenger = ScaffoldMessenger.of(context);
    ConvertedFile converted;
    try {
      final bytes = await FirebaseStorage.instance
          .ref(storagePath)
          .getData(100 * 1024 * 1024);
      if (bytes == null) throw const ConversionException('File is empty.');
      converted = await convertFile(
        fileName,
        bytes,
        onProgress: (stage, fraction) {
          if (mounted && stage == ConversionStage.uploading) {
            setState(() => _uploadProgress = fraction ?? 0);
          }
        },
      );
    } on ConversionException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      if (mounted) setState(() => _uploading = false);
      return;
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Conversion failed: $e')));
      if (mounted) setState(() => _uploading = false);
      return;
    }
    if (!mounted) return;

    // Upload shows its own progress and messages, and clears _uploading.
    await _uploadBytes(
      fileName: converted.name,
      bytes: converted.bytes,
      title: '$title (${kind.outputExtension.toUpperCase()})',
      description: 'Converted from $fileName.',
    );
  }

  String _query = '';

  late final DocumentReference<Map<String, dynamic>> _folderRef =
      FirebaseFirestore.instance
          .collection('documentFolders')
          .doc(widget.folderId);

  late final CollectionReference<Map<String, dynamic>> _filesRef = _folderRef
      .collection('files');

  // Created once so search typing and upload progress don't resubscribe.
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _filesStream =
      _filesRef.snapshots();

  // ---------------------------------------------------------------------------
  // Filtering + sorting (client-side, no extra indexes needed)
  // ---------------------------------------------------------------------------

  // Pending uploads have a null server timestamp; treat them as "now".
  static DateTime _uploadedAt(_Doc d) =>
      (d.data()['uploadedAt'] as Timestamp?)?.toDate() ?? DateTime.now();

  List<_Doc> _visibleDocs(List<_Doc> docs) {
    final q = _query.trim().toLowerCase();
    final list = q.isEmpty
        ? [...docs]
        : docs.where((d) {
            final data = d.data();
            return [
              data['title'],
              data['fileName'],
              data['description'],
            ].any((v) => (v as String? ?? '').toLowerCase().contains(q));
          }).toList();

    String title(_Doc d) => (d.data()['title'] as String? ?? '').toLowerCase();
    int size(_Doc d) => d.data()['sizeBytes'] as int? ?? 0;

    switch (_sort) {
      case DocumentSort.newest:
        list.sort((a, b) => _uploadedAt(b).compareTo(_uploadedAt(a)));
      case DocumentSort.oldest:
        list.sort((a, b) => _uploadedAt(a).compareTo(_uploadedAt(b)));
      case DocumentSort.titleAz:
        list.sort((a, b) => title(a).compareTo(title(b)));
      case DocumentSort.titleZa:
        list.sort((a, b) => title(b).compareTo(title(a)));
      case DocumentSort.largest:
        list.sort((a, b) => size(b).compareTo(size(a)));
      case DocumentSort.smallest:
        list.sort((a, b) => size(a).compareTo(size(b)));
    }
    return list;
  }

  // ---------------------------------------------------------------------------
  // Upload
  // ---------------------------------------------------------------------------

  Future<void> _onUploadPressed({PlatformFile? initialFile}) async {
    final result = await showDialog<UploadDocumentResult>(
      context: context,
      builder: (_) => UploadDocumentDialog(initialFile: initialFile),
    );
    if (result == null) return;
    await _performUpload(result);
  }

  Future<void> _handleDroppedFiles(DropDoneDetails details) async {
    setState(() => _dragging = false);
    if (details.files.isEmpty) return;

    final dropped = details.files.first;
    final bytes = await dropped.readAsBytes();
    final platformFile = PlatformFile(
      name: dropped.name,
      size: bytes.length,
      bytes: bytes,
    );

    await _onUploadPressed(initialFile: platformFile);
  }

  Future<void> _performUpload(UploadDocumentResult result) => _uploadBytes(
    fileName: result.file.name,
    bytes: result.file.bytes!,
    title: result.title,
    description: result.description,
  );

  Future<void> _uploadBytes({
    required String fileName,
    required Uint8List bytes,
    required String title,
    String description = '',
  }) async {
    setState(() {
      _uploading = true;
      _uploadProgress = 0;
      _uploadingName = fileName;
    });

    try {
      await uploadDocumentToFolder(
        folderId: widget.folderId,
        fileName: fileName,
        bytes: bytes,
        title: title,
        description: description,
        onProgress: (p) {
          if (mounted) setState(() => _uploadProgress = p);
        },
      );

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('"$title" uploaded.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Upload failed: $e')));
      }
    } finally {
      if (mounted) {
        setState(() {
          _uploading = false;
          _uploadProgress = 0;
        });
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Delete / download / description
  // ---------------------------------------------------------------------------

  Future<void> _deleteFile(DocumentSnapshot<Map<String, dynamic>> doc) async {
    final data = doc.data()!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => ConfirmDialog(
        title: 'Delete file',
        message:
            'Delete "${data['title']}" (${data['fileName']})? This cannot be undone.',
      ),
    );
    if (confirmed != true) return;

    try {
      final storagePath = data['storagePath'] as String?;
      if (storagePath != null) {
        await FirebaseStorage.instance.ref(storagePath).delete();
      }
      await doc.reference.delete();
      await _folderRef.update({
        'fileCount': FieldValue.increment(-1),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to delete: $e')));
      }
    }
  }

  Future<void> _openDownload(String url) async {
    final uri = Uri.parse(url);
    final launched = await launchUrl(
      uri,
      mode: LaunchMode.platformDefault,
      webOnlyWindowName: '_blank',
    );
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the download link.')),
      );
    }
  }

  void _showDescription(DocumentSnapshot<Map<String, dynamic>> doc) {
    showDialog(
      context: context,
      builder: (_) => _DocumentDescriptionDialog(
        data: doc.data()!,
        onDownload: _openDownload,
        onPreview: () => _preview(doc),
      ),
    );
  }

  /// Opens the file inside the app, without downloading it.
  void _preview(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data()!;
    showFilePreview(
      context,
      title: data['title'] as String? ?? '',
      fileName: data['fileName'] as String? ?? '',
      storagePath: data['storagePath'] as String?,
      sizeBytes: data['sizeBytes'] as int? ?? 0,
      downloadUrl: data['downloadUrl'] as String?,
      onDownload: _openDownload,
    );
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: breadcrumbAppBar(
        context,
        section: 'Documents',
        title: _folderName ?? '',
      ),
      body: DropTarget(
        onDragDone: _handleDroppedFiles,
        onDragEntered: (_) => setState(() => _dragging = true),
        onDragExited: (_) => setState(() => _dragging = false),
        child: Stack(
          fit: StackFit.expand,
          children: [
            PageFrame(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _filesStream,
                builder: (context, snapshot) {
                  final all = snapshot.data?.docs ?? <_Doc>[];
                  final visible = _visibleDocs(all);

                  Widget? content;
                  Widget? placeholder;
                  if (snapshot.hasError) {
                    placeholder = Center(
                      child: Text('Something went wrong: ${snapshot.error}'),
                    );
                  } else if (snapshot.connectionState ==
                          ConnectionState.waiting &&
                      !snapshot.hasData) {
                    placeholder = const Center(
                      child: CircularProgressIndicator(),
                    );
                  } else if (all.isEmpty) {
                    placeholder = const _EmptyFilesState();
                  } else if (visible.isEmpty) {
                    placeholder = NoResults(query: _query.trim());
                  } else {
                    content = ItemCollectionView(
                      mode: _view,
                      dateLabel: 'Uploaded',
                      items: visible.map(_toViewItem).toList(),
                    );
                  }

                  return PageScrollLayout(
                    content: content,
                    placeholder: placeholder,
                    top: [
                      ListToolbar(
                        leading: Text(
                          '${all.length} file${all.length == 1 ? '' : 's'} in this folder',
                          style: textTheme.bodyMedium,
                          overflow: TextOverflow.ellipsis,
                        ),
                        search: SearchField(
                          hintText: 'Search titles or files',
                          onChanged: (value) => setState(() => _query = value),
                        ),
                        sort: (compact) => SortMenuButton<DocumentSort>(
                          value: _sort,
                          options: DocumentSort.values,
                          compact: compact,
                          onChanged: (value) => setState(() => _sort = value),
                        ),
                        view: (compact) => ViewMenuButton(
                          value: _view,
                          compact: compact,
                          onChanged: _setView,
                        ),
                        action: ElevatedButton.icon(
                          style: kToolbarButtonStyle,
                          onPressed: _uploading
                              ? null
                              : () => _onUploadPressed(),
                          icon: const Icon(Icons.upload_rounded, size: 18),
                          label: const Text('Upload document'),
                        ),
                      ),
                      if (_uploading) ...[
                        const SizedBox(height: 16),
                        UploadProgressBanner(
                          fileName: _uploadingName,
                          progress: _uploadProgress,
                        ),
                      ],
                      const SizedBox(height: 18),
                    ],
                  );
                },
              ),
            ),
            if (_dragging)
              const Positioned.fill(
                child: IgnorePointer(
                  child: DropOverlay(
                    label: 'Drop file to upload',
                    hint: 'You\'ll add a title and description next.',
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DocumentDescriptionDialog extends StatelessWidget {
  final Map<String, dynamic> data;
  final void Function(String url) onDownload;
  final VoidCallback onPreview;
  const _DocumentDescriptionDialog({
    required this.data,
    required this.onDownload,
    required this.onPreview,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final title = data['title'] as String? ?? '-';
    final fileName = data['fileName'] as String? ?? '';
    final description = (data['description'] as String? ?? '').trim();
    final downloadUrl = data['downloadUrl'] as String?;
    final sizeBytes = data['sizeBytes'] as int? ?? 0;
    final timestamp = data['uploadedAt'] as Timestamp?;
    final uploadedAt = timestamp != null
        ? DateFormat('MMM d, yyyy \u2022 h:mm a').format(timestamp.toDate())
        : 'Uploading...';

    return AlertDialog(
      title: Row(
        children: [
          IconBadge(
            icon: _iconForFile(fileName),
            color: AppColors.violet,
            size: 38,
            gradient: true,
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(title, overflow: TextOverflow.ellipsis)),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, minWidth: 300),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(fileName, style: textTheme.bodyMedium),
              const SizedBox(height: 2),
              Text(
                '${sizeBytes > 0 ? '${formatFileSize(sizeBytes)}  •  ' : ''}$uploadedAt',
                style: textTheme.bodySmall,
              ),
              const Divider(height: 28),
              Text('Description', style: textTheme.titleSmall),
              const SizedBox(height: 8),
              if (description.isEmpty)
                Text(
                  'No description was added for this file.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.muted,
                    fontStyle: FontStyle.italic,
                  ),
                )
              else
                SelectableText(
                  description,
                  style: textTheme.bodyMedium?.copyWith(
                    height: 1.6,
                    color: AppColors.ink,
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        TextButton.icon(
          onPressed: () {
            Navigator.of(context).pop();
            onPreview();
          },
          icon: const Icon(Icons.visibility_outlined, size: 18),
          label: const Text('Preview'),
        ),
        if (downloadUrl != null)
          ElevatedButton.icon(
            onPressed: () {
              Navigator.of(context).pop();
              onDownload(downloadUrl);
            },
            icon: const Icon(Icons.download_rounded, size: 18),
            label: const Text('Download'),
          ),
      ],
    );
  }
}

class _EmptyFilesState extends StatelessWidget {
  const _EmptyFilesState();

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.note_add_rounded,
      color: AppColors.violet,
      title: 'No files in this folder yet',
      message: 'Upload a document, or drag one onto this page.',
    );
  }
}
