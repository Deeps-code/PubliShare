/// What kind of file something is, based on its extension.
/// Used by the preview window and by uploads (so files are saved with
/// the right content type and the browser knows how to play/show them).
library;

enum FileKind { pdf, image, text, audio, video, office, unsupported }

String extensionOf(String fileName) {
  final dot = fileName.lastIndexOf('.');
  return dot >= 0 ? fileName.substring(dot + 1).toLowerCase() : '';
}

FileKind kindForExtension(String ext) => switch (ext) {
  'pdf' => FileKind.pdf,
  'png' || 'jpg' || 'jpeg' || 'gif' || 'webp' || 'bmp' => FileKind.image,
  'txt' ||
  'md' ||
  'csv' ||
  'json' ||
  'log' ||
  'xml' ||
  'yaml' ||
  'yml' => FileKind.text,
  // Voice recordings & music. (.m4a is what iPhones and most Android
  // recorders save; .opus/.ogg is what WhatsApp/Telegram voice notes use.)
  'mp3' ||
  'wav' ||
  'ogg' ||
  'oga' ||
  'opus' ||
  'm4a' ||
  'aac' ||
  'flac' ||
  'weba' => FileKind.audio,
  'mp4' || 'm4v' || 'webm' || 'mov' || 'ogv' => FileKind.video,
  'doc' || 'docx' || 'xls' || 'xlsx' || 'ppt' || 'pptx' => FileKind.office,
  _ => FileKind.unsupported,
};

FileKind kindForFileName(String fileName) =>
    kindForExtension(extensionOf(fileName));

String mimeForExtension(String ext) => switch (ext) {
  'pdf' => 'application/pdf',
  'png' => 'image/png',
  'jpg' || 'jpeg' => 'image/jpeg',
  'gif' => 'image/gif',
  'webp' => 'image/webp',
  'bmp' => 'image/bmp',
  'txt' || 'log' => 'text/plain',
  'md' => 'text/markdown',
  'csv' => 'text/csv',
  'json' => 'application/json',
  'xml' => 'application/xml',
  'yaml' || 'yml' => 'application/yaml',
  'mp3' => 'audio/mpeg',
  'wav' => 'audio/wav',
  'ogg' || 'oga' || 'opus' => 'audio/ogg',
  'm4a' => 'audio/mp4',
  'aac' => 'audio/aac',
  'flac' => 'audio/flac',
  'weba' => 'audio/webm',
  'mp4' || 'm4v' => 'video/mp4',
  'webm' => 'video/webm',
  'mov' => 'video/quicktime',
  'ogv' => 'video/ogg',
  'doc' => 'application/msword',
  'docx' =>
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xls' => 'application/vnd.ms-excel',
  'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'ppt' => 'application/vnd.ms-powerpoint',
  'pptx' =>
    'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  _ => 'application/octet-stream',
};

String mimeForFileName(String fileName) =>
    mimeForExtension(extensionOf(fileName));
