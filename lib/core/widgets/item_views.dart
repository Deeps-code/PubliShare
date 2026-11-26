// ignore_for_file: deprecated_member_use

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:publishare/core/theme/app_theme.dart';
import 'package:publishare/core/widgets/ui_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// File-explorer style layouts, like Windows Explorer's "View" menu.
enum ViewMode {
  extraLargeIcons('Extra large icons', Icons.crop_din_rounded),
  largeIcons('Large icons', Icons.crop_square_rounded),
  mediumIcons('Medium icons', Icons.crop_5_4_rounded),
  smallIcons('Small icons', Icons.grid_view_rounded),
  list('List', Icons.format_list_bulleted_rounded),
  details('Details', Icons.view_headline_rounded),
  tiles('Tiles', Icons.view_quilt_outlined),
  content('Content', Icons.view_agenda_outlined);

  final String label;
  final IconData icon;
  const ViewMode(this.label, this.icon);

  /// Where the menu draws a separator after this mode, like Explorer.
  bool get endsGroup => this == smallIcons || this == details;
}

/// Remembers the chosen view per page.
///
/// Kept in memory so it's read synchronously — a page that's rebuilt
/// (e.g. after switching tabs) starts straight in the chosen view — and
/// also saved to disk so it survives restarts.
class ViewModePrefs {
  static const _prefix = 'viewMode.';
  static final Map<String, ViewMode> _cache = {};

  /// Loads every saved view into memory. Call once before runApp.
  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final k in prefs.getKeys()) {
        if (!k.startsWith(_prefix)) continue;
        final name = prefs.getString(k);
        for (final m in ViewMode.values) {
          if (m.name == name) _cache[k.substring(_prefix.length)] = m;
        }
      }
    } catch (e) {
      // Disk storage unavailable: views are still remembered for this
      // session via the in-memory cache.
      debugPrint('ViewModePrefs: could not load saved views: $e');
    }
  }

  /// The saved view for [key], or [fallback] if none was chosen yet.
  static ViewMode get(String key, ViewMode fallback) => _cache[key] ?? fallback;

  static void set(String key, ViewMode mode) {
    _cache[key] = mode;
    SharedPreferences.getInstance()
        .then((prefs) => prefs.setString('$_prefix$key', mode.name))
        .catchError((Object e) {
          debugPrint('ViewModePrefs: could not save view: $e');
          return false;
        });
  }
}

/// Toolbar button that opens the view menu.
class ViewMenuButton extends StatelessWidget {
  final ViewMode value;
  final ValueChanged<ViewMode> onChanged;

  /// Hides the label and shows only the icon, for tight layouts.
  final bool compact;

  const ViewMenuButton({
    super.key,
    required this.value,
    required this.onChanged,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return PopupMenuButton<ViewMode>(
      tooltip: 'View: ${value.label}',
      initialValue: value,
      position: PopupMenuPosition.under,
      onSelected: onChanged,
      itemBuilder: (_) => [
        for (final mode in ViewMode.values) ...[
          PopupMenuItem<ViewMode>(
            value: mode,
            height: 40,
            child: Row(
              children: [
                // Dot marks the current view, as in Explorer.
                SizedBox(
                  width: 14,
                  child: mode == value
                      ? Container(
                          width: 6,
                          height: 6,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: 6),
                Icon(
                  mode.icon,
                  size: 18,
                  color: mode == value ? AppColors.primary : AppColors.muted,
                ),
                const SizedBox(width: 12),
                Text(
                  mode.label,
                  style: TextStyle(
                    fontWeight: mode == value
                        ? FontWeight.w600
                        : FontWeight.normal,
                    color: mode == value ? AppColors.primary : AppColors.ink,
                  ),
                ),
              ],
            ),
          ),
          if (mode.endsGroup) const PopupMenuDivider(height: 9),
        ],
      ],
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
            Icon(value.icon, size: 18, color: AppColors.inkSoft),
            if (!compact) ...[
              const SizedBox(width: 8),
              Text(
                'View',
                style: textTheme.bodyMedium?.copyWith(color: AppColors.ink),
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

/// Something you can do to an item, shown in its menu (and inline in the
/// Content view).
class ItemAction {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;
  const ItemAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });
}

/// Everything the views need to draw one folder or file.
class ViewItem {
  final String id;
  final String title;

  /// Second line, e.g. the file name.
  final String? subtitle;

  /// Longer text; only the Content view shows it.
  final String? description;
  final IconData icon;
  final Color color;

  /// Bold gradient icon instead of a soft tint (e.g. the latest release).
  final bool emphasize;

  /// Shown next to the title, e.g. a "Latest" pill.
  final Widget? badge;
  final String? type;
  final String? size;
  final String? date;

  /// Label for the default action in menus, e.g. "Open" or "Preview".
  final String openLabel;
  final VoidCallback onOpen;
  final List<ItemAction> actions;

  const ViewItem({
    required this.id,
    required this.title,
    required this.icon,
    required this.color,
    required this.onOpen,
    this.subtitle,
    this.description,
    this.emphasize = false,
    this.badge,
    this.type,
    this.size,
    this.date,
    this.openLabel = 'Open',
    this.actions = const [],
  });

  /// "PDF • 1.2 MB", skipping whichever is missing.
  String get typeAndSize =>
      [type, size].whereType<String>().where((s) => s.isNotEmpty).join(' • ');
}

/// Lays out [items] in the chosen [mode]. Not scrollable on its own; put
/// it inside a scroll view (PageScrollLayout does this).
class ItemCollectionView extends StatelessWidget {
  final List<ViewItem> items;
  final ViewMode mode;

  /// Column headings for the Details view.
  final String dateLabel;
  final String sizeLabel;

  const ItemCollectionView({
    super.key,
    required this.items,
    required this.mode,
    this.dateLabel = 'Date modified',
    this.sizeLabel = 'Size',
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return switch (mode) {
          ViewMode.extraLargeIcons => _grid(
            width,
            minTile: 200,
            spacing: 12,
            children: [
              for (final i in items) _IconTile(item: i, iconSize: 104),
            ],
          ),
          ViewMode.largeIcons => _grid(
            width,
            minTile: 150,
            spacing: 10,
            children: [for (final i in items) _IconTile(item: i, iconSize: 72)],
          ),
          ViewMode.mediumIcons => _grid(
            width,
            minTile: 112,
            spacing: 8,
            children: [
              for (final i in items)
                _IconTile(item: i, iconSize: 48, showMeta: false),
            ],
          ),
          ViewMode.smallIcons => _grid(
            width,
            minTile: 220,
            spacing: 4,
            children: [for (final i in items) _SmallIconRow(item: i)],
          ),
          ViewMode.list => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final i in items) _ListRow(item: i)],
          ),
          ViewMode.details => _DetailsTable(
            items: items,
            width: width,
            dateLabel: dateLabel,
            sizeLabel: sizeLabel,
          ),
          ViewMode.tiles => _grid(
            width,
            minTile: 290,
            spacing: 14,
            children: [for (final i in items) _Tile(item: i)],
          ),
          ViewMode.content => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var k = 0; k < items.length; k++) ...[
                if (k > 0) const SizedBox(height: 10),
                _ContentRow(item: items[k]),
              ],
            ],
          ),
        };
      },
    );
  }

  /// Equal-width columns that fit [minTile]-wide tiles across [width].
  Widget _grid(
    double width, {
    required double minTile,
    required double spacing,
    required List<Widget> children,
  }) {
    final columns = math.max(
      1,
      ((width + spacing) / (minTile + spacing)).floor(),
    );
    final tileWidth = ((width - spacing * (columns - 1)) / columns)
        .floorToDouble();
    return Wrap(
      spacing: spacing,
      runSpacing: spacing,
      children: [
        for (final c in children) SizedBox(width: tileWidth, child: c),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Menus
// -----------------------------------------------------------------------------

List<PopupMenuEntry<VoidCallback>> _menuEntries(ViewItem item) {
  PopupMenuItem<VoidCallback> entry(
    IconData icon,
    String label,
    VoidCallback onTap, {
    bool danger = false,
    bool bold = false,
  }) {
    final color = danger ? AppColors.danger : AppColors.ink;
    return PopupMenuItem<VoidCallback>(
      value: onTap,
      height: 40,
      child: Row(
        children: [
          Icon(
            icon,
            size: 18,
            color: danger ? AppColors.danger : AppColors.muted,
          ),
          const SizedBox(width: 12),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: bold ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  final normal = item.actions.where((a) => !a.danger);
  final dangerous = item.actions.where((a) => a.danger);
  return [
    entry(Icons.open_in_new_rounded, item.openLabel, item.onOpen, bold: true),
    for (final a in normal) entry(a.icon, a.label, a.onTap),
    if (dangerous.isNotEmpty) const PopupMenuDivider(height: 9),
    for (final a in dangerous) entry(a.icon, a.label, a.onTap, danger: true),
  ];
}

/// Right-click (or long-press) anywhere on [child] for the item's menu.
class _ContextMenuArea extends StatelessWidget {
  final ViewItem item;
  final Widget child;
  const _ContextMenuArea({required this.item, required this.child});

  Future<void> _show(BuildContext context, Offset position) async {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final action = await showMenu<VoidCallback>(
      context: context,
      position: RelativeRect.fromRect(
        position & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      items: _menuEntries(item),
    );
    action?.call();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onSecondaryTapUp: (d) => _show(context, d.globalPosition),
      onLongPressStart: (d) => _show(context, d.globalPosition),
      child: child,
    );
  }
}

/// The "…" button that opens the same menu.
class _MoreButton extends StatelessWidget {
  final ViewItem item;
  final double size;
  const _MoreButton({required this.item, this.size = 20});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<VoidCallback>(
      tooltip: 'More options',
      position: PopupMenuPosition.under,
      padding: EdgeInsets.zero,
      iconSize: size,
      icon: Icon(Icons.more_horiz_rounded, color: AppColors.muted),
      onSelected: (action) => action(),
      itemBuilder: (_) => _menuEntries(item),
    );
  }
}

/// Transparent until hovered, then a soft fill — Explorer-style selection
/// for the icon and list views.
class _HoverSurface extends StatefulWidget {
  final ViewItem item;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Widget Function(bool hovered) builder;
  const _HoverSurface({
    required this.item,
    required this.builder,
    this.padding = EdgeInsets.zero,
    this.radius = AppRadius.md,
  });

  @override
  State<_HoverSurface> createState() => _HoverSurfaceState();
}

class _HoverSurfaceState extends State<_HoverSurface> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(widget.radius);
    return _ContextMenuArea(
      item: widget.item,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          decoration: BoxDecoration(
            color: _hovered
                ? AppColors.primary.withOpacity(AppColors.isDark ? 0.12 : 0.06)
                : Colors.transparent,
            borderRadius: radius,
            border: Border.all(
              color: _hovered
                  ? AppColors.primary.withOpacity(0.22)
                  : Colors.transparent,
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: widget.item.onOpen,
              borderRadius: radius,
              hoverColor: Colors.transparent,
              child: Padding(
                padding: widget.padding,
                child: widget.builder(_hovered),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Individual layouts
// -----------------------------------------------------------------------------

/// Extra large / large / medium icons: big icon, name underneath.
class _IconTile extends StatelessWidget {
  final ViewItem item;
  final double iconSize;
  final bool showMeta;
  const _IconTile({
    required this.item,
    required this.iconSize,
    this.showMeta = true,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final small = iconSize < 60;
    return _HoverSurface(
      item: item,
      padding: EdgeInsets.fromLTRB(8, small ? 12 : 18, 8, small ? 10 : 14),
      builder: (hovered) => Stack(
        clipBehavior: Clip.none,
        children: [
          Column(
            children: [
              IconBadge(
                icon: item.icon,
                color: item.color,
                size: iconSize,
                gradient: true,
              ),
              SizedBox(height: small ? 8 : 12),
              Text(
                item.title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: (small ? textTheme.bodySmall : textTheme.titleSmall)
                    ?.copyWith(
                      color: AppColors.ink,
                      fontWeight: FontWeight.w600,
                    ),
              ),
              if (item.badge != null) ...[
                const SizedBox(height: 6),
                item.badge!,
              ],
              if (showMeta && (item.size ?? item.date) != null) ...[
                const SizedBox(height: 3),
                Text(
                  item.size ?? item.date!,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall,
                ),
              ],
            ],
          ),
          // Menu button fades in on hover (always reachable via right-click
          // or long-press too).
          Positioned(
            // Kept inside the tile so the whole button is clickable.
            top: 0,
            right: 0,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 140),
              opacity: hovered ? 1 : 0,
              child: IgnorePointer(
                ignoring: !hovered,
                child: _MoreButton(item: item, size: 18),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Small icons: icon + name in a compact multi-column grid.
class _SmallIconRow extends StatelessWidget {
  final ViewItem item;
  const _SmallIconRow({required this.item});

  @override
  Widget build(BuildContext context) {
    return _HoverSurface(
      item: item,
      radius: AppRadius.sm,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      builder: (_) => Row(
        children: [
          IconBadge(icon: item.icon, color: item.color, size: 26),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.ink,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// List: one compact row per item.
class _ListRow extends StatelessWidget {
  final ViewItem item;
  const _ListRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return _HoverSurface(
      item: item,
      radius: AppRadius.sm,
      padding: const EdgeInsets.fromLTRB(8, 2, 2, 2),
      builder: (_) => Row(
        children: [
          IconBadge(icon: item.icon, color: item.color, size: 28),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.ink,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (item.badge != null) ...[const SizedBox(width: 8), item.badge!],
          const Spacer(),
          if (item.date != null)
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Text(item.date!, style: textTheme.bodySmall),
            ),
          _MoreButton(item: item, size: 18),
        ],
      ),
    );
  }
}

/// Details: a table with Name / Date / Type / Size columns.
class _DetailsTable extends StatelessWidget {
  final List<ViewItem> items;
  final double width;
  final String dateLabel;
  final String sizeLabel;
  const _DetailsTable({
    required this.items,
    required this.width,
    required this.dateLabel,
    required this.sizeLabel,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    // Drop columns as the screen narrows; Name always stays.
    final showDate = width >= 480;
    final showType = width >= 720;
    final showSize = width >= 600;

    Widget headerCell(String text, {double? width, bool flex = false}) {
      final label = Text(
        text.toUpperCase(),
        style: textTheme.labelSmall,
        overflow: TextOverflow.ellipsis,
      );
      return flex
          ? Expanded(child: label)
          : SizedBox(width: width, child: label);
    }

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: AppColors.surfaceMuted,
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
            child: Row(
              children: [
                headerCell('Name', flex: true),
                if (showDate) headerCell(dateLabel, width: 190),
                if (showType) headerCell('Type', width: 110),
                if (showSize) headerCell(sizeLabel, width: 100),
                const SizedBox(width: 40),
              ],
            ),
          ),
          for (var k = 0; k < items.length; k++) ...[
            Divider(height: 1, color: AppColors.border),
            _DetailsRow(
              item: items[k],
              showDate: showDate,
              showType: showType,
              showSize: showSize,
            ),
          ],
        ],
      ),
    );
  }
}

class _DetailsRow extends StatefulWidget {
  final ViewItem item;
  final bool showDate;
  final bool showType;
  final bool showSize;
  const _DetailsRow({
    required this.item,
    required this.showDate,
    required this.showType,
    required this.showSize,
  });

  @override
  State<_DetailsRow> createState() => _DetailsRowState();
}

class _DetailsRowState extends State<_DetailsRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final item = widget.item;
    Widget cell(String? text, double width) => SizedBox(
      width: width,
      child: Text(
        text ?? '—',
        style: textTheme.bodySmall?.copyWith(color: AppColors.inkSoft),
        overflow: TextOverflow.ellipsis,
      ),
    );

    return _ContextMenuArea(
      item: item,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Material(
          color: _hovered
              ? AppColors.primary.withOpacity(AppColors.isDark ? 0.10 : 0.04)
              : Colors.transparent,
          child: InkWell(
            onTap: item.onOpen,
            hoverColor: Colors.transparent,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        IconBadge(icon: item.icon, color: item.color, size: 30),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.bodyMedium?.copyWith(
                                  color: AppColors.ink,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              if (item.subtitle != null &&
                                  item.subtitle != item.title)
                                Text(
                                  item.subtitle!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.bodySmall?.copyWith(
                                    fontSize: 11.5,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (item.badge != null) ...[
                          const SizedBox(width: 8),
                          item.badge!,
                        ],
                        const SizedBox(width: 12),
                      ],
                    ),
                  ),
                  if (widget.showDate) cell(item.date, 190),
                  if (widget.showType) cell(item.type, 110),
                  if (widget.showSize) cell(item.size, 100),
                  SizedBox(width: 40, child: _MoreButton(item: item, size: 18)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tiles: card with a medium icon beside name, file name and size.
class _Tile extends StatelessWidget {
  final ViewItem item;
  const _Tile({required this.item});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return _ContextMenuArea(
      item: item,
      child: HoverCard(
        onTap: item.onOpen,
        hoverColor: item.color.withOpacity(0.45),
        padding: const EdgeInsets.fromLTRB(14, 14, 4, 14),
        child: Row(
          children: [
            IconBadge(
              icon: item.icon,
              color: item.color,
              size: 48,
              gradient: true,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleSmall,
                        ),
                      ),
                      if (item.badge != null) ...[
                        const SizedBox(width: 6),
                        item.badge!,
                      ],
                    ],
                  ),
                  if (item.subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      item.subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall,
                    ),
                  ],
                  if (item.typeAndSize.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      item.typeAndSize,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.subtle,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            _MoreButton(item: item),
          ],
        ),
      ),
    );
  }
}

/// Content: full-width card with description, details and inline actions.
class _ContentRow extends StatelessWidget {
  final ViewItem item;
  const _ContentRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return _ContextMenuArea(
      item: item,
      child: HoverCard(
        onTap: item.onOpen,
        padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 640;

            final icon = IconBadge(
              icon: item.icon,
              color: item.color,
              size: 44,
              gradient: item.emphasize,
            );

            final text = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleMedium,
                      ),
                    ),
                    if (item.badge != null) ...[
                      const SizedBox(width: 8),
                      item.badge!,
                    ],
                  ],
                ),
                if (item.subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    item.subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall,
                  ),
                ],
                if (item.description != null &&
                    item.description!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    item.description!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.inkSoft,
                      height: 1.45,
                    ),
                  ),
                ],
              ],
            );

            final meta = Column(
              crossAxisAlignment: wide
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (item.date != null)
                  Text(item.date!, style: textTheme.bodySmall),
                if (item.typeAndSize.isNotEmpty)
                  Text(
                    item.typeAndSize,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.subtle,
                    ),
                  ),
              ],
            );

            final actions = Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final a in item.actions)
                  IconButton(
                    tooltip: a.label,
                    icon: Icon(a.icon, size: 20),
                    color: a.danger ? AppColors.danger : null,
                    hoverColor: a.danger
                        ? AppColors.danger.withOpacity(0.08)
                        : null,
                    onPressed: a.onTap,
                  ),
              ],
            );

            if (wide) {
              return Row(
                children: [
                  icon,
                  const SizedBox(width: 14),
                  Expanded(child: text),
                  const SizedBox(width: 16),
                  meta,
                  const SizedBox(width: 8),
                  actions,
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    icon,
                    const SizedBox(width: 14),
                    Expanded(child: text),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(child: meta),
                    actions,
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
