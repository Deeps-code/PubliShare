import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:publishare/app/main_shell.dart';
import 'package:publishare/features/convert/convert_page.dart';
import 'package:publishare/features/apks/folder_detail_page.dart';
import 'package:publishare/features/apks/published_apks_page.dart';
import 'package:publishare/features/dashboard/dashboard_page.dart';
import 'package:publishare/features/documents/document_folder_detail_page.dart';
import 'package:publishare/features/documents/documents_page.dart';

/// URL for each sidebar tab, in sidebar order.
const tabPaths = ['/', '/apks', '/documents', '/convert'];

final _rootNavigatorKey = GlobalKey<NavigatorState>();

/// Every page has its own URL, so refreshing the browser keeps you where
/// you were, back/forward work, and links can be shared:
///
///   /                     Dashboard
///   /apks                 APK folders
///   /apks/:folderId       One APK folder
///   /documents            Document folders
///   /documents/:folderId  One document folder
///   /convert              Word ↔ PDF converter
final appRouter = GoRouter(
  navigatorKey: _rootNavigatorKey,
  initialLocation: '/',
  // Unknown or mistyped URLs go to the Dashboard instead of an error page.
  onException: (context, state, router) => router.go('/'),
  routes: [
    // The sidebar layout. Each tab is a branch that keeps its own state
    // (search text, scroll position) while you're on another tab.
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => MainShell(shell: shell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/',
              builder: (context, state) => DashboardPage(
                onNavigate: (index) => context.go(tabPaths[index]),
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/apks',
              builder: (context, state) => const PublishedApksPage(),
              routes: [
                GoRoute(
                  path: ':folderId',
                  // Opens full-screen over the sidebar, as before.
                  parentNavigatorKey: _rootNavigatorKey,
                  builder: (context, state) => FolderDetailPage(
                    folderId: state.pathParameters['folderId']!,
                    // Passed when opened from the list; after a refresh
                    // it's missing and the page looks the name up.
                    folderName: state.extra as String?,
                  ),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/documents',
              builder: (context, state) => const DocumentsPage(),
              routes: [
                GoRoute(
                  path: ':folderId',
                  parentNavigatorKey: _rootNavigatorKey,
                  builder: (context, state) => DocumentFolderDetailPage(
                    folderId: state.pathParameters['folderId']!,
                    folderName: state.extra as String?,
                  ),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/convert',
              builder: (context, state) => const ConvertPage(),
            ),
          ],
        ),
      ],
    ),
  ],
);
