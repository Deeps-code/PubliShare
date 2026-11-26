import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:publishare/app/router.dart';
import 'package:publishare/firebase_options.dart';
import 'package:publishare/app/splash_screen.dart';
import 'package:publishare/core/theme/app_theme.dart';
import 'package:publishare/core/theme/theme_controller.dart';
import 'package:publishare/core/widgets/item_views.dart';

void main() async {
  // Clean URLs like /apks instead of /#/apks. Firebase Hosting's rewrite
  // (firebase.json) sends every path to index.html so refresh works.
  usePathUrlStrategy();
  WidgetsFlutterBinding.ensureInitialized();
  await Future.wait([
    Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform),
    ThemeController.instance.load(),
    ViewModePrefs.init(),
  ]);
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  final _controller = ThemeController.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_onThemeChanged);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onThemeChanged);
    super.dispose();
  }

  /// Follows the OS switching light/dark while in "system" mode.
  @override
  void didChangePlatformBrightness() {
    if (_controller.value == ThemeMode.system) _onThemeChanged();
  }

  bool get _isDark => switch (_controller.value) {
    ThemeMode.dark => true,
    ThemeMode.light => false,
    ThemeMode.system =>
      WidgetsBinding.instance.platformDispatcher.platformBrightness ==
          Brightness.dark,
  };

  void _onThemeChanged() {
    setState(() {});
    // Many widgets read AppColors directly rather than through Theme.of,
    // so they wouldn't notice the change. Mark the whole tree dirty; this
    // keeps all state (open pages, selected tab, search text).
    void rebuild(Element el) {
      el.markNeedsBuild();
      el.visitChildren(rebuild);
    }

    (context as Element).visitChildren(rebuild);
  }

  @override
  Widget build(BuildContext context) {
    AppColors.isDark = _isDark;
    return MaterialApp.router(
      title: 'PubliShare',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.current,
      // Snap instead of animating: AppColors-based widgets can't tween.
      themeAnimationDuration: Duration.zero,
      routerConfig: appRouter,
      builder: (context, child) => SplashGate(child: child!),
    );
  }
}
