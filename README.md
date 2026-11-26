# publishare

A Flutter + Firebase app for publishing APKs and sharing documents.

## Where things are (`lib/`)

```
lib/
├── main.dart                 App entry point
├── firebase_options.dart     Firebase config (generated)
│
├── app/                      App startup & navigation
│   ├── splash_screen.dart
│   └── main_shell.dart       Sidebar / tab shell that switches pages
│
├── core/                     Shared across the whole app
│   ├── theme/app_theme.dart  Colors, text styles, theme
│   └── widgets/
│       ├── ui_kit.dart       Reusable UI pieces (buttons, cards, ...)
│       └── confirm_dialog.dart
│
└── features/                 One folder per section of the app
    ├── dashboard/
    │   └── dashboard_page.dart
    ├── folders/              Folder list used by both APKs and Documents
    │   ├── folder_list_view.dart
    │   ├── create_folder_dialog.dart
    │   └── delete_folder_dialog.dart
    ├── apks/
    │   ├── published_apks_page.dart
    │   ├── folder_detail_page.dart    Inside an APK folder
    │   └── upload_apk_dialog.dart
    └── documents/
        ├── documents_page.dart
        ├── document_folder_detail_page.dart  Inside a document folder
        ├── upload_document_dialog.dart
        ├── file_preview_dialog.dart
        └── preview/          Web-only file preview (with a stub for other platforms)
```

**Rule of thumb:** if something belongs to one screen, put it in that
feature's folder. If two or more features use it, move it to `core/`.
