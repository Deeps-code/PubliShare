import 'package:flutter/material.dart';
import 'package:publishare/features/folders/folder_list_view.dart';

class DocumentsPage extends StatelessWidget {
  const DocumentsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return FolderListView(
      // Keyed so switching tabs never reuses the APK tab's state.
      key: const ValueKey('documentFolders'),
      collection: 'documentFolders',
      title: 'Documents',
      subtitle:
          'Each folder holds a set of documents. Open a folder to upload files into it.',
      itemSingular: 'file',
      itemPlural: 'files',
      deleteItemLabel: 'files',
      emptyMessage: 'Create a folder to start uploading documents.',
      routeBase: '/documents',
    );
  }
}
