// ignore_for_file: deprecated_member_use

import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:publishare/core/theme/app_theme.dart';
import 'package:publishare/core/widgets/ui_kit.dart';
import 'package:publishare/features/convert/converter.dart';
import 'package:publishare/features/convert/converter_api_config.dart';
import 'package:publishare/features/documents/document_upload.dart';
import 'package:publishare/features/documents/preview/blob_frame.dart';

/// The Convert tab: Word → PDF and PDF → Word, done in the browser.
class ConvertPage extends StatefulWidget {
  const ConvertPage({super.key});

  @override
  State<ConvertPage> createState() => _ConvertPageState();
}

enum _Status { converting, done, failed }

class _Job {
  final int id;
  final String inputName;
  final ConversionKind? kind;
  _Status status = _Status.converting;
  ConvertedFile? result;
  String? error;

  /// Server conversion progress (PDF → Word): stage and 0–1 if known.
  ConversionStage? stage;
  double? stageProgress;

  /// Saving into a documents folder.
  double? saveProgress;
  String? savedFolderId;
  String? savedFolderName;

  _Job(this.id, this.inputName, this.kind);
}

class _ConvertPageState extends State<ConvertPage> {
  final List<_Job> _jobs = [];
  var _nextId = 0;
  bool _dragging = false;

  // ---------------------------------------------------------------------------
  // Adding files
  // ---------------------------------------------------------------------------

  Future<void> _pickFiles() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const [...wordExtensions, 'pdf'],
      allowMultiple: true,
      withData: true,
    );
    if (picked == null) return;
    for (final f in picked.files) {
      if (f.bytes != null) _start(f.name, f.bytes!);
    }
  }

  Future<void> _onDrop(DropDoneDetails details) async {
    setState(() => _dragging = false);
    for (final f in details.files) {
      _start(f.name, await f.readAsBytes());
    }
  }

  Future<void> _start(String name, Uint8List bytes) async {
    final job = _Job(_nextId++, name, _kindForName(name));
    setState(() => _jobs.insert(0, job));
    try {
      job.result = await convertFile(
        name,
        bytes,
        onProgress: (stage, fraction) {
          if (!mounted) return;
          setState(() {
            job.stage = stage;
            job.stageProgress = fraction;
          });
        },
      );
      job.status = _Status.done;
    } on ConversionException catch (e) {
      job.status = _Status.failed;
      job.error = e.message;
    }
    if (mounted) setState(() {});
  }

  ConversionKind? _kindForName(String name) {
    final ext = name.toLowerCase().split('.').last;
    if (wordExtensions.contains(ext)) return ConversionKind.wordToPdf;
    if (ext == 'pdf') return ConversionKind.pdfToWord;
    return null;
  }

  // ---------------------------------------------------------------------------
  // Results
  // ---------------------------------------------------------------------------

  void _download(_Job job) {
    final r = job.result!;
    downloadBytes(r.bytes, r.name, r.mimeType);
  }

  Future<void> _saveToFolder(_Job job) async {
    final folder = await showDialog<(String, String)>(
      context: context,
      builder: (_) => const _FolderPickerDialog(),
    );
    if (folder == null || !mounted) return;
    final (folderId, folderName) = folder;
    final r = job.result!;

    setState(() => job.saveProgress = 0);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final dot = r.name.lastIndexOf('.');
      await uploadDocumentToFolder(
        folderId: folderId,
        fileName: r.name,
        bytes: r.bytes,
        title: dot > 0 ? r.name.substring(0, dot) : r.name,
        description: 'Converted from ${job.inputName}.',
        onProgress: (p) {
          if (mounted) setState(() => job.saveProgress = p);
        },
      );
      job.savedFolderId = folderId;
      job.savedFolderName = folderName;
      messenger.showSnackBar(
        SnackBar(content: Text('Saved "${r.name}" to $folderName.')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Couldn\'t save: $e')));
    } finally {
      if (mounted) setState(() => job.saveProgress = null);
    }
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return DropTarget(
      onDragDone: _onDrop,
      onDragEntered: (_) => setState(() => _dragging = true),
      onDragExited: (_) => setState(() => _dragging = false),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 640;
          final side = narrow ? 16.0 : 28.0;
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(side, narrow ? 16 : 28, side, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Convert',
                  style: textTheme.headlineMedium?.copyWith(
                    fontSize: narrow ? 24 : 28,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Turn Word documents into PDFs, and PDFs into editable '
                  'Word files.',
                  style: textTheme.bodyMedium,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      Icons.lock_outline_rounded,
                      size: 15,
                      color: AppColors.success,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Files are sent to our own converter to be converted '
                        'and deleted from it straight after.',
                        style: textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                _DropZone(
                  dragging: _dragging,
                  narrow: narrow,
                  onPick: _pickFiles,
                ),
                const SizedBox(height: 16),
                _ModeCards(narrow: narrow),
                if (_jobs.isNotEmpty) ...[
                  const SizedBox(height: 30),
                  Row(
                    children: [
                      Expanded(
                        child: Text('Conversions', style: textTheme.titleLarge),
                      ),
                      TextButton(
                        onPressed: () => setState(
                          () => _jobs.removeWhere(
                            (j) => j.status != _Status.converting,
                          ),
                        ),
                        child: const Text('Clear finished'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  for (final job in _jobs) ...[
                    _JobRow(
                      key: ValueKey(job.id),
                      job: job,
                      onDownload: () => _download(job),
                      onSave: () => _saveToFolder(job),
                      onOpenFolder: () => context.go(
                        '/documents/${job.savedFolderId}',
                        extra: job.savedFolderName,
                      ),
                      onRemove: () => setState(() => _jobs.remove(job)),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _DropZone extends StatelessWidget {
  final bool dragging;
  final bool narrow;
  final VoidCallback onPick;
  const _DropZone({
    required this.dragging,
    required this.narrow,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: EdgeInsets.symmetric(horizontal: 24, vertical: narrow ? 28 : 40),
      decoration: BoxDecoration(
        color: dragging
            ? AppColors.primary.withOpacity(AppColors.isDark ? 0.14 : 0.06)
            : AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(
          color: dragging ? AppColors.primary : AppColors.borderStrong,
          width: dragging ? 2 : 1.2,
        ),
        boxShadow: AppShadows.sm,
      ),
      child: Column(
        children: [
          IconBadge(
            icon: dragging
                ? Icons.file_download_rounded
                : Icons.sync_alt_rounded,
            size: 56,
            gradient: true,
          ),
          const SizedBox(height: 16),
          Text(
            dragging ? 'Drop to convert' : 'Drop a Word or PDF file here',
            style: textTheme.titleMedium?.copyWith(fontSize: 17),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            'Word files become PDFs, PDFs become Word files.',
            style: textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 18),
          ElevatedButton.icon(
            style: kToolbarButtonStyle,
            onPressed: onPick,
            icon: const Icon(Icons.upload_file_rounded, size: 18),
            label: const Text('Choose files'),
          ),
          const SizedBox(height: 10),
          Text(
            '.docx .doc .odt .rtf and .pdf, several at once',
            style: textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// What each direction keeps, so people know what to expect.
class _ModeCards extends StatelessWidget {
  final bool narrow;
  const _ModeCards({required this.narrow});

  @override
  Widget build(BuildContext context) {
    final cards = [
      _ModeCard(
        from: Icons.description_rounded,
        fromColor: AppColors.primary,
        to: Icons.picture_as_pdf_rounded,
        toColor: AppColors.danger,
        title: 'Word → PDF',
        keeps:
            'The full layout: fonts, tables, boxes, shading, images, headers '
            'and footers.',
        limits:
            'Uncommon custom fonts are replaced by similar ones. Up to '
            '$kConverterMaxUploadMb MB.',
      ),
      _ModeCard(
        from: Icons.picture_as_pdf_rounded,
        fromColor: AppColors.danger,
        to: Icons.description_rounded,
        toColor: AppColors.primary,
        title: 'PDF → Word',
        keeps: 'Text, paragraphs, tables, images and layout.',
        limits:
            'Works best with PDFs made from Word or Google Docs. Scanned PDFs '
            'come back as images. Up to $kConverterMaxUploadMb MB.',
      ),
    ];
    if (narrow) {
      return Column(children: [cards[0], const SizedBox(height: 12), cards[1]]);
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: cards[0]),
          const SizedBox(width: 14),
          Expanded(child: cards[1]),
        ],
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  final IconData from, to;
  final Color fromColor, toColor;
  final String title, keeps, limits;
  const _ModeCard({
    required this.from,
    required this.fromColor,
    required this.to,
    required this.toColor,
    required this.title,
    required this.keeps,
    required this.limits,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    Widget line(IconData icon, Color color, String text) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 15, color: color),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: textTheme.bodySmall)),
        ],
      ),
    );

    return HoverCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(icon: from, color: fromColor, size: 34),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  size: 16,
                  color: AppColors.subtle,
                ),
              ),
              IconBadge(icon: to, color: toColor, size: 34),
              const SizedBox(width: 12),
              Expanded(child: Text(title, style: textTheme.titleMedium)),
            ],
          ),
          const SizedBox(height: 6),
          line(Icons.check_circle_outline_rounded, AppColors.success, keeps),
          line(Icons.info_outline_rounded, AppColors.muted, limits),
        ],
      ),
    );
  }
}

class _JobRow extends StatelessWidget {
  final _Job job;
  final VoidCallback onDownload, onSave, onOpenFolder, onRemove;
  const _JobRow({
    super.key,
    required this.job,
    required this.onDownload,
    required this.onSave,
    required this.onOpenFolder,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final toPdf = job.kind == ConversionKind.wordToPdf;
    final saving = job.saveProgress != null;

    final status = switch (job.status) {
      _Status.converting => Text(switch (job.stage) {
        ConversionStage.uploading =>
          'Uploading… ${((job.stageProgress ?? 0) * 100).round()}%',
        ConversionStage.converting => 'Converting on the server…',
        ConversionStage.downloading => 'Downloading the Word file…',
        null => 'Converting…',
      }, style: textTheme.bodySmall),
      _Status.failed => Text(
        job.error ?? 'Conversion failed.',
        style: textTheme.bodySmall?.copyWith(color: AppColors.danger),
      ),
      _Status.done =>
        job.savedFolderName != null
            ? Text(
                'Saved to ${job.savedFolderName}',
                style: textTheme.bodySmall?.copyWith(color: AppColors.success),
              )
            : Text(
                '${job.result!.name} • ${formatFileSize(job.result!.bytes.length)}',
                style: textTheme.bodySmall,
                overflow: TextOverflow.ellipsis,
              ),
    };

    final actions = <Widget>[
      if (job.status == _Status.done) ...[
        if (job.savedFolderId != null)
          TextButton.icon(
            onPressed: onOpenFolder,
            icon: const Icon(Icons.folder_open_rounded, size: 18),
            label: const Text('Open folder'),
          )
        else
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            onPressed: saving ? null : onSave,
            icon: const Icon(Icons.drive_folder_upload_rounded, size: 18),
            label: const Text('Save to folder'),
          ),
        const SizedBox(width: 8),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(0, 40),
            padding: const EdgeInsets.symmetric(horizontal: 14),
          ),
          onPressed: onDownload,
          icon: const Icon(Icons.download_rounded, size: 18),
          label: const Text('Download'),
        ),
      ],
      if (job.status != _Status.converting)
        IconButton(
          tooltip: 'Remove',
          icon: const Icon(Icons.close_rounded, size: 18),
          onPressed: onRemove,
        ),
    ];

    final header = Row(
      children: [
        IconBadge(
          icon: job.status == _Status.failed
              ? Icons.error_outline_rounded
              : toPdf
              ? Icons.picture_as_pdf_rounded
              : Icons.description_rounded,
          color: job.status == _Status.failed
              ? AppColors.danger
              : toPdf
              ? AppColors.danger
              : AppColors.primary,
          size: 42,
          gradient: job.status == _Status.done,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      job.inputName,
                      style: textTheme.titleSmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (job.kind != null) ...[
                    const SizedBox(width: 8),
                    Pill(label: job.kind!.label, color: AppColors.inkSoft),
                  ],
                ],
              ),
              const SizedBox(height: 3),
              status,
            ],
          ),
        ),
      ],
    );

    return HoverCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 620;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wide)
                Row(
                  children: [
                    Expanded(child: header),
                    ...actions,
                  ],
                )
              else ...[
                header,
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: actions,
                  ),
                ],
              ],
              if (job.status == _Status.converting || saving) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    minHeight: 4,
                    // Exact while uploading/downloading, animated while
                    // the server works.
                    value: saving
                        ? job.saveProgress
                        : (job.stage == ConversionStage.converting
                              ? null
                              : job.stageProgress),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Lets the user choose which documents folder to save a converted file in.
class _FolderPickerDialog extends StatelessWidget {
  const _FolderPickerDialog();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return AlertDialog(
      title: const Text('Save to folder'),
      content: SizedBox(
        width: 400,
        height: 360,
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('documentFolders')
              .orderBy('name')
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(child: Text('Couldn\'t load folders.'));
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final folders = snapshot.data!.docs;
            if (folders.isEmpty) {
              return Center(
                child: Text(
                  'No document folders yet. Create one in Documents first.',
                  style: textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
              );
            }
            return ListView.separated(
              itemCount: folders.length,
              separatorBuilder: (_, _) => const SizedBox(height: 4),
              itemBuilder: (context, i) {
                final f = folders[i];
                final name = f.data()['name'] as String? ?? 'Untitled';
                final count = f.data()['fileCount'] as int? ?? 0;
                return ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  hoverColor: AppColors.surfaceMuted,
                  leading: IconBadge(icon: Icons.folder_rounded, size: 36),
                  title: Text(name, style: textTheme.titleSmall),
                  subtitle: Text(
                    '$count file${count == 1 ? '' : 's'}',
                    style: textTheme.bodySmall,
                  ),
                  onTap: () => Navigator.of(context).pop((f.id, name)),
                );
              },
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
