import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

class UploadDocumentResult {
  final String title;
  final String description;
  final PlatformFile file;
  UploadDocumentResult({
    required this.title,
    required this.file,
    this.description = '',
  });
}

class UploadDocumentDialog extends StatefulWidget {
  final PlatformFile? initialFile;
  const UploadDocumentDialog({super.key, this.initialFile});

  @override
  State<UploadDocumentDialog> createState() => _UploadDocumentDialogState();
}

class _UploadDocumentDialogState extends State<UploadDocumentDialog> {
  static const int _maxDescriptionLength = 1000;

  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  PlatformFile? _pickedFile;
  String? _error;

  @override
  void initState() {
    super.initState();
    _pickedFile = widget.initialFile;
    if (_pickedFile != null) {
      // Default the title to the filename (without extension) so the
      // user doesn't have to type anything if they don't want to.
      final name = _pickedFile!.name;
      final dot = name.lastIndexOf('.');
      _titleController.text = dot > 0 ? name.substring(0, dot) : name;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    setState(() {
      _pickedFile = result.files.single;
      _error = null;
      if (_titleController.text.trim().isEmpty) {
        final name = _pickedFile!.name;
        final dot = name.lastIndexOf('.');
        _titleController.text = dot > 0 ? name.substring(0, dot) : name;
      }
    });
  }

  void _submit() {
    if (_pickedFile == null) {
      setState(() => _error = 'Please choose a file.');
      return;
    }
    if (_titleController.text.trim().isEmpty) {
      setState(() => _error = 'Please enter a title.');
      return;
    }
    Navigator.of(context).pop(
      UploadDocumentResult(
        title: _titleController.text.trim(),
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
              Text(
                'Upload document',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                'Choose a file, give it a title, and optionally describe what\'s in it.',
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
                controller: _titleController,
                autofocus: _pickedFile != null,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  hintText: 'Title, e.g. "Lease agreement"',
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
                      'Description (optional): what this file is, who it\'s for...',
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
