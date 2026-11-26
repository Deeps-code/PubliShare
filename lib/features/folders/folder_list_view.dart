// ignore_for_file: deprecated_member_use

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:publishare/features/folders/create_folder_dialog.dart';
import 'package:publishare/features/folders/delete_folder_dialog.dart';
import 'package:publishare/core/widgets/item_views.dart';
import 'package:publishare/core/widgets/ui_kit.dart';
import 'package:publishare/core/theme/app_theme.dart';

typedef _Doc = QueryDocumentSnapshot<Map<String, dynamic>>;

enum FolderSort implements SortChoice {
  recent('Recently updated', Icons.update_rounded),
  newest('Newest first', Icons.schedule_rounded),
  oldest('Oldest first', Icons.history_rounded),
  nameAz('Name (A–Z)', Icons.sort_by_alpha_rounded),
  nameZa('Name (Z–A)', Icons.sort_by_alpha_rounded),
  mostFiles('Most files', Icons.stacked_bar_chart_rounded);

  @override
  final String label;
  @override
  final IconData icon;
  const FolderSort(this.label, this.icon);
}

/// The folder grid used by both the Published APKs and Documents tabs.
/// The two tabs only differ in their Firestore collection, wording, and
/// which detail page a folder opens.
class FolderListView extends StatefulWidget {
  /// Firestore collection holding the folders, e.g. 'apkFolders'.
  final String collection;
  final String title;
  final String subtitle;

  /// e.g. 'APK' / 'APKs', or 'file' / 'files'.
  final String itemSingular;
  final String itemPlural;

  /// Used in the delete warning: "All [deleteItemLabel] in this folder…".
  final String deleteItemLabel;
  final String emptyMessage;

  /// URL of this tab, e.g. '/apks'. A folder opens at `routeBase/folderId`.
  final String routeBase;

  const FolderListView({
    super.key,
    required this.collection,
    required this.title,
    required this.subtitle,
    required this.itemSingular,
    required this.itemPlural,
    required this.deleteItemLabel,
    required this.emptyMessage,
    required this.routeBase,
  });

  @override
  State<FolderListView> createState() => _FolderListViewState();
}

class _FolderListViewState extends State<FolderListView> {
  bool _deleting = false;
  FolderSort _sort = FolderSort.recent;
  String _query = '';

  String get _viewPrefsKey => 'folders.${widget.collection}';

  // Read synchronously so switching tabs never flashes the default view.
  late ViewMode _view = ViewModePrefs.get(_viewPrefsKey, ViewMode.tiles);

  void _setView(ViewMode mode) {
    setState(() => _view = mode);
    ViewModePrefs.set(_viewPrefsKey, mode);
  }

  ViewItem _toViewItem(_Doc doc) {
    final data = doc.data();
    final name = data['name'] as String? ?? 'Untitled';
    final fileCount = data['fileCount'] as int? ?? 0;
    final updatedAt =
        (data['updatedAt'] as Timestamp?)?.toDate() ??
        (data['createdAt'] as Timestamp?)?.toDate();
    final count =
        '$fileCount ${fileCount == 1 ? widget.itemSingular : widget.itemPlural}';
    return ViewItem(
      id: doc.id,
      title: name,
      subtitle: updatedAt != null
          ? 'Updated ${shortDate(updatedAt)}'
          : 'Just created',
      icon: Icons.folder_rounded,
      color: _accentFor(doc.id),
      emphasize: true,
      type: 'Folder',
      size: count,
      date: updatedAt != null ? friendlyDate(updatedAt) : null,
      onOpen: () => _openFolder(doc.id, name),
      actions: [
        ItemAction(
          icon: Icons.delete_outline_rounded,
          label: 'Delete folder',
          danger: true,
          onTap: () => _deleteFolder(doc.id, name),
        ),
      ],
    );
  }

  late final CollectionReference<Map<String, dynamic>> _collection =
      FirebaseFirestore.instance.collection(widget.collection);

  // Created once so typing in the search box doesn't resubscribe.
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _stream = _collection
      .snapshots();

  // ---------------------------------------------------------------------------
  // Filtering + sorting (client-side, no extra indexes needed)
  // ---------------------------------------------------------------------------

  List<_Doc> _visibleFolders(List<_Doc> docs) {
    final q = _query.trim().toLowerCase();
    final list = q.isEmpty
        ? [...docs]
        : docs
              .where(
                (d) => (d.data()['name'] as String? ?? '')
                    .toLowerCase()
                    .contains(q),
              )
              .toList();

    DateTime created(_Doc d) =>
        (d.data()['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now();
    DateTime updated(_Doc d) =>
        (d.data()['updatedAt'] as Timestamp?)?.toDate() ?? created(d);
    String name(_Doc d) => (d.data()['name'] as String? ?? '').toLowerCase();
    int count(_Doc d) => d.data()['fileCount'] as int? ?? 0;

    switch (_sort) {
      case FolderSort.recent:
        list.sort((a, b) => updated(b).compareTo(updated(a)));
      case FolderSort.newest:
        list.sort((a, b) => created(b).compareTo(created(a)));
      case FolderSort.oldest:
        list.sort((a, b) => created(a).compareTo(created(b)));
      case FolderSort.nameAz:
        list.sort((a, b) => name(a).compareTo(name(b)));
      case FolderSort.nameZa:
        list.sort((a, b) => name(b).compareTo(name(a)));
      case FolderSort.mostFiles:
        list.sort((a, b) => count(b).compareTo(count(a)));
    }
    return list;
  }

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  Future<void> _createFolder() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const CreateFolderDialog(),
    );
    if (name == null || name.trim().isEmpty) return;
    await _collection.add({
      'name': name.trim(),
      'fileCount': 0,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> _deleteFolder(String folderId, String folderName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DeleteFolderDialog(
        folderName: folderName,
        itemLabel: widget.deleteItemLabel,
      ),
    );
    if (confirmed != true) return;

    setState(() => _deleting = true);

    try {
      final folderRef = _collection.doc(folderId);

      // Delete every file inside the folder first: Storage object,
      // then its Firestore doc.
      final filesSnapshot = await folderRef.collection('files').get();
      for (final fileDoc in filesSnapshot.docs) {
        final storagePath = fileDoc.data()['storagePath'] as String?;
        if (storagePath != null) {
          try {
            await FirebaseStorage.instance.ref(storagePath).delete();
          } catch (e) {
            // File may already be gone from Storage; don't block the rest
            // of the cleanup on that.
            debugPrint('Could not delete storage file $storagePath: $e');
          }
        }
        await fileDoc.reference.delete();
      }

      await folderRef.delete();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '"$folderName" and its ${widget.itemPlural} were deleted.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to delete folder: $e')));
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  void _openFolder(String folderId, String folderName) {
    // Changes the URL, so a refresh reopens this folder.
    context.go('${widget.routeBase}/$folderId', extra: folderName);
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return PageFrame(
      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _stream,
        builder: (context, snapshot) {
          final all = snapshot.data?.docs ?? <_Doc>[];
          final folders = _visibleFolders(all);

          Widget? content;
          Widget? placeholder;
          if (snapshot.hasError) {
            placeholder = Center(
              child: Text('Something went wrong: ${snapshot.error}'),
            );
          } else if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            placeholder = const Center(child: CircularProgressIndicator());
          } else if (all.isEmpty) {
            placeholder = _EmptyFoldersState(
              message: widget.emptyMessage,
              onCreate: _createFolder,
            );
          } else if (folders.isEmpty) {
            placeholder = NoResults(query: _query.trim());
          } else {
            content = ItemCollectionView(
              mode: _view,
              items: folders.map(_toViewItem).toList(),
              sizeLabel: 'Contents',
            );
          }

          return LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 640;
              return PageScrollLayout(
                content: content,
                placeholder: placeholder,
                top: [
                  _PageHeader(
                    title: widget.title,
                    subtitle: widget.subtitle,
                    narrow: narrow,
                    action: ElevatedButton.icon(
                      style: kToolbarButtonStyle,
                      onPressed: _deleting ? null : _createFolder,
                      icon: const Icon(Icons.add_rounded, size: 20),
                      label: const Text('New folder'),
                    ),
                  ),
                  const SizedBox(height: 24),
                  ListToolbar(
                    leading: Row(
                      children: [
                        Text(
                          'All folders',
                          style: textTheme.titleSmall,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(width: 8),
                        Pill(label: '${all.length}', color: AppColors.inkSoft),
                      ],
                    ),
                    search: SearchField(
                      hintText: 'Search folders...',
                      onChanged: (value) => setState(() => _query = value),
                    ),
                    sort: (compact) => SortMenuButton<FolderSort>(
                      value: _sort,
                      options: FolderSort.values,
                      compact: compact,
                      onChanged: (value) => setState(() => _sort = value),
                    ),
                    view: (compact) => ViewMenuButton(
                      value: _view,
                      compact: compact,
                      onChanged: _setView,
                    ),
                  ),
                  if (_deleting) ...[
                    const SizedBox(height: 14),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: const LinearProgressIndicator(minHeight: 4),
                    ),
                  ],
                  const SizedBox(height: 20),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

/// Header: icon, title + subtitle, and the page's main button.
class _PageHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool narrow;
  final Widget action;

  const _PageHeader({
    required this.title,
    required this.subtitle,
    required this.narrow,
    required this.action,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final titles = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: textTheme.headlineMedium?.copyWith(fontSize: narrow ? 24 : 28),
        ),
        const SizedBox(height: 4),
        Text(subtitle, style: textTheme.bodyMedium),
      ],
    );

    if (narrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [titles, const SizedBox(height: 14), action],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(child: titles),
        const SizedBox(width: 16),
        action,
      ],
    );
  }
}

/// Accent colours cycled across folder cards so they're easy to tell apart.
List<Color> get _folderAccents => [
  AppColors.primary,
  AppColors.teal,
  AppColors.violet,
  AppColors.amber,
  AppColors.pink,
];

/// Stable colour per folder (based on its id), so a folder keeps the same
/// colour no matter how the list is sorted.
Color _accentFor(String id) {
  final sum = id.codeUnits.fold<int>(0, (a, b) => a + b);
  return _folderAccents[sum % _folderAccents.length];
}

class _EmptyFoldersState extends StatelessWidget {
  final String message;
  final VoidCallback onCreate;
  const _EmptyFoldersState({required this.message, required this.onCreate});

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.create_new_folder_rounded,
      title: 'No folders yet',
      message: message,
      action: OutlinedButton.icon(
        onPressed: onCreate,
        icon: const Icon(Icons.add_rounded, size: 18),
        label: const Text('Create folder'),
      ),
    );
  }
}
