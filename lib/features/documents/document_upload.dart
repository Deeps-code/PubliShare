import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:publishare/features/documents/file_types.dart';

/// Uploads a file into a documents folder: the bytes go to Storage, a
/// record goes into the folder's `files`, and the folder's count and
/// "updated" time are bumped. Used by the Upload button, the Convert tab,
/// and the "Convert" action on files.
Future<void> uploadDocumentToFolder({
  required String folderId,
  required String fileName,
  required Uint8List bytes,
  required String title,
  String description = '',
  void Function(double progress)? onProgress,
}) async {
  final folderRef = FirebaseFirestore.instance
      .collection('documentFolders')
      .doc(folderId);
  final storagePath =
      'documents/$folderId/${DateTime.now().millisecondsSinceEpoch}_$fileName';
  final ref = FirebaseStorage.instance.ref(storagePath);

  final task = ref.putData(
    bytes,
    SettableMetadata(
      contentType: mimeForFileName(fileName),
      contentDisposition: 'attachment; filename="$fileName"',
    ),
  );
  if (onProgress != null) {
    task.snapshotEvents.listen((s) {
      if (s.totalBytes > 0) onProgress(s.bytesTransferred / s.totalBytes);
    });
  }
  await task;
  final downloadUrl = await ref.getDownloadURL();

  await folderRef.collection('files').add({
    'title': title,
    'description': description,
    'fileName': fileName,
    'storagePath': storagePath,
    'downloadUrl': downloadUrl,
    'sizeBytes': bytes.length,
    'uploadedAt': FieldValue.serverTimestamp(),
  });
  await folderRef.update({
    'fileCount': FieldValue.increment(1),
    'updatedAt': FieldValue.serverTimestamp(),
  });
}
