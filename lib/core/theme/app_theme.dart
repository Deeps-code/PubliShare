// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Design tokens. The primary/accent come from the PubliShare logo mark;
/// the neutrals are a cool slate scale like most modern SaaS products.
///
/// Every colour has a light and a dark value. [isDark] picks which set is
/// returned; it's set by [ThemeController] before the app rebuilds, so
/// widgets can keep reading `AppColors.x` directly.
class AppColors {
  static bool isDark = false;

  static Color _pick(int light, int dark) => Color(isDark ? dark : light);

  // Brand
  static Color get primary => _pick(0xFF3D50E0, 0xFF5B6CF5);
  static Color get primaryDark => _pick(0xFF2536B0, 0xFF3D50E0);
  static Color get accent => _pick(0xFF8B93F5, 0xFF9EA5FA);
  static Color get violet => _pick(0xFF7C5CFC, 0xFF9479FF);
  static Color get teal => _pick(0xFF0E9F9A, 0xFF22BDB7);
  static Color get amber => _pick(0xFFE5793B, 0xFFF08C50);
  static Color get pink => _pick(0xFFD94E8F, 0xFFEB65A3);

  // Text
  static Color get ink => _pick(0xFF0F1222, 0xFFECEEF6); // headings, body
  static Color get inkSoft => _pick(0xFF3B4157, 0xFFC2C6D8); // secondary text
  static Color get muted => _pick(0xFF6B7287, 0xFF8D93AA); // captions, meta
  static Color get subtle => _pick(0xFFA0A6B8, 0xFF5D637C); // placeholders

  // Surfaces
  static Color get background => _pick(0xFFF6F7FB, 0xFF0A0C15);
  static Color get surface => _pick(0xFFFFFFFF, 0xFF12141F);
  static Color get surfaceMuted => _pick(0xFFF3F4F9, 0xFF1A1D2B); // hovers
  static Color get border => _pick(0xFFE6E8F0, 0xFF242838);
  static Color get borderStrong => _pick(0xFFD3D7E3, 0xFF343A50);

  // Status
  static Color get danger => _pick(0xFFE5484D, 0xFFFF6369);
  static Color get success => _pick(0xFF12A150, 0xFF3DD68C);

  /// Colour for shadows and scrims: navy in light mode, black in dark.
  static Color get shadow => _pick(0xFF0F1222, 0xFF000000);
}

/// Brand gradients, used sparingly for icons and the dashboard hero.
class AppGradients {
  static const brand = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF3D50E0), Color(0xFF7C5CFC)],
  );

  /// A two-stop gradient from [color] to a lighter, shifted version of it.
  static LinearGradient of(Color color) {
    final hsl = HSLColor.fromColor(color);
    final end = hsl
        .withHue((hsl.hue + 18) % 360)
        .withLightness((hsl.lightness + 0.1).clamp(0.0, 0.85))
        .toColor();
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [color, end],
    );
  }
}

/// Layered, low-opacity shadows: the soft "floating" look of modern UIs
/// instead of Material's single hard elevation shadow.
class AppShadows {
  // Dark surfaces need stronger shadows to read at all.
  static double get _k => AppColors.isDark ? 4 : 1;

  static List<BoxShadow> get xs => [
    BoxShadow(
      color: AppColors.shadow.withOpacity(0.04 * _k),
      blurRadius: 2,
      offset: const Offset(0, 1),
    ),
  ];

  static List<BoxShadow> get sm => [
    BoxShadow(
      color: AppColors.shadow.withOpacity(0.04 * _k),
      blurRadius: 2,
      offset: const Offset(0, 1),
    ),
    BoxShadow(
      color: AppColors.shadow.withOpacity(0.04 * _k),
      blurRadius: 8,
      offset: const Offset(0, 2),
    ),
  ];

  static List<BoxShadow> get md => [
    BoxShadow(
      color: AppColors.shadow.withOpacity(0.05 * _k),
      blurRadius: 4,
      offset: const Offset(0, 2),
    ),
    BoxShadow(
      color: AppColors.primary.withOpacity(AppColors.isDark ? 0.18 : 0.08),
      blurRadius: 24,
      offset: const Offset(0, 10),
    ),
  ];

  static List<BoxShadow> glow(Color color) => [
    BoxShadow(
      color: color.withOpacity(AppColors.isDark ? 0.35 : 0.28),
      blurRadius: 16,
      offset: const Offset(0, 6),
    ),
  ];
}

/// Corner radii used across the app.
class AppRadius {
  static const double sm = 8;
  static const double md = 10;
  static const double lg = 14;
  static const double xl = 18;
}

/// Fade + slight upward slide, like page transitions on modern web apps.
class _FadeSlideTransitionsBuilder extends PageTransitionsBuilder {
  const _FadeSlideTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.02),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

class AppTheme {
  /// Builds the theme for whichever mode [AppColors.isDark] is set to.
  static ThemeData get current {
    final dark = AppColors.isDark;
    final base = ThemeData(
      useMaterial3: true,
      brightness: dark ? Brightness.dark : Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        brightness: dark ? Brightness.dark : Brightness.light,
        primary: AppColors.primary,
        onPrimary: Colors.white,
        surface: AppColors.surface,
        onSurface: AppColors.ink,
        error: AppColors.danger,
        onError: Colors.white,
        outline: AppColors.border,
        outlineVariant: AppColors.border,
      ),
      scaffoldBackgroundColor: AppColors.background,
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
    );

    TextStyle inter({
      double? size,
      FontWeight? weight,
      Color? color,
      double? spacing,
      double? height,
    }) => GoogleFonts.inter(
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: spacing,
      height: height,
    );

    final textTheme = GoogleFonts.interTextTheme(base.textTheme).copyWith(
      displaySmall: inter(
        size: 34,
        weight: FontWeight.w700,
        color: AppColors.ink,
        spacing: -1.0,
        height: 1.15,
      ),
      headlineMedium: inter(
        size: 26,
        weight: FontWeight.w700,
        color: AppColors.ink,
        spacing: -0.7,
        height: 1.2,
      ),
      titleLarge: inter(
        size: 18,
        weight: FontWeight.w600,
        color: AppColors.ink,
        spacing: -0.3,
      ),
      titleMedium: inter(
        size: 15,
        weight: FontWeight.w600,
        color: AppColors.ink,
        spacing: -0.15,
      ),
      titleSmall: inter(
        size: 14,
        weight: FontWeight.w600,
        color: AppColors.ink,
        spacing: -0.1,
      ),
      bodyLarge: inter(size: 15, color: AppColors.inkSoft, height: 1.55),
      bodyMedium: inter(size: 14, color: AppColors.muted, height: 1.5),
      bodySmall: inter(size: 12.5, color: AppColors.muted, height: 1.4),
      labelLarge: inter(size: 14, weight: FontWeight.w600, spacing: -0.1),
      labelSmall: inter(
        size: 11,
        weight: FontWeight.w600,
        color: AppColors.muted,
        spacing: 0.6,
      ),
    );

    // Snackbars and tooltips: dark chips in light mode, raised grey in dark.
    final inverse = dark ? const Color(0xFF2A2E42) : AppColors.ink;

    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      borderSide: BorderSide(color: AppColors.border),
    );

    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
    );
    final buttonText = inter(size: 14, weight: FontWeight.w600, spacing: -0.1);

    return base.copyWith(
      textTheme: textTheme,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _FadeSlideTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: _FadeSlideTransitionsBuilder(),
          TargetPlatform.windows: _FadeSlideTransitionsBuilder(),
          TargetPlatform.linux: _FadeSlideTransitionsBuilder(),
          TargetPlatform.fuchsia: _FadeSlideTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.surface.withOpacity(0.92),
        surfaceTintColor: Colors.transparent,
        foregroundColor: AppColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: 60,
        titleTextStyle: textTheme.titleMedium?.copyWith(fontSize: 16),
        // A hairline under the app bar separates it from the grey page
        // without needing a shadow.
        shape: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.primary.withOpacity(0.1),
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        height: 68,
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => inter(
            size: 12,
            weight: states.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? AppColors.primary
                : AppColors.muted,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected)
                ? AppColors.primary
                : AppColors.muted,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style:
            ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              disabledBackgroundColor: AppColors.primary.withOpacity(0.4),
              disabledForegroundColor: Colors.white.withOpacity(0.9),
              elevation: 0,
              shadowColor: AppColors.primary.withOpacity(0.4),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              shape: buttonShape,
              textStyle: buttonText,
            ).copyWith(
              // A soft coloured shadow appears on hover, like web CTAs.
              elevation: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.hovered) ? 4 : 0,
              ),
              backgroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.disabled)) {
                  return AppColors.primary.withOpacity(0.4);
                }
                if (states.contains(WidgetState.pressed)) {
                  return AppColors.primaryDark;
                }
                return AppColors.primary;
              }),
            ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style:
            OutlinedButton.styleFrom(
              foregroundColor: AppColors.ink,
              backgroundColor: AppColors.surface,
              side: BorderSide(color: AppColors.border),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              shape: buttonShape,
              textStyle: buttonText,
            ).copyWith(
              side: WidgetStateProperty.resolveWith(
                (states) => BorderSide(
                  color: states.contains(WidgetState.hovered)
                      ? AppColors.borderStrong
                      : AppColors.border,
                ),
              ),
            ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          textStyle: inter(size: 13.5, weight: FontWeight.w600),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: AppColors.muted,
          hoverColor: AppColors.surfaceMuted,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        hoverColor: Colors.transparent,
        hintStyle: inter(size: 14, color: AppColors.subtle),
        labelStyle: inter(size: 14, color: AppColors.muted),
        floatingLabelStyle: inter(
          size: 14,
          color: AppColors.primary,
          weight: FontWeight.w500,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: AppColors.primary, width: 1.5),
        ),
        errorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: AppColors.danger),
        ),
        focusedErrorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: AppColors.danger, width: 1.5),
        ),
        prefixIconColor: AppColors.subtle,
        suffixIconColor: AppColors.muted,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 12,
        shadowColor: AppColors.shadow.withOpacity(dark ? 0.6 : 0.18),
        menuPadding: const EdgeInsets.all(6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: AppColors.border),
        ),
        textStyle: inter(size: 14, color: AppColors.ink),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 24,
        shadowColor: AppColors.shadow.withOpacity(dark ? 0.7 : 0.25),
        barrierColor: AppColors.shadow.withOpacity(dark ? 0.6 : 0.35),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          side: BorderSide(color: AppColors.border),
        ),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: inverse,
        elevation: 8,
        width: 420,
        contentTextStyle: inter(size: 14, color: Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 400),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: inverse,
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        textStyle: inter(
          size: 12,
          color: Colors.white,
          weight: FontWeight.w500,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: AppColors.primary,
        linearTrackColor: AppColors.primary.withOpacity(0.12),
        strokeCap: StrokeCap.round,
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: AppColors.border),
        ),
      ),
      dividerTheme: DividerThemeData(color: AppColors.border, thickness: 1),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll(6),
        radius: const Radius.circular(8),
        thumbColor: WidgetStatePropertyAll(AppColors.ink.withOpacity(0.18)),
      ),
    );
  }
}
