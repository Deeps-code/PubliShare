// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:publishare/core/theme/app_theme.dart';
import 'package:publishare/core/theme/theme_controller.dart';

/// Wide layout: a collapsible sidebar down the left side.
/// Narrow layout (mobile): an AppBar + NavigationBar instead — a
/// sidebar doesn't fit a phone-width screen.
const double _mobileBreakpoint = 840;
const double _sidebarExpandedWidth = 252;
const double _sidebarCollapsedWidth = 76;

class _Destination {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final String shortLabel;
  const _Destination(this.icon, this.selectedIcon, this.label, this.shortLabel);
}

const _destinations = [
  _Destination(
    Icons.space_dashboard_outlined,
    Icons.space_dashboard_rounded,
    'Dashboard',
    'Home',
  ),
  _Destination(
    Icons.android_outlined,
    Icons.android_rounded,
    'Published APKs',
    'APKs',
  ),
  _Destination(
    Icons.description_outlined,
    Icons.description_rounded,
    'Documents',
    'Docs',
  ),
  _Destination(
    Icons.swap_horiz_rounded,
    Icons.swap_horizontal_circle_rounded,
    'Convert',
    'Convert',
  ),
];

/// The sidebar (or bottom bar on phones) around the current tab.
///
/// The current tab comes from the URL via [shell] (see router.dart), so a
/// browser refresh keeps you on the same tab.
class MainShell extends StatefulWidget {
  final StatefulNavigationShell shell;
  const MainShell({super.key, required this.shell});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  bool _collapsed = false;

  int get _selectedIndex => widget.shell.currentIndex;

  void _onSelect(int index) => widget.shell.goBranch(
    index,
    // Tapping the tab you're already on goes back to its top level.
    initialLocation: index == _selectedIndex,
  );

  Widget get _body => widget.shell;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= _mobileBreakpoint;
        return isWide ? _buildWideLayout() : _buildMobileLayout();
      },
    );
  }

  Widget _buildWideLayout() {
    return Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Sidebar(
            selectedIndex: _selectedIndex,
            collapsed: _collapsed,
            onSelect: _onSelect,
            onToggle: () => setState(() => _collapsed = !_collapsed),
          ),
          Expanded(child: _body),
        ],
      ),
    );
  }

  Widget _buildMobileLayout() {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            const _LogoMark(size: 30),
            const SizedBox(width: 10),
            Text(_destinations[_selectedIndex].label),
          ],
        ),
        actions: [
          IconButton(
            tooltip: AppColors.isDark ? 'Light mode' : 'Dark mode',
            icon: Icon(
              AppColors.isDark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
              size: 22,
            ),
            onPressed: () => ThemeController.instance.toggle(context),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _body,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: _onSelect,
          destinations: [
            for (final d in _destinations)
              NavigationDestination(
                icon: Icon(d.icon),
                selectedIcon: Icon(d.selectedIcon),
                label: d.shortLabel,
              ),
          ],
        ),
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  final int selectedIndex;
  final bool collapsed;
  final ValueChanged<int> onSelect;
  final VoidCallback onToggle;

  const _Sidebar({
    required this.selectedIndex,
    required this.collapsed,
    required this.onSelect,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      width: collapsed ? _sidebarCollapsedWidth : _sidebarExpandedWidth,
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(right: BorderSide(color: AppColors.border)),
      ),
      child: ClipRect(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Labels only appear once there's room for them, so nothing
            // overflows while the sidebar is animating open or closed.
            final showLabels = constraints.maxWidth > 170;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 72,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: showLabels ? 18 : 0,
                    ),
                    child: showLabels
                        ? Row(
                            children: [
                              const _LogoMark(size: 36),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'PubliShare',
                                      style: textTheme.titleMedium?.copyWith(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.4,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.clip,
                                    ),
                                    Text(
                                      'Release hub',
                                      style: textTheme.bodySmall?.copyWith(
                                        fontSize: 12,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.clip,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : const Center(child: _LogoMark(size: 36)),
                  ),
                ),
                const Divider(height: 1),
                const SizedBox(height: 14),
                if (showLabels)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(26, 4, 16, 8),
                    child: Text(
                      'WORKSPACE',
                      style: textTheme.labelSmall,
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                    ),
                  )
                else
                  const SizedBox(height: 12),
                for (var i = 0; i < _destinations.length; i++)
                  _SidebarItem(
                    icon: i == selectedIndex
                        ? _destinations[i].selectedIcon
                        : _destinations[i].icon,
                    label: _destinations[i].label,
                    selected: i == selectedIndex,
                    showLabel: showLabels,
                    onTap: () => onSelect(i),
                  ),
                const Spacer(),
                _SidebarItem(
                  icon: AppColors.isDark
                      ? Icons.light_mode_outlined
                      : Icons.dark_mode_outlined,
                  label: AppColors.isDark ? 'Light mode' : 'Dark mode',
                  selected: false,
                  showLabel: showLabels,
                  onTap: () => ThemeController.instance.toggle(context),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _SidebarItem(
                    icon: collapsed
                        ? Icons.keyboard_double_arrow_right_rounded
                        : Icons.keyboard_double_arrow_left_rounded,
                    label: collapsed ? 'Expand' : 'Collapse sidebar',
                    selected: false,
                    showLabel: showLabels,
                    onTap: onToggle,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SidebarItem extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final bool showLabel;
  final VoidCallback onTap;

  const _SidebarItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.showLabel,
    required this.onTap,
  });

  @override
  State<_SidebarItem> createState() => _SidebarItemState();
}

class _SidebarItemState extends State<_SidebarItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final showLabel = widget.showLabel;
    final fg = selected
        ? AppColors.primary
        : (_hovered ? AppColors.ink : AppColors.inkSoft);

    Widget item = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: 42,
            decoration: BoxDecoration(
              color: selected
                  ? AppColors.primary.withOpacity(0.08)
                  : (_hovered ? AppColors.surfaceMuted : Colors.transparent),
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                color: selected
                    ? AppColors.primary.withOpacity(0.14)
                    : Colors.transparent,
              ),
            ),
            child: Row(
              mainAxisAlignment: showLabel
                  ? MainAxisAlignment.start
                  : MainAxisAlignment.center,
              children: [
                if (showLabel) const SizedBox(width: 12),
                Icon(widget.icon, size: 20, color: fg),
                if (showLabel) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontSize: 14,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: fg,
                      ),
                    ),
                  ),
                  if (selected)
                    Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsets.only(right: 12),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    // Collapsed: the label moves into a tooltip.
    if (!showLabel) {
      item = Tooltip(message: widget.label, preferBelow: false, child: item);
    }
    return item;
  }
}

class _LogoMark extends StatelessWidget {
  final double size;
  const _LogoMark({required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.14),
      decoration: BoxDecoration(
        // Always white: the logo PNG has stray blue pixels in its
        // transparent areas that show up on dark backgrounds.
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.3),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.sm,
      ),
      child: const Image(
        image: AssetImage('assets/publishare_logo.png'),
        fit: BoxFit.contain,
      ),
    );
  }
}
