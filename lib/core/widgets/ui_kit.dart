// ignore_for_file: deprecated_member_use

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:publishare/core/theme/app_theme.dart';

/// Shared building blocks for the APK and document pages, so every tab
/// lines up and behaves the same way.

/// Implemented by each page's sort enum so they can share [SortMenuButton].
abstract interface class SortChoice {
  String get label;
  IconData get icon;
}

/// Height shared by the search box, sort menu and main button so the
/// toolbar controls line up exactly.
const double kControlHeight = 44;

/// Use on the toolbar's main ElevatedButton so it matches [kControlHeight].
final ButtonStyle kToolbarButtonStyle = ElevatedButton.styleFrom(
  minimumSize: const Size(0, kControlHeight),
  padding: const EdgeInsets.symmetric(horizontal: 18),
);

String formatFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// "Today, 9:21 AM" / "Yesterday, 7:30 PM" / "Oct 5, 7:39 PM" / "Oct 5, 2025".
String friendlyDate(DateTime date) {
  final now = DateTime.now();
  final days = DateTime(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime(date.year, date.month, date.day)).inDays;
  final time = DateFormat('h:mm a').format(date);
  if (days == 0) return 'Today, $time';
  if (days == 1) return 'Yesterday, $time';
  if (date.year == now.year)
    return '${DateFormat('MMM d').format(date)}, $time';
  return DateFormat('MMM d, yyyy').format(date);
}

/// "today" / "yesterday" / "Oct 5" / "Oct 5, 2025", for short labels.
String shortDate(DateTime date) {
  final now = DateTime.now();
  final days = DateTime(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime(date.year, date.month, date.day)).inDays;
  if (days == 0) return 'today';
  if (days == 1) return 'yesterday';
  if (date.year == now.year) return DateFormat('MMM d').format(date);
  return DateFormat('MMM d, yyyy').format(date);
}

/// Gives every page the same padding as the Dashboard (28px), tightening
/// to 16px on phones. Content fills the full width by default.
class PageFrame extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const PageFrame({
    super.key,
    required this.child,
    this.maxWidth = double.infinity,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 600;
        final side = narrow ? 16.0 : 28.0;
        final width = math.min(constraints.maxWidth, maxWidth + side * 2);
        return Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: width,
            height: constraints.maxHeight,
            child: Padding(
              padding: EdgeInsets.fromLTRB(side, narrow ? 16 : 28, side, 0),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// Summary text on the left; search, sort and the main action on the right.
/// Stacks into two rows on narrow screens.
class ListToolbar extends StatelessWidget {
  final Widget leading;
  final Widget search;
  final Widget Function(bool compact) sort;

  /// Optional view-mode menu (icons / list / details…), beside Sort.
  final Widget Function(bool compact)? view;

  /// Optional main button (e.g. "Upload APK"). Leave null when the page
  /// already has its main button in the header.
  final Widget? action;

  const ListToolbar({
    super.key,
    required this.leading,
    required this.search,
    required this.sort,
    this.view,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 900) {
          return Row(
            children: [
              Expanded(child: leading),
              const SizedBox(width: 16),
              SizedBox(width: 260, child: search),
              const SizedBox(width: 10),
              sort(false),
              if (view != null) ...[const SizedBox(width: 10), view!(false)],
              if (action != null) ...[const SizedBox(width: 10), action!],
            ],
          );
        }
        final compact = constraints.maxWidth < 600;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: search),
                const SizedBox(width: 10),
                sort(compact),
                if (view != null) ...[const SizedBox(width: 8), view!(compact)],
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: leading),
                if (action != null) ...[const SizedBox(width: 12), action!],
              ],
            ),
          ],
        );
      },
    );
  }
}

class SearchField extends StatefulWidget {
  final String hintText;
  final ValueChanged<String> onChanged;
  const SearchField({
    super.key,
    required this.hintText,
    required this.onChanged,
  });

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _clear() {
    _controller.clear();
    setState(() {});
    widget.onChanged('');
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: kControlHeight,
      child: TextField(
        controller: _controller,
        textAlignVertical: TextAlignVertical.center,
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: AppColors.ink),
        onChanged: (value) {
          setState(() {}); // show/hide the clear button
          widget.onChanged(value);
        },
        decoration: InputDecoration(
          hintText: widget.hintText,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          prefixIcon: const Icon(Icons.search_rounded, size: 20),
          suffixIcon: _controller.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  tooltip: 'Clear search',
                  onPressed: _clear,
                ),
        ),
      ),
    );
  }
}

class SortMenuButton<T extends SortChoice> extends StatelessWidget {
  final T value;
  final List<T> options;
  final ValueChanged<T> onChanged;

  /// Hides the label and shows only the icon, for tight layouts.
  final bool compact;

  const SortMenuButton({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<T>(
      tooltip: 'Sort: ${value.label}',
      initialValue: value,
      position: PopupMenuPosition.under,
      onSelected: onChanged,
      itemBuilder: (_) => options.map((option) {
        final selected = option == value;
        return PopupMenuItem<T>(
          value: option,
          child: Row(
            children: [
              Icon(
                option.icon,
                size: 18,
                color: selected ? AppColors.primary : AppColors.muted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  option.label,
                  style: TextStyle(
                    fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                    color: selected ? AppColors.primary : AppColors.ink,
                  ),
                ),
              ),
              if (selected)
                Icon(Icons.check_rounded, size: 18, color: AppColors.primary),
            ],
          ),
        );
      }).toList(),
      child: Container(
        height: kControlHeight,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: AppColors.border),
          boxShadow: AppShadows.xs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.swap_vert_rounded, size: 18, color: AppColors.inkSoft),
            if (!compact) ...[
              const SizedBox(width: 8),
              Text(
                value.label,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: AppColors.ink),
              ),
            ],
            const SizedBox(width: 2),
            Icon(
              Icons.arrow_drop_down_rounded,
              size: 20,
              color: AppColors.muted,
            ),
          ],
        ),
      ),
    );
  }
}

/// Small rounded label, e.g. "Latest".
class Pill extends StatelessWidget {
  final String label;
  final Color? _color;
  const Pill({super.key, required this.label, Color? color}) : _color = color;

  Color get color => _color ?? AppColors.primary;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.18)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          letterSpacing: 0.1,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

/// Shows which file is uploading and how far along it is.
class UploadProgressBanner extends StatelessWidget {
  final String fileName;
  final double progress;
  const UploadProgressBanner({
    super.key,
    required this.fileName,
    required this.progress,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.primary.withOpacity(0.25)),
        boxShadow: AppShadows.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const IconBadge(icon: Icons.cloud_upload_rounded, size: 32),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Uploading $fileName',
                  style: textTheme.titleSmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${(progress * 100).round()}%',
                style: textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: progress, minHeight: 6),
          ),
        ],
      ),
    );
  }
}

/// Shown when a search filters out everything.
class NoResults extends StatelessWidget {
  final String query;
  const NoResults({super.key, required this.query});

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.search_off_rounded,
      title: 'Nothing matches "$query"',
      message: 'Try a different word, or clear the search.',
      color: AppColors.muted,
    );
  }
}

/// Lays out a page's top section (header, toolbar) above its content.
///
/// Wide screens: the top stays fixed and only the content scrolls.
/// Phones: the whole page scrolls as one, so the list gets the full screen
/// height instead of a small scrolling box under the header.
class PageScrollLayout extends StatelessWidget {
  /// Header, toolbar, banners — everything above the content.
  final List<Widget> top;

  /// The list or grid itself. Must NOT be scrollable on its own.
  final Widget? content;

  /// Shown instead of [content] while loading, empty, or on error.
  final Widget? placeholder;

  const PageScrollLayout({
    super.key,
    required this.top,
    this.content,
    this.placeholder,
  });

  static const double phoneBreakpoint = 640;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final fallback = placeholder ?? const SizedBox.shrink();

        if (constraints.maxWidth < phoneBreakpoint) {
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: top,
                ),
              ),
              if (content != null)
                SliverPadding(
                  padding: const EdgeInsets.only(bottom: 28),
                  sliver: SliverToBoxAdapter(child: content),
                )
              else
                SliverFillRemaining(hasScrollBody: false, child: fallback),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...top,
            Expanded(
              child: content != null
                  ? SingleChildScrollView(
                      padding: const EdgeInsets.only(bottom: 28),
                      child: content,
                    )
                  : fallback,
            ),
          ],
        );
      },
    );
  }
}

/// A surface that lifts slightly and highlights its border on hover, the
/// way cards behave on modern web apps. Tapping runs [onTap].
class HoverCard extends StatefulWidget {
  final Widget? child;

  /// Use instead of [child] when the content should react to hover too.
  final Widget Function(BuildContext context, bool hovered)? builder;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double radius;

  /// Border colour while hovered. Defaults to a soft primary.
  final Color? hoverColor;

  const HoverCard({
    super.key,
    this.child,
    this.builder,
    this.onTap,
    this.padding = EdgeInsets.zero,
    this.radius = AppRadius.lg,
    this.hoverColor,
  }) : assert(child != null || builder != null);

  @override
  State<HoverCard> createState() => _HoverCardState();
}

class _HoverCardState extends State<HoverCard> {
  bool _hovered = false;

  void _setHovered(bool value) {
    if (_hovered != value) setState(() => _hovered = value);
  }

  @override
  Widget build(BuildContext context) {
    final interactive = widget.onTap != null;
    final lifted = interactive && _hovered;
    final radius = BorderRadius.circular(widget.radius);
    final hoverBorder =
        widget.hoverColor ?? AppColors.primary.withOpacity(0.35);

    return MouseRegion(
      onEnter: (_) => _setHovered(true),
      onExit: (_) => _setHovered(false),
      cursor: interactive ? SystemMouseCursors.click : MouseCursor.defer,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, lifted ? -2 : 0, 0),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: radius,
          border: Border.all(color: lifted ? hoverBorder : AppColors.border),
          boxShadow: lifted ? AppShadows.md : AppShadows.sm,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: radius,
            hoverColor: Colors.transparent,
            splashColor: AppColors.primary.withOpacity(0.06),
            highlightColor: AppColors.primary.withOpacity(0.03),
            child: Padding(
              padding: widget.padding,
              child: widget.builder?.call(context, lifted) ?? widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Rounded square holding an icon. [gradient] gives the bold, filled
/// variant; otherwise it's a soft tint of [color].
class IconBadge extends StatelessWidget {
  final IconData icon;
  final Color? _color;
  final double size;
  final bool gradient;

  const IconBadge({
    super.key,
    required this.icon,
    Color? color,
    this.size = 40,
    this.gradient = false,
  }) : _color = color;

  Color get color => _color ?? AppColors.primary;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: gradient ? AppGradients.of(color) : null,
        color: gradient ? null : color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(size * 0.3),
        boxShadow: gradient ? AppShadows.glow(color) : null,
        border: Border.all(
          color: gradient
              ? Colors.white.withOpacity(0.18)
              : color.withOpacity(0.12),
        ),
      ),
      child: Icon(
        icon,
        size: size * 0.5,
        color: gradient ? Colors.white : color,
      ),
    );
  }
}

/// Centered icon, title, message and optional action, for empty lists.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;
  final Color? _color;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    Color? color,
  }) : _color = color;

  Color get color => _color ?? AppColors.primary;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Icon on a soft halo of concentric rings.
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withOpacity(0.04),
                ),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color.withOpacity(0.07),
                  ),
                  child: IconBadge(
                    icon: icon,
                    color: color,
                    size: 56,
                    gradient: color != AppColors.muted,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                title,
                style: textTheme.titleMedium?.copyWith(fontSize: 16),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                message,
                style: textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              if (action != null) ...[const SizedBox(height: 20), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Full-page overlay shown while a file is dragged over an upload page.
class DropOverlay extends StatelessWidget {
  final String label;
  final String hint;
  const DropOverlay({super.key, required this.label, required this.hint});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      color: AppColors.primary.withOpacity(0.06),
      padding: const EdgeInsets.all(16),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(
            color: AppColors.primary.withOpacity(0.5),
            width: 2,
          ),
        ),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 28),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.xl),
              boxShadow: AppShadows.md,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const IconBadge(
                  icon: Icons.file_upload_rounded,
                  size: 52,
                  gradient: true,
                ),
                const SizedBox(height: 14),
                Text(label, style: textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(hint, style: textTheme.bodySmall),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// App bar for a folder page: back button plus a "Section › Folder"
/// breadcrumb, as on web dashboards.
AppBar breadcrumbAppBar(
  BuildContext context, {
  required String section,
  required String title,
}) {
  final textTheme = Theme.of(context).textTheme;
  return AppBar(
    titleSpacing: 4,
    leading: IconButton(
      tooltip: 'Back',
      icon: Icon(Icons.arrow_back_rounded, size: 20, color: AppColors.ink),
      onPressed: () => Navigator.of(context).maybePop(),
    ),
    title: Row(
      children: [
        Flexible(
          flex: 0,
          child: InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () => Navigator.of(context).maybePop(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Text(
                section,
                style: textTheme.titleSmall?.copyWith(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w500,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
        Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.subtle),
        const SizedBox(width: 6),
        Icon(Icons.folder_rounded, size: 18, color: AppColors.primary),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            title,
            style: textTheme.titleSmall?.copyWith(fontSize: 15),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    ),
  );
}
