// ignore_for_file: deprecated_member_use

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:publishare/core/widgets/confirm_dialog.dart';
import 'package:publishare/core/widgets/item_views.dart';
import 'package:publishare/core/widgets/ui_kit.dart';
import 'package:publishare/features/apks/upload_apk_dialog.dart';
import 'package:publishare/core/theme/app_theme.dart';

typedef _Doc = QueryDocumentSnapshot<Map<String, dynamic>>;

/// Compares version strings like "1.10.2" vs "1.9" numerically,
/// segment by segment. Falls back to plain text comparison on ties.
int _compareVersions(String a, String b) {
  List<int> parts(String v) => RegExp(
    r'\d+',
  ).allMatches(v).map((m) => int.tryParse(m.group(0)!) ?? 0).toList();

  final pa = parts(a);
  final pb = parts(b);
  final length = pa.length > pb.length ? pa.length : pb.length;
  for (var i = 0; i < length; i++) {
    final x = i < pa.length ? pa[i] : 0;
    final y = i < pb.length ? pb[i] : 0;
    if (x != y) return x.compareTo(y);
  }
  return a.toLowerCase().compareTo(b.toLowerCase());
}

enum ApkSort implements SortChoice {
  newest('Newest first', Icons.schedule_rounded),
  oldest('Oldest first', Icons.history_rounded),
  nameAz('File name (A–Z)', Icons.sort_by_alpha_rounded),
  nameZa('File name (Z–A)', Icons.sort_by_alpha_rounded),
  versionHigh('Version (highest)', Icons.arrow_upward_rounded),
  versionLow('Version (lowest)', Icons.arrow_downward_rounded),
  largest('Size (largest)', Icons.data_usage_rounded),
  smallest('Size (smallest)', Icons.data_usage_rounded);

  @override
  final String label;
  @override
  final IconData icon;
  const ApkSort(this.label, this.icon);
}

class FolderDetailPage extends StatefulWidget {
  final String folderId;

  /// Known when opened from the folder list; null after a browser refresh,
  /// in which case the page looks it up.
  final String? folderName;
  const FolderDetailPage({super.key, required this.folderId, this.folderName});

  @override
  State<FolderDetailPage> createState() => _FolderDetailPageState();
}

class _FolderDetailPageState extends State<FolderDetailPage> {
  bool _uploading = false;
  double _uploadProgress = 0;
  String _uploadingName = '';
  bool _dragging = false;
  ApkSort _sort = ApkSort.newest;
  static const _viewPrefsKey = 'apkFiles';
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

  ViewItem _toViewItem(_Doc doc, {required bool isLatest}) {
    final data = doc.data();
    final version = data['version'] as String? ?? '-';
    final fileName = data['fileName'] as String? ?? '';
    final description = (data['description'] as String? ?? '').trim();
    final downloadUrl = data['downloadUrl'] as String?;
    final sizeBytes = data['sizeBytes'] as int? ?? 0;
    final timestamp = data['uploadedAt'] as Timestamp?;
    return ViewItem(
      id: doc.id,
      title: version,
      subtitle: fileName,
      description: description,
      icon: Icons.android_rounded,
      color: AppColors.teal,
      emphasize: isLatest,
      badge: isLatest ? Pill(label: 'Latest', color: AppColors.success) : null,
      type: 'APK',
      size: sizeBytes > 0 ? formatFileSize(sizeBytes) : null,
      date: timestamp != null
          ? friendlyDate(timestamp.toDate())
          : 'Uploading...',
      openLabel: 'View details',
      onOpen: () => _showDescription(doc),
      actions: [
        if (downloadUrl != null)
          ItemAction(
            icon: Icons.download_rounded,
            label: 'Download',
            onTap: () => _openDownload(downloadUrl),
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

  String _query = '';

  late final DocumentReference<Map<String, dynamic>> _folderRef =
      FirebaseFirestore.instance.collection('apkFolders').doc(widget.folderId);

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
              data['version'],
              data['fileName'],
              data['description'],
            ].any((v) => (v as String? ?? '').toLowerCase().contains(q));
          }).toList();

    String fileName(_Doc d) =>
        (d.data()['fileName'] as String? ?? '').toLowerCase();
    String version(_Doc d) => d.data()['version'] as String? ?? '';
    int size(_Doc d) => d.data()['sizeBytes'] as int? ?? 0;

    switch (_sort) {
      case ApkSort.newest:
        list.sort((a, b) => _uploadedAt(b).compareTo(_uploadedAt(a)));
      case ApkSort.oldest:
        list.sort((a, b) => _uploadedAt(a).compareTo(_uploadedAt(b)));
      case ApkSort.nameAz:
        list.sort((a, b) => fileName(a).compareTo(fileName(b)));
      case ApkSort.nameZa:
        list.sort((a, b) => fileName(b).compareTo(fileName(a)));
      case ApkSort.versionHigh:
        list.sort((a, b) => _compareVersions(version(b), version(a)));
      case ApkSort.versionLow:
        list.sort((a, b) => _compareVersions(version(a), version(b)));
      case ApkSort.largest:
        list.sort((a, b) => size(b).compareTo(size(a)));
      case ApkSort.smallest:
        list.sort((a, b) => size(a).compareTo(size(b)));
    }
    return list;
  }

  /// The most recently uploaded APK, regardless of the current sort.
  ///
  /// Uses a plain loop instead of `reduce`: Firestore's list is really a
  /// list of an internal subclass, and `reduce` with a closure returning
  /// the base type throws a TypeError at runtime on web.
  String? _latestId(List<_Doc> docs) {
    _Doc? latest;
    for (final doc in docs) {
      if (latest == null || _uploadedAt(doc).isAfter(_uploadedAt(latest))) {
        latest = doc;
      }
    }
    return latest?.id;
  }

  // ---------------------------------------------------------------------------
  // Upload
  // ---------------------------------------------------------------------------

  Future<void> _onUploadPressed({PlatformFile? initialFile}) async {
    final result = await showDialog<UploadApkResult>(
      context: context,
      builder: (_) => UploadApkDialog(initialFile: initialFile),
    );
    if (result == null) return;
    await _performUpload(result);
  }

  Future<void> _handleDroppedFiles(DropDoneDetails details) async {
    setState(() => _dragging = false);
    if (details.files.isEmpty) return;

    final dropped = details.files.first;
    if (!dropped.name.toLowerCase().endsWith('.apk')) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Only .apk files are supported.')),
        );
      }
      return;
    }

    final bytes = await dropped.readAsBytes();
    final platformFile = PlatformFile(
      name: dropped.name,
      size: bytes.length,
      bytes: bytes,
    );

    // Ask for a version and description, with the file already attached.
    await _onUploadPressed(initialFile: platformFile);
  }

  Future<void> _performUpload(UploadApkResult result) async {
    final safeFileName =
        '${DateTime.now().millisecondsSinceEpoch}_${result.file.name}';
    final storagePath = 'apks/${widget.folderId}/$safeFileName';
    final ref = FirebaseStorage.instance.ref(storagePath);

    setState(() {
      _uploading = true;
      _uploadProgress = 0;
      _uploadingName = result.file.name;
    });

    try {
      final uploadTask = ref.putData(
        result.file.bytes!,
        SettableMetadata(
          contentType: 'application/vnd.android.package-archive',
          // Forces browsers to save the file instead of trying to open
          // or preview it inline (which is the default for Storage URLs).
          contentDisposition: 'attachment; filename="${result.file.name}"',
        ),
      );

      uploadTask.snapshotEvents.listen((snapshot) {
        if (snapshot.totalBytes > 0 && mounted) {
          setState(() {
            _uploadProgress = snapshot.bytesTransferred / snapshot.totalBytes;
          });
        }
      });

      await uploadTask;
      final downloadUrl = await ref.getDownloadURL();

      await _filesRef.add({
        'version': result.version,
        'description': result.description,
        'fileName': result.file.name,
        'storagePath': storagePath,
        'downloadUrl': downloadUrl,
        'sizeBytes': result.file.size,
        'uploadedAt': FieldValue.serverTimestamp(),
      });

      await _folderRef.update({
        'fileCount': FieldValue.increment(1),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('${result.version} uploaded.')));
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
        title: 'Delete APK',
        message:
            'Delete version ${data['version']} (${data['fileName']})? This cannot be undone.',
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
      builder: (_) =>
          _ApkDescriptionDialog(data: doc.data()!, onDownload: _openDownload),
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
        section: 'Published APKs',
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
                  final latestId = all.length > 1 ? _latestId(all) : null;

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
                      items: [
                        for (final doc in visible)
                          _toViewItem(doc, isLatest: doc.id == latestId),
                      ],
                    );
                  }

                  return PageScrollLayout(
                    content: content,
                    placeholder: placeholder,
                    top: [
                      ListToolbar(
                        leading: Text(
                          '${all.length} APK${all.length == 1 ? '' : 's'} in this folder',
                          style: textTheme.bodyMedium,
                          overflow: TextOverflow.ellipsis,
                        ),
                        search: SearchField(
                          hintText: 'Search versions or files',
                          onChanged: (value) => setState(() => _query = value),
                        ),
                        sort: (compact) => SortMenuButton<ApkSort>(
                          value: _sort,
                          options: ApkSort.values,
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
                          label: const Text('Upload APK'),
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
                    label: 'Drop APK to upload',
                    hint: 'You\'ll add a version and notes next.',
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ApkDescriptionDialog extends StatelessWidget {
  final Map<String, dynamic> data;
  final void Function(String url) onDownload;
  const _ApkDescriptionDialog({required this.data, required this.onDownload});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final version = data['version'] as String? ?? '-';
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
            icon: Icons.android_rounded,
            color: AppColors.teal,
            size: 38,
            gradient: true,
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(version, overflow: TextOverflow.ellipsis)),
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
                  'No description was added for this version.',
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
      icon: Icons.android_rounded,
      color: AppColors.teal,
      title: 'No APKs in this folder yet',
      message: 'Upload an APK, or drag one onto this page.',
    );
  }
}
