import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

class UploadApkResult {
  final String version;
  final String description;
  final PlatformFile file;
  UploadApkResult({
    required this.version,
    required this.file,
    this.description = '',
  });
}

class UploadApkDialog extends StatefulWidget {
  final PlatformFile? initialFile;
  const UploadApkDialog({super.key, this.initialFile});

  @override
  State<UploadApkDialog> createState() => _UploadApkDialogState();
}

class _UploadApkDialogState extends State<UploadApkDialog> {
  static const int _maxDescriptionLength = 1000;

  final _versionController = TextEditingController();
  final _descriptionController = TextEditingController();
  PlatformFile? _pickedFile;
  String? _error;

  @override
  void initState() {
    super.initState();
    _pickedFile = widget.initialFile;
  }

  @override
  void dispose() {
    _versionController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['apk'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    setState(() {
      _pickedFile = result.files.single;
      _error = null;
    });
  }

  void _submit() {
    if (_pickedFile == null) {
      setState(() => _error = 'Please choose an APK file.');
      return;
    }
    if (_versionController.text.trim().isEmpty) {
      setState(() => _error = 'Please enter a version, e.g. "1.2.0".');
      return;
    }
    Navigator.of(context).pop(
      UploadApkResult(
        version: _versionController.text.trim(),
        description: _descriptionController.text.trim(),
        file: _pickedFile!,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Upload APK', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(
                'Choose the .apk file, label it with a version, and optionally describe what\'s in it.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: _pickFile,
                icon: const Icon(Icons.attach_file_rounded, size: 18),
                label: Text(
                  _pickedFile == null ? 'Choose file' : _pickedFile!.name,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _versionController,
                autofocus: _pickedFile != null,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  hintText: 'Version, e.g. 1.2.0',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _descriptionController,
                minLines: 4,
                maxLines: 8,
                maxLength: _maxDescriptionLength,
                keyboardType: TextInputType.multiline,
                decoration: const InputDecoration(
                  hintText:
                      'Description (optional): what\'s new, fixes, notes for testers...',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: _submit,
                    child: const Text('Upload'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
