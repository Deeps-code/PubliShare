import 'package:flutter/material.dart';
import 'package:publishare/features/folders/folder_list_view.dart';

class PublishedApksPage extends StatelessWidget {
  const PublishedApksPage({super.key});

  @override
  Widget build(BuildContext context) {
    return FolderListView(
      // Keyed so switching tabs never reuses the Documents tab's state.
      key: const ValueKey('apkFolders'),
      collection: 'apkFolders',
      title: 'Published APKs',
      subtitle:
          'Each folder holds one app\'s releases. Open a folder to upload an APK into it.',
      itemSingular: 'APK',
      itemPlural: 'APKs',
      deleteItemLabel: 'published APKs',
      emptyMessage: 'Create a folder to start publishing APKs.',
      routeBase: '/apks',
    );
  }
}
