// ignore_for_file: deprecated_member_use

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:publishare/core/theme/app_theme.dart';
import 'package:publishare/core/widgets/ui_kit.dart';

/// Tab indexes in MainShell.
const _apksTab = 1;
const _documentsTab = 2;
const _convertTab = 3;

class DashboardPage extends StatelessWidget {
  /// Switches the shell to another tab. Optional so the page still
  /// works on its own.
  final ValueChanged<int>? onNavigate;
  const DashboardPage({super.key, this.onNavigate});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 600;
        final isWide = constraints.maxWidth >= 700;
        final side = narrow ? 16.0 : 28.0;
        return Align(
          alignment: Alignment.topLeft,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(side, narrow ? 16 : 28, side, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                _HeroBanner(narrow: narrow, onNavigate: onNavigate),
                const SizedBox(height: 32),
                _SectionHeader(
                  title: 'Published APKs',
                  actionLabel: 'View all',
                  onAction: onNavigate == null
                      ? null
                      : () => onNavigate!(_apksTab),
                ),
                const SizedBox(height: 14),
                _StatsFor(
                  collection: 'apkFolders',
                  isWide: isWide,
                  itemLabel: 'Total APKs',
                  itemIcon: Icons.android_rounded,
                  itemColor: AppColors.teal,
                  onTap: onNavigate == null
                      ? null
                      : () => onNavigate!(_apksTab),
                ),
                const SizedBox(height: 32),
                _SectionHeader(
                  title: 'Documents',
                  actionLabel: 'View all',
                  onAction: onNavigate == null
                      ? null
                      : () => onNavigate!(_documentsTab),
                ),
                const SizedBox(height: 14),
                _StatsFor(
                  collection: 'documentFolders',
                  isWide: isWide,
                  itemLabel: 'Total documents',
                  itemIcon: Icons.description_rounded,
                  itemColor: AppColors.violet,
                  onTap: onNavigate == null
                      ? null
                      : () => onNavigate!(_documentsTab),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Gradient banner with the page title, today's date and quick links.
class _HeroBanner extends StatelessWidget {
  final bool narrow;
  final ValueChanged<int>? onNavigate;
  const _HeroBanner({required this.narrow, required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final date = DateFormat('EEEE, MMMM d').format(DateTime.now());

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2F3FD0), Color(0xFF4E54E8), Color(0xFF8A5CF6)],
        ),
        borderRadius: BorderRadius.circular(AppRadius.xl + 2),
        boxShadow: AppShadows.glow(AppColors.primary),
      ),
      child: Stack(
        children: [
          // Soft light blobs for depth.
          Positioned(
            right: -60,
            top: -80,
            child: _Glow(size: 260, opacity: 0.18),
          ),
          Positioned(
            right: 120,
            bottom: -110,
            child: _Glow(size: 200, opacity: 0.10),
          ),
          Padding(
            padding: EdgeInsets.all(narrow ? 22 : 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: Colors.white.withOpacity(0.2)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.calendar_today_rounded,
                        size: 13,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        date,
                        style: textTheme.bodySmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Dashboard',
                  style:
                      (narrow
                              ? textTheme.headlineMedium
                              : textTheme.displaySmall)
                          ?.copyWith(color: Colors.white),
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Text(
                    'An overview of everything currently published.',
                    style: textTheme.bodyLarge?.copyWith(
                      color: Colors.white.withOpacity(0.82),
                    ),
                  ),
                ),
                if (onNavigate != null) ...[
                  const SizedBox(height: 22),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _HeroButton(
                        label: 'Browse APKs',
                        icon: Icons.android_rounded,
                        primary: true,
                        onTap: () => onNavigate!(_apksTab),
                      ),
                      _HeroButton(
                        label: 'Browse documents',
                        icon: Icons.description_rounded,
                        primary: false,
                        onTap: () => onNavigate!(_documentsTab),
                      ),
                      _HeroButton(
                        label: 'Convert Word ↔ PDF',
                        icon: Icons.swap_horiz_rounded,
                        primary: false,
                        onTap: () => onNavigate!(_convertTab),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  final double size;
  final double opacity;
  const _Glow({required this.size, required this.opacity});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              Colors.white.withOpacity(opacity),
              Colors.white.withOpacity(0),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool primary;
  final VoidCallback onTap;
  const _HeroButton({
    required this.label,
    required this.icon,
    required this.primary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: TextButton.styleFrom(
        foregroundColor: primary ? AppColors.primaryDark : Colors.white,
        backgroundColor: primary
            ? Colors.white
            : Colors.white.withOpacity(0.14),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: primary
              ? BorderSide.none
              : BorderSide(color: Colors.white.withOpacity(0.25)),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String actionLabel;
  final VoidCallback? onAction;
  const _SectionHeader({
    required this.title,
    required this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        if (onAction != null)
          TextButton(
            onPressed: onAction,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(actionLabel),
                const SizedBox(width: 4),
                const Icon(Icons.arrow_forward_rounded, size: 16),
              ],
            ),
          ),
      ],
    );
  }
}

/// Folder count + total files for one Firestore folder collection.
class _StatsFor extends StatelessWidget {
  final String collection;
  final bool isWide;
  final String itemLabel;
  final IconData itemIcon;
  final Color itemColor;
  final VoidCallback? onTap;

  const _StatsFor({
    required this.collection,
    required this.isWide,
    required this.itemLabel,
    required this.itemIcon,
    required this.itemColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection(collection).snapshots(),
      builder: (context, snapshot) {
        final loading = !snapshot.hasData;
        final docs = snapshot.data?.docs ?? [];

        final folderCount = docs.length;
        final totalFiles = docs.fold<int>(0, (total, doc) {
          final data = doc.data() as Map<String, dynamic>;
          return total + (data['fileCount'] as int? ?? 0);
        });

        final stats = [
          _StatCardData(
            'Folders',
            folderCount,
            Icons.folder_rounded,
            AppColors.primary,
          ),
          _StatCardData(itemLabel, totalFiles, itemIcon, itemColor),
        ];

        final cards = [
          for (final s in stats)
            _StatCard(data: s, loading: loading, onTap: onTap),
        ];

        if (isWide) {
          return Row(
            children: [
              for (int i = 0; i < cards.length; i++) ...[
                if (i != 0) const SizedBox(width: 16),
                Expanded(child: cards[i]),
              ],
            ],
          );
        }
        return Column(
          children: [
            for (int i = 0; i < cards.length; i++) ...[
              if (i != 0) const SizedBox(height: 12),
              cards[i],
            ],
          ],
        );
      },
    );
  }
}

class _StatCardData {
  final String label;
  final int value;
  final IconData icon;
  final Color color;
  const _StatCardData(this.label, this.value, this.icon, this.color);
}

class _StatCard extends StatelessWidget {
  final _StatCardData data;
  final bool loading;
  final VoidCallback? onTap;
  const _StatCard({required this.data, required this.loading, this.onTap});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return HoverCard(
      onTap: onTap,
      padding: const EdgeInsets.all(20),
      builder: (context, hovered) => Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  data.label,
                  style: textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 6),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: loading
                      ? Container(
                          key: const ValueKey('loading'),
                          width: 56,
                          height: 34,
                          margin: const EdgeInsets.symmetric(vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceMuted,
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                          ),
                        )
                      : Text(
                          NumberFormat.decimalPattern().format(data.value),
                          key: ValueKey(data.value),
                          style: textTheme.displaySmall?.copyWith(
                            fontSize: 32,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IconBadge(
                icon: data.icon,
                color: data.color,
                size: 44,
                gradient: true,
              ),
              const SizedBox(height: 12),
              AnimatedOpacity(
                duration: const Duration(milliseconds: 160),
                opacity: hovered ? 1 : 0,
                child: Icon(
                  Icons.arrow_outward_rounded,
                  size: 18,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
